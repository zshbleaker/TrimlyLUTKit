//
//  TestMovie.swift
//  TrimlyLUTKitTests
//
//  Short generated movies with known codes and known tags. ProRes, so that the
//  tests never compete for the hardware encoder sessions of a parallel suite.
//

import AVFoundation
import CoreImage
import CoreVideo
import Foundation

enum TestMovie {
    struct WritingFailed: Error {}

    static let size = CGSize(width: 160, height: 120)

    static let rec709Tags = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ]
    static let hlgTags = [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020,
    ]

    /// A flat gray. The BGRA buffers are untagged, so the writer *labels* them
    /// with `tags` instead of converting them: `code` is the recorded signal.
    static func withGray<T>(
        code: UInt8, tags: [String: String], _ body: (AVURLAsset) async throws -> T
    ) async throws -> T {
        try await withMovie(settings: [AVVideoColorPropertiesKey: tags], body) { pixels in
            fill(pixels, code: code)
        }
    }

    /// A flat gray whose tags sit on the buffers, which is the way to leave
    /// the transfer function out.
    static func withTransferUntaggedGray<T>(
        code: UInt8, primaries: CFString, matrix: CFString, _ body: (AVURLAsset) async throws -> T
    ) async throws -> T {
        try await withMovie(settings: [:], body) { pixels in
            fill(pixels, code: code)
            CVBufferSetAttachment(pixels, kCVImageBufferColorPrimariesKey, primaries, .shouldPropagate)
            CVBufferRemoveAttachment(pixels, kCVImageBufferTransferFunctionKey)
            CVBufferSetAttachment(pixels, kCVImageBufferYCbCrMatrixKey, matrix, .shouldPropagate)
        }
    }

    /// Four differently coloured quadrants, so that a frame the filter did not
    /// replace is recognised.
    static func withQuadrants<T>(_ body: (AVURLAsset) async throws -> T) async throws -> T {
        try await withMovie(settings: [AVVideoColorPropertiesKey: rec709Tags], body) { pixels in
            CVPixelBufferLockBaseAddress(pixels, [])
            defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
            guard let base = CVPixelBufferGetBaseAddress(pixels) else { return }
            let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
            for y in 0..<Int(size.height) {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self)
                for x in 0..<Int(size.width) {
                    let bgr: (UInt8, UInt8, UInt8) = switch (x >= Int(size.width / 2), y >= Int(size.height / 2)) {
                    case (false, false): (0, 0, 255)
                    case (true, false): (0, 255, 0)
                    case (false, true): (255, 0, 0)
                    case (true, true): (0, 255, 255)
                    }
                    (row[x * 4], row[x * 4 + 1], row[x * 4 + 2], row[x * 4 + 3]) = (bgr.0, bgr.1, bgr.2, 255)
                }
            }
        }
    }

    /// The first frame, as the decoder or `composition` delivers it.
    static func frame(
        of asset: AVAsset,
        composition: AVVideoComposition? = nil,
        range: AVAssetImageGenerator.DynamicRangePolicy = .forceSDR
    ) async throws -> CGImage {
        nonisolated(unsafe) let generator = AVAssetImageGenerator(asset: asset)
        generator.videoComposition = composition
        generator.dynamicRangePolicy = range
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: .zero).image
    }

    // MARK: - Writing

    private static func fill(_ pixels: CVPixelBuffer, code: UInt8) {
        CVPixelBufferLockBaseAddress(pixels, [])
        defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
        if let base = CVPixelBufferGetBaseAddress(pixels) {
            memset(base, Int32(code), CVPixelBufferGetDataSize(pixels))
        }
    }

    private static func withMovie<T>(
        settings: [String: Any],
        _ body: (AVURLAsset) async throws -> T,
        paint: (CVPixelBuffer) -> Void
    ) async throws -> T {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lut-movie-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.proRes422,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
        ].merging(settings) { $1 })
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height),
            ]
        )
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? WritingFailed() }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<5 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(2))
            }
            guard let pool = adaptor.pixelBufferPool else { throw WritingFailed() }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let pixels = buffer else { throw WritingFailed() }
            paint(pixels)
            guard adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30)) else {
                throw writer.error ?? WritingFailed()
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? WritingFailed() }
        return try await body(AVURLAsset(url: url))
    }
}
