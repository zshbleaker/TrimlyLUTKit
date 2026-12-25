//
//  VideoExamples.swift
//  PublicAPITests
//
//  The code of the README about video and about a pipeline of your own, word
//  for word (`DocumentationTests` compares them), and what it gives.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import Testing
import TrimlyLUTKit

/// A player item that shows the graded video.
@MainActor
func playerItem(for asset: AVURLAsset, lut: LUT) async throws -> AVPlayerItem {
    let (composition, _) = try await lut.videoComposition(for: asset, input: .cameraLog, output: .sdr)
    let item = AVPlayerItem(asset: asset)
    item.videoComposition = composition
    return item
}

/// Writes the graded video to a new file.
func export(_ asset: AVURLAsset, lut: LUT, preset: String, to url: URL) async throws {
    let (composition, _) = try await lut.videoComposition(for: asset, input: .cameraLog, output: .sdr)
    guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
        throw CocoaError(.featureUnsupported)
    }
    session.videoComposition = composition
    try await session.export(to: url, as: .mov)
}

/// A player item that shows a frame it cannot grade as it was, instead of failing.
@MainActor
func forgivingPlayerItem(for asset: AVURLAsset, lut: LUT) async throws -> AVPlayerItem {
    let (composition, _) = try await lut.videoComposition(for: asset, onFrameFailure: .passThrough)
    let item = AVPlayerItem(asset: asset)
    item.videoComposition = composition
    return item
}

/// Mirrors the picture and grades it.
func mirroredComposition(of asset: AVURLAsset, lut: LUT) async throws -> AVVideoComposition {
    let source = await VideoColorInfo.load(from: asset)
    // Do this once, not in the frame handler.
    let grade = lut.prepare(source: source, input: .cameraLog, output: .sdr, intensity: 0.8)
    return try await grade.plan.videoComposition(for: asset) { frame in
        // Geometry filters drop the frame's colour space, so read it first.
        let delivered = frame.colorSpace
        let mirrored = frame.oriented(.upMirrored)
        return try grade.apply(to: mirrored, deliveredIn: delivered)
    }
}

/// Mirrors the picture and grades it; a frame it cannot grade is only mirrored.
func forgivingMirroredComposition(of asset: AVURLAsset, lut: LUT) async throws -> AVVideoComposition {
    let grade = lut.prepare(source: await VideoColorInfo.load(from: asset))
    return try await grade.plan.videoComposition(for: asset) { frame in
        grade.applyOrPassThrough(to: frame.oriented(.upMirrored), deliveredIn: frame.colorSpace)
    }
}

/// The middle square of a video in its own colour, without a table.
func squareComposition(of asset: AVURLAsset, side: CGFloat) async throws -> AVVideoComposition {
    let plan = LUTColorPlan.ungraded(source: await VideoColorInfo.load(from: asset))
    let composition = try await plan.videoComposition(for: asset) { frame in
        let x = (frame.extent.width - side) / 2
        let y = (frame.extent.height - side) / 2
        return frame
            .cropped(to: CGRect(x: x, y: y, width: side, height: side))
            .transformed(by: CGAffineTransform(translationX: -x, y: -y))
    }
    return composition.replacing(renderSize: CGSize(width: side, height: side))
}

@Suite("Video", .serialized)
struct VideoExampleTests {
    /// The dark half of the sample, seen through the inverting table.
    private let inverted = 1 - Float(Samples.dark) / 255

    private func leftCode(_ image: CGImage) -> Float {
        Samples.leftCode(of: image, in: Samples.rec709)
    }

    @Test("a player item carries the graded composition")
    func playing() async throws {
        let lut = try Samples.inverting()
        try await Samples.withMovie { asset in
            let composition = try #require(try await playerItem(for: asset, lut: lut).videoComposition)
            let frame = try await Samples.firstFrame(of: asset, composition: composition)
            #expect(abs(leftCode(frame) - inverted) < 0.02)
        }
    }

    @Test("an export writes graded frames")
    func exporting() async throws {
        let lut = try Samples.inverting()
        let url = Samples.temporaryURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await Samples.withMovie { asset in
            try await export(asset, lut: lut, preset: AVAssetExportPresetAppleProRes422LPCM, to: url)
        }
        let frame = try await Samples.firstFrame(of: AVURLAsset(url: url))
        #expect(abs(leftCode(frame) - inverted) < 0.02)
    }

    @Test("a frame handler of your own, with a geometry filter")
    func ownPipeline() async throws {
        let lut = try Samples.inverting()
        try await Samples.withMovie { asset in
            let composition = try await mirroredComposition(of: asset, lut: lut)
            let frame = try await Samples.firstFrame(of: asset, composition: composition)
            // The light half moved to the left, 80 % of the way to its inverse.
            let light = Float(Samples.light) / 255
            #expect(abs(leftCode(frame) - (light + (1 - 2 * light) * 0.8)) < 0.02)
        }
    }

    @Test("passing failed frames through leaves good frames graded")
    func forgiving() async throws {
        let lut = try Samples.inverting()
        try await Samples.withMovie { asset in
            let item = try await forgivingPlayerItem(for: asset, lut: lut)
            let composition = try #require(item.videoComposition)
            let frame = try await Samples.firstFrame(of: asset, composition: composition)
            #expect(abs(leftCode(frame) - inverted) < 0.02)

            let mirrored = try await Samples.firstFrame(
                of: asset, composition: try await forgivingMirroredComposition(of: asset, lut: lut)
            )
            #expect(abs(leftCode(mirrored) - (1 - Float(Samples.light) / 255)) < 0.02)
        }
    }

    @Test("an ungraded plan, at another render size")
    func ungraded() async throws {
        try await Samples.withMovie { asset in
            let composition = try await squareComposition(of: asset, side: 100)
            let frame = try await Samples.firstFrame(of: asset, composition: composition)
            #expect(frame.width == 100)
            #expect(frame.height == 100)
            #expect(abs(leftCode(frame) - Float(Samples.dark) / 255) < 0.02)
        }
    }

    @Test("the plan says what an encoder needs")
    func reading() async throws {
        let lut = try Samples.inverting()
        try await Samples.withMovie { asset in
            let (composition, plan) = try await lut.videoComposition(for: asset, output: .hlg)
            let output = AVAssetReaderVideoCompositionOutput(
                videoTracks: try await asset.loadTracks(withMediaType: .video),
                videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: plan.pixelFormat]
            )
            output.videoComposition = composition
            let reader = try AVAssetReader(asset: asset)
            reader.add(output)
            #expect(reader.startReading())
            let sample = try #require(output.copyNextSampleBuffer())
            let pixels = try #require(CMSampleBufferGetImageBuffer(sample))
            #expect(CVPixelBufferGetPixelFormatType(pixels) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
            reader.cancelReading()
            #expect(plan.isHDROutput && plan.involvesHDR && plan.isHighBitDepthOutput)
            #expect(plan.colorProperties?[AVVideoTransferFunctionKey] == AVVideoTransferFunction_ITU_R_2100_HLG)
        }
    }
}
