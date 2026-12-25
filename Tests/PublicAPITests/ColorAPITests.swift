//
//  ColorAPITests.swift
//  PublicAPITests
//
//  What a caller reads about a source, keeps of it, and shares with the
//  library's renders.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import Foundation
import Testing
import TrimlyLUTKit

@Suite("Colour and contexts")
struct ColorAPITests {
    @Test("a source can be read, described and stored")
    func source() async throws {
        try await Samples.withMovie { asset in
            let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
            let info = await VideoColorInfo.load(from: track)
            #expect(info.range == .sdr && !info.isHDR && !info.hasTaggedHDRTransfer)
            #expect(info.transferFunction == AVVideoTransferFunction_ITU_R_709_2)
            #expect(info.avColorProperties?[AVVideoColorPrimariesKey] == info.primaries)
            #expect(info.yCbCrMatrix == AVVideoYCbCrMatrix_ITU_R_709_2)
            #expect(info.logTransferFunction == nil && info.dolbyVisionProfile == nil)
            // ProRes is deeper than 8 bits.
            #expect(info.isHighBitDepth && (info.bitsPerComponent ?? 0) >= 10)
            #expect(info.pixelFormat == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
            let stored = try JSONEncoder().encode(info)
            #expect(try JSONDecoder().decode(VideoColorInfo.self, from: stored) == info)
        }
        let tagged = VideoColorInfo.classify(extensions: [:])
        #expect(tagged.range == VideoColorInfo.unknownSDR.range)
        let hlg = VideoColorInfo(
            range: .hlg,
            primaries: AVVideoColorPrimaries_ITU_R_2020,
            transferFunction: AVVideoTransferFunction_ITU_R_2100_HLG,
            yCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_2020
        )
        #expect(hlg.hasTaggedHDRTransfer)
        // Pixels that were decoded to SDR are SDR, whatever the track says.
        #expect(!hlg.asDecoded(in: Samples.picture(in: Samples.rec709)).isHDR)
    }

    @Test("an HDR source before an SDR table is tone-mapped")
    func ranges() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.itur_2100_PQ))
        #expect(MediaDynamicRange.classify(colorSpace: space) == .pq)
        #expect(MediaDynamicRange.allCases.map(\.rawValue) == ["sdr", "hlg", "pq"])

        let plan = LUTColorPlan(source: VideoColorInfo(colorSpace: space), input: .automatic, output: .sdr)
        #expect(plan.toneMapToSDR && plan.involvesHDR && !plan.isHDROutput)
        #expect(plan.outputRange == .sdr && !plan.preservesSourceColor)
        #expect(plan.cubeOutputSpaceName == CGColorSpace.coreMedia709)

        let picture = CIImage(cgImage: Samples.picture(in: space))
        #expect(try MediaDynamicRange.pq.toneMappedToSDR(picture).extent == picture.extent)
    }

    @Test("one context for each configuration")
    func contexts() throws {
        let lut = try Samples.inverting()
        let grade = PreparedLUT(
            lut: lut,
            plan: LUTColorPlan(source: .unknownSDR, input: .automatic, output: .sdr)
        )
        #expect(grade.lut.dimension == 2)
        #expect(LUTRenderContext.context(for: grade.plan) === LUTRenderContext.context(for: grade.plan))
        #expect(LUTRenderContext.context(for: grade.plan, memoryTarget: 64) !== LUTRenderContext.context(for: grade.plan))
        let own = LUTRenderContext.context(
            working: LUTRenderContext.linearWorkingSpace, format: .RGBAf, output: Samples.rec709
        )
        #expect(own.workingFormat == .RGBAf)

        let half = try grade.render(Samples.picture(in: Samples.rec709))
        #expect(Samples.leftCode(of: half, in: Samples.rec709) > 0.6)
        #expect(lut.blended(intensity: 0.5).rgbaFloat32 != lut.rgbaFloat32)
    }
}
