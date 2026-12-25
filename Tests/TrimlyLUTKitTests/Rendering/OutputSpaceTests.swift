//
//  OutputSpaceTests.swift
//  TrimlyLUTKitTests
//
//  What a table's *output* values mean.
//
//  A table declared as "→ HLG" or "→ PQ" writes HLG/PQ code values into its
//  entries. `CIColorCubeWithColorSpace` has a single colour-space parameter: it
//  converts the input into that space for the lookup **and reads the looked-up
//  value back out of the same space**. With an SDR input that decodes HLG codes
//  as SDR: HLG reference white (0.75, about 203 nit) comes out at about half of
//  SDR white, and the HLG peak lands on SDR white with no headroom at all.
//
//  An identity table cannot see this: identity is the one table whose output
//  means the same thing in any space. A constant table can. Its output is a
//  fixed code value, so reading the render back in the table's declared output
//  space must return that code value unchanged.
//

import TrimlyMediaKit
import CoreGraphics
import CoreImage
import Testing
@testable import TrimlyLUTKit

@Suite("Output space")
struct OutputSpaceTests {
    private static func solid(_ gray: CGFloat, space: CGColorSpace) -> CIImage {
        CIImage(color: CIColor(red: gray, green: gray, blue: gray, colorSpace: space)!)
            .cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
    }

    private static func space(_ range: MediaDynamicRange) -> CGColorSpace {
        switch range {
        case .sdr: return Pixels.rec709
        case .hlg: return Pixels.hlg
        case .pq: return Pixels.pq
        }
    }

    private static func source(_ range: MediaDynamicRange) -> VideoColorInfo {
        VideoColorInfo(range: range, primaries: nil, transferFunction: nil, yCbCrMatrix: nil)
    }

    /// Every (source, output) pair whose input and output spaces differ, plus
    /// the matched ones as a control.
    @Test(arguments: [
        (MediaDynamicRange.sdr, MediaDynamicRange.hlg, Float(0.75)),
        (.sdr, .pq, Float(0.58)),
        (.hlg, .pq, Float(0.58)),
        (.pq, .hlg, Float(0.75)),
        (.sdr, .sdr, Float(0.5)),
        (.hlg, .hlg, Float(0.75)),
    ])
    func constantTableReadsBackAsItsOwnCodeValue(
        source: MediaDynamicRange, output: MediaDynamicRange, code: Float
    ) throws {
        let grade = try Tables.constant(code).prepare(source: Self.source(source), output: output)
        let graded = try grade.apply(to: Self.solid(0.3, space: Self.space(source)))

        let readBack = Pixels.green(
            of: graded, at: .zero, in: Self.space(output), context: LUTRenderContext.context(for: grade.plan)
        )
        #expect(
            abs(readBack - code) < 0.01,
            "\(source.rawValue)→\(output.rawValue): table wrote \(code), render reads \(readBack)"
        )
    }

    /// The visible consequence, in linear light: an HLG table's peak must carry
    /// headroom above SDR white.
    @Test func hlgTableProducesHeadroom() throws {
        let grade = try Tables.constant(1).prepare(source: Self.source(.sdr), output: .hlg)
        let peak = try grade.apply(to: Self.solid(0.5, space: Pixels.sRGB))

        #expect(Pixels.green(
            of: peak, at: .zero, in: Pixels.linear, context: LUTRenderContext.context(for: grade.plan)
        ) > 1.5)
    }

    @Test func theExtentStays() throws {
        let frame = Self.solid(0.5, space: Pixels.sRGB).transformed(by: CGAffineTransform(translationX: 3, y: 5))
        #expect(try Tables.blue().prepare(source: .unknownSDR).apply(to: frame).extent == frame.extent)
    }
}
