//
//  CodeValueTests.swift
//  TrimlyLUTKitTests
//
//  A table sees the code values the camera recorded, in a still and in a video.
//
//  Vendor log→709 tables are defined on the recorded codes. A Rec. 709-tagged
//  frame arrives in `kCGColorSpaceCoreMedia709`, where a recorded 0.502 reads
//  back 0.502. Encoding it as **sRGB** for the lookup, whose curve is not the
//  inverse of the one it was decoded with, feeds mid-gray in at 0.547.
//
//  An identity table cannot see this, as the same wrong curve undoes itself on
//  the way out. An *inverting* table can: the graded frame, read back in the
//  space the output is tagged with, must be exactly `1 − recorded`.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import Testing
@testable import TrimlyLUTKit

@Suite("Recorded codes", .serialized)
struct CodeValueTests {
    private static let recorded: UInt8 = 0x80
    private static let inverted = 1 - Float(recorded) / 255

    private func expectInverted(_ image: CGImage, _ what: String) {
        let code = Pixels.center(image, in: Pixels.rec709)
        #expect(abs(code - Self.inverted) < 0.01, "\(what): \(code), expected \(Self.inverted)")
    }

    @Test func rec709() async throws {
        let lut = try Tables.inverting()
        try await TestMovie.withGray(code: Self.recorded, tags: TestMovie.rec709Tags) { asset in
            let still = try await TestMovie.frame(of: asset, range: .matchSource)
            let info = await VideoColorInfo.load(from: asset).asDecoded(in: still)
            expectInverted(try lut.render(still, source: info), "still")

            let composition = try await lut.videoComposition(for: asset).composition
            expectInverted(try await TestMovie.frame(of: asset, composition: composition), "video")
        }
    }

    /// A source that tags no transfer function (a P3 or BT.2020 log camera that
    /// leaves it unspecified) is decoded as **sRGB**, as a still and in a
    /// Rec. 709 composition's handler alike. Encoding those codes into
    /// CoreMedia709 would feed the table 0.459 for a recorded 0.502. The plan
    /// may come from the decoded frame or from the track; both must do.
    @Test func transferUntagged() async throws {
        let lut = try Tables.inverting()
        try await TestMovie.withTransferUntaggedGray(
            code: Self.recorded,
            primaries: kCVImageBufferColorPrimaries_P3_D65,
            matrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2
        ) { asset in
            let still = try await TestMovie.frame(of: asset, range: .matchSource)
            let track = await VideoColorInfo.load(from: asset)
            expectInverted(try lut.render(still, source: track.asDecoded(in: still)), "still, planned from the frame")
            expectInverted(try lut.render(still, source: track), "still, planned from the track")

            let composition = try await lut.videoComposition(for: asset).composition
            expectInverted(try await TestMovie.frame(of: asset, composition: composition), "video")
        }
    }

    /// BT.2020 with no transfer function is *classified* HLG, so a table that
    /// is not known to read log gets a track plan that tone-maps. The frame
    /// arrives as plain sRGB, and must not be compressed as if it had headroom.
    @Test func inferredHDRIsNotToneMapped() async throws {
        let lut = try Tables.inverting()
        try await TestMovie.withTransferUntaggedGray(
            code: Self.recorded,
            primaries: kCVImageBufferColorPrimaries_ITU_R_2020,
            matrix: kCVImageBufferYCbCrMatrix_ITU_R_2020
        ) { asset in
            let still = try await TestMovie.frame(of: asset, range: .matchSource)
            let track = await VideoColorInfo.load(from: asset)
            let grade = lut.prepare(source: track)
            #expect(grade.plan.toneMapToSDR, "precondition: the track's plan tone-maps")
            expectInverted(try grade.render(still), "automatic")
            expectInverted(try lut.render(still, source: track, input: .cameraLog), "camera log")
        }
    }
}

/// An HDR source graded with an SDR table is tone-mapped exactly once, by us or
/// by the framework. Measured on an HLG gray of code 0x99, linear extended sRGB:
///
/// | decode / grade                                | linear |
/// |-----------------------------------------------|--------|
/// | decoded as SDR (the framework's tone map)     | 0.177  |
/// | decoded as recorded                           | 0.423  |
/// | decoded as recorded, then our tone map        | 0.226  |
/// | decoded as SDR, then our tone map as well     | 0.101  |
///
/// The table is the identity, so anything darker than one tone map is a second.
@Suite("One tone map", .serialized)
struct SingleToneMapTests {
    private func withHLG(_ body: (AVURLAsset, Double) async throws -> Void) async throws {
        try await TestMovie.withGray(code: 0x99, tags: TestMovie.hlgTags) { asset in
            let hdr = try await TestMovie.frame(of: asset, range: .matchSource)
            let mapped = try MediaDynamicRange.hlg.toneMappedToSDR(CIImage(cgImage: hdr))
            let once = try #require(LUTRenderContext.context(output: Pixels.sRGB).createCGImage(
                mapped, from: mapped.extent, format: .RGBAh, colorSpace: Pixels.sRGB
            ))
            try await body(asset, Double(Pixels.center(once, in: Pixels.linear)))
        }
    }

    private func expectNear(_ image: CGImage, _ reference: Double, _ what: String) {
        let actual = Double(Pixels.center(image, in: Pixels.linear))
        #expect(abs(actual / reference - 1) < 0.1, "\(what): \(actual), one tone map gives \(reference)")
    }

    @Test func theDecodedFrameDecides() async throws {
        try await withHLG { asset, _ in
            let track = await VideoColorInfo.load(from: asset)
            #expect(track.range == .hlg)
            #expect(track.hasTaggedHDRTransfer)
            let sdr = try await TestMovie.frame(of: asset)
            #expect(track.asDecoded(in: sdr).range == .sdr)
            let hdr = try await TestMovie.frame(of: asset, range: .matchSource)
            #expect(track.asDecoded(in: hdr).range == .hlg)
        }
    }

    @Test func stills() async throws {
        let lut = try Tables.identity()
        try await withHLG { asset, once in
            let track = await VideoColorInfo.load(from: asset)
            let hdr = try await TestMovie.frame(of: asset, range: .matchSource)
            expectNear(try lut.render(hdr, source: track), once, "decoded as recorded")

            let sdr = try await TestMovie.frame(of: asset)
            expectNear(
                try lut.render(sdr, source: track), Double(Pixels.center(sdr, in: Pixels.linear)), "decoded as SDR"
            )
        }
    }

    /// A composition tagged Rec. 709 receives frames AVFoundation has already
    /// converted from HLG. Its conversion lands within 6 % of ours.
    @Test func video() async throws {
        let lut = try Tables.identity()
        try await withHLG { asset, once in
            let (composition, plan) = try await lut.videoComposition(for: asset)
            #expect(plan.toneMapToSDR, "the track's plan still asks for a tone map")
            expectNear(try await TestMovie.frame(of: asset, composition: composition), once, "video")
        }
    }
}
