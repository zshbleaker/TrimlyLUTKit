//
//  StillRenderingTests.swift
//  TrimlyLUTKitTests
//
//  Stills: their tags and formats, and what happens to HDR. Measured with an
//  identity table, reading the result back as linear extended sRGB:
//
//  | source (8-bit ramp) | linear values of codes 0 / 64 / 128 / 255 |
//  |---------------------|-------------------------------------------|
//  | sRGB                | 0 / 0.051 / 0.216 / 1.0                   |
//  | BT.2100 HLG         | 0 / 0.048 / 0.252 / **4.926**             |
//  | BT.2100 PQ          | 0 / 0.026 / 0.463 / **49.261**            |
//
//  So an HDR source arrives with values many times SDR white, which must be
//  tone-mapped for an SDR table and not clipped.
//

import TrimlyMediaKit
import CoreGraphics
import CoreImage
import Testing
@testable import TrimlyLUTKit

@Suite("Stills")
struct StillRenderingTests {
    /// The table's declared output is the still's output.
    @Test(arguments: [
        (MediaDynamicRange.sdr, CGColorSpace.sRGB as String, 8),
        (.hlg, CGColorSpace.itur_2100_HLG as String, 16),
        (.pq, CGColorSpace.itur_2100_PQ as String, 16),
    ])
    func tagsAndDepthFollowTheOutput(range: MediaDynamicRange, spaceName: String, bits: Int) throws {
        let still = try Tables.identity().render(
            Pixels.ramp([0, 64, 128, 255], space: Pixels.sRGB), output: range
        )
        #expect(still.colorSpace?.name as String? == spaceName)
        #expect(still.bitsPerComponent == bits)
    }

    /// An SDR source through an SDR identity table is the source.
    @Test func sdrThroughAnIdentityTableIsUntouched() throws {
        let source = Pixels.ramp([0, 64, 128, 255], space: Pixels.rec709)
        let values = Pixels.linearRow(try Tables.identity().render(source))
        let expected = Pixels.linearRow(source)
        for (actual, want) in zip(values, expected) {
            #expect(abs(actual - want) < 0.01, "got \(values), want \(expected)")
        }
    }

    /// Intensity 0 is the identity table, not a bypass: an image tagged plain
    /// sRGB is looked up in sRGB codes, and an SDR table's output is read as
    /// Rec. 709 ones.
    @Test func intensityZeroStillConverts() throws {
        let source = Pixels.ramp([128], space: Pixels.sRGB)
        let still = try Tables.inverting().render(source, intensity: 0)
        #expect(abs(Pixels.center(still, in: Pixels.rec709) - 128.0 / 255) < 0.01)
        #expect(Pixels.linearRow(still)[0] > Pixels.linearRow(source)[0] + 0.02)

        let hdr = try Tables.inverting().render(Pixels.ramp([255], space: Pixels.hlg), intensity: 0)
        #expect(hdr.colorSpace?.name == CGColorSpace.sRGB)
        #expect(Pixels.linearRow(hdr)[0] <= 1.001)
    }

    /// An HLG source arrives with mid-gray at 0.252 linear, brighter than the
    /// 0.216 an sRGB source of the same code gives, because HLG carries an OOTF.
    /// Converted into an SDR working space with no tone map it would collapse to
    /// 0.098. A mid-gray must stay a mid-gray.
    @Test(arguments: [MediaDynamicRange.sdr, .hlg])
    func hdrSourceIsToneMappedAndNotCrushed(output: MediaDynamicRange) throws {
        let codes: [UInt8] = [0, 64, 128, 255]
        let reference = Pixels.linearRow(Pixels.ramp(codes, space: Pixels.sRGB))
        let hdr = Pixels.linearRow(
            try Tables.identity().render(Pixels.ramp(codes, space: Pixels.hlg), output: output)
        )
        #expect(hdr[2] / reference[2] > 0.6, "HLG mid-gray crushed to \(hdr[2]) vs sRGB \(reference[2])")
    }

    /// What the caller says about the image wins over its colour space.
    @Test func aStatedSourceDecidesThePlan() throws {
        let image = Pixels.ramp([128], space: Pixels.rec709)
        let hlg = VideoColorInfo(range: .hlg, primaries: nil, transferFunction: nil, yCbCrMatrix: nil)
        // Read as HLG and written as HLG, where the image alone would be read
        // as SDR.
        let stated = try Tables.identity().render(image, source: hlg, output: .hlg)
        let inferred = try Tables.identity().render(image, output: .hlg)
        #expect(abs(Pixels.linearRow(stated)[0] - Pixels.linearRow(image)[0]) < 0.01)
        #expect(abs(Pixels.center(inferred, in: Pixels.hlg) - 128.0 / 255) < 0.01)
    }

    @Test func aStillCanBeMadeFromAGraphOfYourOwn() throws {
        let grade = try Tables.blue().prepare(source: .unknownSDR)
        let source = CIImage(cgImage: Pixels.ramp([10, 20, 30, 40], space: Pixels.sRGB))
        let still = try grade.plan.makeCGImage(
            from: grade.apply(to: source).cropped(to: CGRect(x: 1, y: 0, width: 2, height: 1))
        )
        #expect(still.width == 2)
        #expect(Pixels.center(still, in: Pixels.sRGB) < 0.01)
    }

    // MARK: - Tone mapping

    /// Codes are chosen inside each range's addressable window.
    /// `CIToneMapHeadroom` accepts at most 8x source headroom, which covers all
    /// of HLG (peak 4.93x) but only PQ up to about 1600 nits: code 200 → 6.635x
    /// is still separated, code 210 → 9.506x clips.
    @Test(arguments: [
        (MediaDynamicRange.hlg, [UInt8](arrayLiteral: 0, 128, 230, 255)),
        (MediaDynamicRange.pq, [UInt8](arrayLiteral: 0, 128, 170, 190)),
    ])
    func toneMapPreservesSeparationBetweenHighlights(range: MediaDynamicRange, codes: [UInt8]) throws {
        let source = CIImage(cgImage: Pixels.ramp(codes, space: range == .hlg ? Pixels.hlg : Pixels.pq))
        let mapped = try range.toneMappedToSDR(source)
        let context = LUTRenderContext.context(output: Pixels.sRGB)
        let values = Pixels.linearRow(try #require(
            context.createCGImage(mapped, from: mapped.extent, format: .RGBA8, colorSpace: Pixels.sRGB)
        ))
        #expect(values[2] < values[3] - 0.01, "\(range.rawValue) highlights merged: \(values)")
        #expect(values[1] < values[2], "\(range.rawValue) not monotonic: \(values)")
        #expect(values.allSatisfy { $0 <= 1.001 }, "\(range.rawValue) above SDR white: \(values)")
    }
}
