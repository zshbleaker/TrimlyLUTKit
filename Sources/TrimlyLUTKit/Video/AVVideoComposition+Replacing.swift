//
//  AVVideoComposition+Replacing.swift
//  TrimlyLUTKit
//
//  Changes the render size or the colour tags of a finished composition, which
//  `init(applyingFiltersTo:applier:)` returns immutable.
//

import AVFoundation
import CoreGraphics
import Foundation
import os

extension AVVideoComposition {
    /// A copy with another render size, other output colour tags, or both. The
    /// frame handler and everything else stay as they are.
    ///
    /// - Parameters:
    ///   - renderSize: the new size; `nil` keeps the size.
    ///   - colorProperties: the new tags, with the keys
    ///     `AVVideoColorPrimariesKey`, `AVVideoTransferFunctionKey` and
    ///     `AVVideoYCbCrMatrixKey`; `nil` keeps the tags. All three are
    ///     replaced, so a key that is missing unsets its tag.
    public nonisolated func replacing(
        renderSize: CGSize? = nil,
        colorProperties: [String: String]? = nil
    ) -> AVVideoComposition {
        // The per-frame Core Image handler has no public accessor. It travels
        // inside the composition as `customVideoCompositorClass` +
        // `instructions`: an implementation detail, not a contract. This
        // package's tests render frames through `replacing`, so a system that
        // stops carrying it fails there; the check at the end reports it at
        // runtime instead of exporting without the grade and saying nothing.
        //
        // The copy is a field-by-field transcription of `Configuration`,
        // complete on purpose: a property a later SDK adds is carried over only
        // once it is listed here, so extend the list when the SDK does. Only
        // `renderSize` and the three colour tags may differ from the receiver.
        var config = Configuration()
        // Carried over unchanged.
        config.animationTool = animationTool
        config.customVideoCompositorClass = customVideoCompositorClass
        config.frameDuration = frameDuration
        config.instructions = instructions
        config.outputBufferDescription = outputBufferDescription
        config.renderScale = renderScale
        config.sourceSampleDataTrackIDs = sourceSampleDataTrackIDs
        config.sourceTrackIDForFrameTiming = sourceTrackIDForFrameTiming
        config.spatialVideoConfigurations = spatialVideoConfigurations
        #if !os(tvOS)
        config.perFrameHDRDisplayMetadataPolicy = perFrameHDRDisplayMetadataPolicy
        #endif
        // What the callers ask to change.
        config.renderSize = renderSize ?? self.renderSize
        if let colorProperties {
            config.colorPrimaries = colorProperties[AVVideoColorPrimariesKey]
            config.colorTransferFunction = colorProperties[AVVideoTransferFunctionKey]
            config.colorYCbCrMatrix = colorProperties[AVVideoYCbCrMatrixKey]
        } else {
            config.colorPrimaries = colorPrimaries
            config.colorTransferFunction = colorTransferFunction
            config.colorYCbCrMatrix = colorYCbCrMatrix
        }
        let copy = AVVideoComposition(configuration: config)
        if !Self.carriesCustomCompositor(of: self, into: copy) {
            Self.compositionLog.fault(
                "AVVideoComposition.replacing dropped the custom compositor: the per-frame filter (the LUT) is lost"
            )
            assertionFailure("AVVideoComposition.replacing dropped the custom compositor")
        }
        return copy
    }

    /// Whether `copy` still has the custom compositor `original` had: false
    /// only when the original had one and the copy has none, or another one.
    nonisolated static func carriesCustomCompositor(
        of original: AVVideoComposition,
        into copy: AVVideoComposition
    ) -> Bool {
        guard let originalClass = original.customVideoCompositorClass else { return true }
        guard let copyClass = copy.customVideoCompositorClass else { return false }
        return originalClass == copyClass
    }

    private nonisolated static let compositionLog = Logger(
        subsystem: "TrimlyLUTKit", category: "composition"
    )
}
