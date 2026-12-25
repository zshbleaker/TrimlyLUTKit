//
//  Samples.swift
//  PublicAPITests
//
//  Tables, pictures and a short movie made of numbers, so that no test needs a
//  file of anybody's.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import CoreVideo
import Foundation
import TrimlyLUTKit

enum Samples {
    struct WritingFailed: Error {}

    /// The space a Rec. 709-tagged video frame is decoded in.
    static let rec709 = CGColorSpace(name: CGColorSpace.coreMedia709)!

    /// The two halves of every sample picture, as 8-bit codes.
    static let dark: UInt8 = 0x40
    static let light: UInt8 = 0xC0

    /// The numbers of a table that turns every code `x` into `1 − x`.
    static let invertingValues: Data = {
        var values: [Float] = []
        for blue in 0..<2 { for green in 0..<2 { for red in 0..<2 {
            values += [Float(1 - red), Float(1 - green), Float(1 - blue), 1]
        } } }
        return values.withUnsafeBufferPointer { Data(buffer: $0) }
    }()

    /// The same table as `.cube` text.
    static let invertingText = Data("""
    LUT_3D_SIZE 2
    1 1 1
    0 1 1
    1 0 1
    0 0 1
    1 1 0
    0 1 0
    1 0 0
    0 0 0
    """.utf8)

    static func inverting() throws -> LUT {
        try LUT(dimension: 2, rgbaFloat32: invertingValues)
    }

    /// A picture that is dark on the left and light on the right.
    static func picture(in space: CGColorSpace, width: Int = 160, height: Int = 120) -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let code = x < width / 2 ? dark : light
                for component in 0..<3 { bytes[(y * width + x) * 4 + component] = code }
            }
        }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: CGDataProvider(data: Data(bytes) as CFData)!,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    /// The green code, 0…1 in `space`, in the middle of the left half.
    static func leftCode(of image: CGImage, in space: CGColorSpace) -> Float {
        var pixel = [Float](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { raw in
            LUTRenderContext.context(output: space).render(
                CIImage(cgImage: image),
                toBitmap: raw.baseAddress!,
                rowBytes: 16,
                bounds: CGRect(x: image.width / 4, y: image.height / 2, width: 1, height: 1),
                format: .RGBAf,
                colorSpace: space
            )
        }
        return pixel[1]
    }

    static func temporaryURL(_ pathExtension: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("lut-api-\(UUID().uuidString).\(pathExtension)")
    }

    static func firstFrame(of asset: AVAsset, composition: AVVideoComposition? = nil) async throws -> CGImage {
        nonisolated(unsafe) let generator = AVAssetImageGenerator(asset: asset)
        generator.videoComposition = composition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: .zero).image
    }

    /// A few frames of the picture, tagged Rec. 709. ProRes, so that no test
    /// competes for a hardware encoder.
    static func withMovie<T>(_ body: (AVURLAsset) async throws -> T) async throws -> T {
        let url = temporaryURL("mov")
        defer { try? FileManager.default.removeItem(at: url) }
        try await writeMovie(to: url)
        return try await body(AVURLAsset(url: url))
    }

    private static func writeMovie(to url: URL) async throws {
        let width = 160
        let height = 120
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.proRes422,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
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
    }

    private static func paint(_ pixels: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(pixels, [])
        defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
        guard let base = CVPixelBufferGetBaseAddress(pixels) else { return }
        let width = CVPixelBufferGetWidth(pixels)
        let rowBytes = CVPixelBufferGetBytesPerRow(pixels)
        for y in 0..<CVPixelBufferGetHeight(pixels) {
            let row = base.advanced(by: y * rowBytes)
            memset(row, Int32(dark), width / 2 * 4)
            memset(row.advanced(by: width / 2 * 4), Int32(light), width / 2 * 4)
        }
    }
}
