//
//  VideoComposition.swift
//  TrimlyLUTKit
//
//  The Core Image video composition a player, an image generator or an export
//  takes. Its colour tags follow the table's declared output, so a preview is
//  not forced to SDR.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import Foundation

/// What a video composition made by
/// ``LUT/videoComposition(for:input:output:intensity:onFrameFailure:)`` does
/// with a frame the table cannot be applied to.
public nonisolated enum LUTFrameFailure: Sendable, Equatable {
    /// The frame fails, and the error reaches you from the player item, the
    /// reader or the export session. Nothing is shown or written ungraded.
    case failFrame
    /// The frame is shown or written as the decoder delivered it, without the
    /// grade, and no error is reported. See
    /// ``PreparedLUT/applyOrPassThrough(to:deliveredIn:)``.
    case passThrough
}

extension LUT {
    /// Makes a video composition that grades every frame of `asset`, for a
    /// player item, an image generator, an asset reader or an export session.
    ///
    /// - Parameters:
    ///   - asset: the video. Its first video track says what the source is.
    ///   - input: what the table expects to be fed.
    ///   - output: the encoding the table writes, which is how the composition
    ///     is tagged.
    ///   - intensity: strength within 0…1; see ``blended(intensity:)`` for what
    ///     0 still does.
    ///   - onFrameFailure: what becomes of a frame that cannot be graded.
    ///     Choose ``LUTFrameFailure/passThrough`` only where an ungraded frame
    ///     is better than an error: an export then writes such a frame without
    ///     saying so.
    /// - Returns: the composition, and the plan with the colour tags, pixel
    ///   format and bit depth an encoder needs. Whether HDR survives an export
    ///   depends on the codec and container you choose.
    /// - Throws: what AVFoundation throws for an asset it cannot compose.
    ///   Success here does not mean that every frame will render: with
    ///   ``LUTFrameFailure/failFrame`` an error in a frame is passed to
    ///   AVFoundation, and reaches you as the error of the player item, reader
    ///   or export session.
    public func videoComposition(
        for asset: AVAsset,
        input: LUTInput = .automatic,
        output: MediaDynamicRange = .sdr,
        intensity: Double = 1,
        onFrameFailure: LUTFrameFailure = .failFrame
    ) async throws -> (composition: AVVideoComposition, plan: LUTColorPlan) {
        let grade = prepare(
            source: await VideoColorInfo.load(from: asset),
            input: input,
            output: output,
            intensity: intensity
        )
        let composition = try await grade.plan.videoComposition(for: asset) { frame in
            switch onFrameFailure {
            case .failFrame: return try grade.apply(to: frame)
            case .passThrough: return grade.applyOrPassThrough(to: frame)
            }
        }
        return (composition, grade.plan)
    }
}

extension LUTColorPlan {
    /// Makes a video composition whose frames are what `develop` returns,
    /// tagged as this plan declares (``colorProperties``).
    ///
    /// Use it to combine a grade with filters of your own:
    ///
    /// ```swift
    /// let composition = try await grade.plan.videoComposition(for: asset) { frame in
    ///     let delivered = frame.colorSpace
    ///     return try grade.apply(to: mirrored(frame), deliveredIn: delivered)
    /// }
    /// ```
    ///
    /// The render size is the video's own. If `develop` returns another size,
    /// set it with
    /// `AVVideoComposition.replacing(renderSize:colorProperties:)`.
    ///
    /// - Parameters:
    ///   - asset: the video.
    ///   - develop: makes the finished frame from the decoded one. It runs for
    ///     every frame, off the main thread, so prepare the table outside of it.
    ///     The frame's colour space says what the decoder delivered: in a
    ///     composition tagged Rec. 709 an HDR source arrives already
    ///     tone-mapped. An error thrown here fails the frame and is passed to
    ///     AVFoundation.
    public func videoComposition(
        for asset: AVAsset,
        develop: @escaping @Sendable (CIImage) throws -> CIImage
    ) async throws -> AVVideoComposition {
        let context = LUTRenderContext.context(for: self)
        // Safety: `AVAsset` is not Sendable, but this call only reads the asset
        // and the caller awaits it, so no other thread touches it meanwhile.
        nonisolated(unsafe) let sendableAsset = asset
        let composition = try await AVVideoComposition(applyingFiltersTo: sendableAsset) { params in
            AVCIImageFilteringResult(
                resultImage: try develop(params.sourceImage),
                ciContext: context
            )
        }
        // `nil` (an ungraded log source) leaves all three unset, which
        // propagates the source frames' own tags instead of converting them.
        guard let props = colorProperties else { return composition }
        return composition.replacing(colorProperties: props)
    }
}
