//
//  PreparedLUT.swift
//  TrimlyLUTKit
//
//  The grade itself: a table, the colour plan it is applied under, and the
//  filters in the order the plan asks for. Every way to grade, from a still to
//  a composition's frame handler, ends in `apply(to:deliveredIn:)`.
//

import TrimlyMediaKit
@preconcurrency import CoreFoundation
import CoreGraphics
import CoreImage
import Foundation

/// A table together with the plan to apply it under: all that grading a frame
/// needs. Make it once per source and use it for every frame.
public nonisolated struct PreparedLUT: Sendable {
    /// The table, at the strength it is applied with.
    public let lut: LUT
    /// The colour plan, which also describes the output.
    public let plan: LUTColorPlan

    /// Pairs a table with a plan. ``LUT/prepare(source:input:output:intensity:)``
    /// makes both.
    public init(lut: LUT, plan: LUTColorPlan) {
        self.lut = lut
        self.plan = plan
    }

    /// Grades one frame. The result keeps the frame's extent, is not rendered
    /// yet, and holds HDR as values above 1.
    ///
    /// The steps, in the plan's order:
    /// 1. tone-map the frame to SDR when an HDR source feeds an SDR table,
    /// 2. encode the working-space image into the table's input space,
    /// 3. look it up,
    /// 4. decode the looked-up values out of the table's **output** space.
    ///
    /// Render the result with a context from ``LUTRenderContext`` or another
    /// one that works in extended linear sRGB at half float. In a smaller or
    /// gamma-encoded working space HDR clips and filters blend codes, not light.
    ///
    /// - Parameters:
    ///   - frame: the frame, before or after your own filters.
    ///   - frameSpace: the colour space the decoder handed the frame over in,
    ///     `frame.colorSpace` when `nil`. Geometry filters drop the tag, so
    ///     read it before them and pass it here. It decides two things: a frame
    ///     that was already tone-mapped is not tone-mapped again, and a frame
    ///     decoded as sRGB, as one without a transfer function is, is looked up
    ///     in its sRGB codes. If no space is known, the plan is used as it is.
    /// - Throws: ``LUTError/filterUnavailable``.
    public func apply(to frame: CIImage, deliveredIn frameSpace: CGColorSpace? = nil) throws -> CIImage {
        // Steps 2–4 are spelled out instead of using
        // `CIColorCubeWithColorSpace`, whose single colour space serves both
        // directions: it reads an HLG/PQ LUT's output codes back in the input's
        // space, so a "→ HLG" LUT's reference white comes out at half of SDR
        // white and its peak with no headroom at all.
        let delivered = frameSpace ?? frame.colorSpace
        // No space at all says nothing about the pixels; keep the plan.
        let plan = delivered.map { self.plan.asDelivered(in: $0) } ?? self.plan
        var image = frame

        if plan.toneMapToSDR {
            image = try plan.sourceRange.toneMappedToSDR(image)
        }

        let fallback = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let inputSpace = CGColorSpace(name: plan.cubeInputSpaceName(forFrameIn: delivered)) ?? fallback
        let outputSpace = CGColorSpace(name: plan.cubeOutputSpaceName) ?? fallback

        guard let encoded = image.matchedFromWorkingSpace(to: inputSpace),
              let filter = CIFilter(name: "CIColorCube") else {
            throw LUTError.filterUnavailable
        }
        filter.setValue(encoded, forKey: kCIInputImageKey)
        filter.setValue(lut.dimension, forKey: "inputCubeDimension")
        filter.setValue(lut.rgbaFloat32, forKey: "inputCubeData")
        filter.setValue(true, forKey: "inputExtrapolate")
        guard let looked = filter.outputImage,
              let output = looked.matchedToWorkingSpace(from: outputSpace)?
                .cropped(to: frame.extent) else {
            throw LUTError.filterUnavailable
        }
        return output
    }

    /// Grades one frame like ``apply(to:deliveredIn:)``, and hands back the
    /// frame as it was given when that throws: no lookup and no tone map.
    ///
    /// For a render where an ungraded frame is better than none, such as a
    /// preview with filters of your own. Nothing tells you that it happened.
    /// What comes back is the frame you passed, with any filters you had
    /// already applied to it.
    ///
    /// - Parameters: as for ``apply(to:deliveredIn:)``.
    public func applyOrPassThrough(to frame: CIImage, deliveredIn frameSpace: CGColorSpace? = nil) -> CIImage {
        (try? apply(to: frame, deliveredIn: frameSpace)) ?? frame
    }

    /// Grades a still and renders it, tagged and formatted as
    /// ``LUTColorPlan/makeCGImage(from:)`` says.
    ///
    /// - Throws: ``LUTError/filterUnavailable`` or ``LUTError/renderFailed``.
    public func render(_ image: CGImage) throws -> CGImage {
        try plan.makeCGImage(from: apply(to: CIImage(cgImage: image)))
    }
}

extension LUT {
    /// Prepares this table for one source: applies the intensity, which is too
    /// slow to do per frame, and makes the colour plan.
    ///
    /// - Parameters:
    ///   - source: the source, as ``VideoColorInfo/load(from:)-(AVAsset)`` or
    ///     ``VideoColorInfo/asDecoded(in:)`` describes it.
    ///   - input: what the table expects to be fed.
    ///   - output: the encoding the table writes.
    ///   - intensity: strength within 0…1; see ``blended(intensity:)`` for what
    ///     0 still does.
    public func prepare(
        source: VideoColorInfo,
        input: LUTInput = .automatic,
        output: MediaDynamicRange = .sdr,
        intensity: Double = 1
    ) -> PreparedLUT {
        PreparedLUT(
            lut: blended(intensity: intensity),
            plan: LUTColorPlan(source: source, input: input, output: output)
        )
    }
}
