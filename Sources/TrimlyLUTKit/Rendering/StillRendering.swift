//
//  StillRendering.swift
//  TrimlyLUTKit
//
//  Where a graded still leaves Core Image: one place that formats and tags it,
//  whether the graph is the grade alone or an app's whole developed frame.
//

import TrimlyMediaKit
import CoreGraphics
import CoreImage
import Foundation

extension LUT {
    /// Grades a still.
    ///
    /// The result is tagged sRGB with 8 bits per component for an SDR table,
    /// and BT.2100 HLG or PQ in half float for one that writes those. When an
    /// HDR image was tone-mapped for an SDR table, the result is sRGB in half
    /// float.
    ///
    /// An image tagged plain sRGB is looked up in its sRGB codes, while an SDR
    /// table's output is read as Rec. 709 video codes, so even an identity
    /// table (or an intensity of 0) shifts the mid-tones of such an image. Skip
    /// the call to leave an image as it is.
    ///
    /// - Parameters:
    ///   - image: the decoded image.
    ///   - source: what the image is, when you know more than its colour space
    ///     says. For a frame of a video pass
    ///     ``VideoColorInfo/asDecoded(in:)`` of the track's.
    ///   - input: what the table expects to be fed.
    ///   - output: the encoding the table writes.
    ///   - intensity: strength within 0…1; see ``blended(intensity:)``. For
    ///     several images at one strength, ``prepare(source:input:output:intensity:)``
    ///     once and use ``PreparedLUT/render(_:)``.
    /// - Throws: ``LUTError/filterUnavailable`` or ``LUTError/renderFailed``.
    public func render(
        _ image: CGImage,
        source: VideoColorInfo? = nil,
        input: LUTInput = .automatic,
        output: MediaDynamicRange = .sdr,
        intensity: Double = 1
    ) throws -> CGImage {
        try prepare(
            source: source ?? VideoColorInfo(colorSpace: image.colorSpace),
            input: input,
            output: output,
            intensity: intensity
        ).render(image)
    }
}

extension LUTColorPlan {
    /// Renders the whole extent of a graded Core Image result to a bitmap,
    /// for a graph of your own around ``PreparedLUT/apply(to:deliveredIn:)``.
    ///
    /// An SDR output is tagged sRGB, the usual space of a still, although the
    /// same plan tags video Rec. 709 (``colorProperties``); an HDR one is tagged
    /// BT.2100 HLG or PQ. The bitmap has 8 bits per component, or half floats
    /// when HDR was involved anywhere (``involvesHDR``).
    ///
    /// Made for graded pictures: an ungraded SDR picture is rendered to 8-bit
    /// sRGB too, which loses a wide gamut. Render those in their own space.
    ///
    /// - Throws: ``LUTError/renderFailed``.
    public func makeCGImage(from rendered: CIImage) throws -> CGImage {
        guard let image = LUTRenderContext.context(for: self).createCGImage(
            rendered,
            from: rendered.extent,
            format: stillFormat,
            colorSpace: stillColorSpace
        ) else {
            throw LUTError.renderFailed
        }
        return image
    }

    /// Half-float whenever HDR is in the pipeline (source tone-map or HDR
    /// table), even if the tagged output is Rec. 709.
    private var stillFormat: CIFormat {
        involvesHDR ? .RGBAh : .RGBA8
    }

    var stillColorSpace: CGColorSpace {
        let name = isHDROutput ? cubeOutputSpaceName : CGColorSpace.sRGB
        return CGColorSpace(name: name) ?? CGColorSpaceCreateDeviceRGB()
    }
}
