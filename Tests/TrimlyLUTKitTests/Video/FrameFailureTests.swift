//
//  FrameFailureTests.swift
//  TrimlyLUTKitTests
//
//  What happens to a frame the table cannot be applied to, and that the choice
//  changes nothing about a frame it can be applied to.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import Testing
@testable import TrimlyLUTKit

@Suite("A frame that cannot be graded", .serialized)
struct FrameFailureTests {
    /// Every frame of the composition as an encoder would get it, without the
    /// padding of its rows. Throws what ends the reading.
    private func frames(
        of asset: AVAsset, composition: AVVideoComposition, plan: LUTColorPlan
    ) async throws -> [Data] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderVideoCompositionOutput(
            videoTracks: try await asset.loadTracks(withMediaType: .video),
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: plan.pixelFormat]
        )
        output.videoComposition = composition
        reader.add(output)
        #expect(reader.startReading())
        var frames: [Data] = []
        while let sample = output.copyNextSampleBuffer() {
            if let pixels = CMSampleBufferGetImageBuffer(sample) { frames.append(bytes(of: pixels)) }
        }
        if reader.status == .failed, let error = reader.error { throw error }
        return frames
    }

    /// The visible bytes of a BGRA or 10-bit 4:2:0 buffer.
    private func bytes(of pixels: CVPixelBuffer) -> Data {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        var data = Data()
        if CVPixelBufferIsPlanar(pixels) {
            for plane in 0..<CVPixelBufferGetPlaneCount(pixels) {
                guard let base = CVPixelBufferGetBaseAddressOfPlane(pixels, plane) else { continue }
                // Luma is one 16-bit value a pixel, chroma two.
                let length = CVPixelBufferGetWidthOfPlane(pixels, plane) * (plane == 0 ? 2 : 4)
                for row in 0..<CVPixelBufferGetHeightOfPlane(pixels, plane) {
                    let start = base + row * CVPixelBufferGetBytesPerRowOfPlane(pixels, plane)
                    data.append(start.assumingMemoryBound(to: UInt8.self), count: length)
                }
            }
        } else if let base = CVPixelBufferGetBaseAddress(pixels) {
            for row in 0..<CVPixelBufferGetHeight(pixels) {
                let start = base + row * CVPixelBufferGetBytesPerRow(pixels)
                data.append(start.assumingMemoryBound(to: UInt8.self), count: CVPixelBufferGetWidth(pixels) * 4)
            }
        }
        return data
    }

    /// The image's values in linear light, HDR above 1.
    private func values(of image: CIImage, plan: LUTColorPlan) -> [Float] {
        let width = Int(image.extent.width)
        var values = [Float](repeating: 0, count: width * Int(image.extent.height) * 4)
        values.withUnsafeMutableBytes { raw in
            LUTRenderContext.context(for: plan).render(
                image, toBitmap: raw.baseAddress!, rowBytes: width * 16, bounds: image.extent,
                format: .RGBAf, colorSpace: Pixels.linear
            )
        }
        return values
    }

    /// The error itself, or one that holds it.
    private func contains(_ error: any Error, _ wanted: LUTError) -> Bool {
        if error as? LUTError == wanted { return true }
        return (error as NSError).underlyingErrors.contains { contains($0, wanted) }
    }

    @Test(arguments: [LUTFrameFailure?.none, .failFrame])
    func byDefaultTheFrameFails(policy: LUTFrameFailure?) async throws {
        try await TestMovie.withQuadrants { asset in
            let lut = Tables.unusable()
            let (composition, plan) = if let policy {
                try await lut.videoComposition(for: asset, onFrameFailure: policy)
            } else {
                try await lut.videoComposition(for: asset)
            }
            do {
                _ = try await frames(of: asset, composition: composition, plan: plan)
                Issue.record("a frame that was not graded was read")
            } catch {
                #expect(contains(error, .filterUnavailable), "\(error)")
            }
        }
    }

    @Test func passingThroughShowsAFailedFrameAsItWas() async throws {
        try await TestMovie.withQuadrants { asset in
            let (composition, plan) = try await Tables.unusable()
                .videoComposition(for: asset, onFrameFailure: .passThrough)
            let untouched = try await plan.videoComposition(for: asset) { $0 }

            let passed = try await frames(of: asset, composition: composition, plan: plan)
            #expect(passed.count == 5)
            #expect(try await passed == frames(of: asset, composition: untouched, plan: plan))
        }
    }

    @Test(arguments: [(LUTInput.automatic, MediaDynamicRange.sdr), (.cameraLog, .hlg)])
    func bothPoliciesGradeAGoodFrameAlike(input: LUTInput, output: MediaDynamicRange) async throws {
        let lut = try Tables.inverting()
        try await TestMovie.withQuadrants { asset in
            let failing = try await lut.videoComposition(for: asset, input: input, output: output, intensity: 0.8)
            let passing = try await lut.videoComposition(
                for: asset, input: input, output: output, intensity: 0.8, onFrameFailure: .passThrough
            )
            let graded = try await frames(of: asset, composition: failing.composition, plan: failing.plan)
            let untouched = try await failing.plan.videoComposition(for: asset) { $0 }

            #expect(passing.plan == failing.plan)
            #expect(passing.composition.colorPrimaries == failing.composition.colorPrimaries)
            #expect(passing.composition.colorTransferFunction == failing.composition.colorTransferFunction)
            #expect(passing.composition.colorYCbCrMatrix == failing.composition.colorYCbCrMatrix)
            #expect(try await graded == frames(of: asset, composition: passing.composition, plan: passing.plan))
            // The comparison would see a frame that had not been graded.
            #expect(try await graded != frames(of: asset, composition: untouched, plan: failing.plan))
        }
    }

    @Test(arguments: [MediaDynamicRange.sdr, .hlg])
    func applyOrPassThroughGradesAsApplyDoes(output: MediaDynamicRange) throws {
        let grade = try Tables.inverting().prepare(
            source: VideoColorInfo(colorSpace: Pixels.sRGB), output: output
        )
        let frame = CIImage(cgImage: Pixels.ramp([0, 64, 128, 192, 255], space: Pixels.sRGB))
        for delivered in [nil, Pixels.sRGB, Pixels.rec709] {
            let applied = try grade.apply(to: frame, deliveredIn: delivered)
            let orPassed = grade.applyOrPassThrough(to: frame, deliveredIn: delivered)
            #expect(values(of: orPassed, plan: grade.plan) == values(of: applied, plan: grade.plan))
            #expect(values(of: orPassed, plan: grade.plan) != values(of: frame, plan: grade.plan))
        }
    }

    @Test func applyOrPassThroughHandsBackTheFrameItWasGiven() {
        let frame = CIImage(cgImage: Pixels.ramp([0, 128, 255], space: Pixels.hlg))
        // An HDR source into an SDR table: the tone map comes before the
        // lookup, and must not stay on the frame when the lookup fails.
        let grade = Tables.unusable().prepare(source: VideoColorInfo(colorSpace: Pixels.hlg))
        #expect(grade.plan.toneMapToSDR)
        #expect(throws: LUTError.filterUnavailable) { try grade.apply(to: frame) }
        #expect(grade.applyOrPassThrough(to: frame) === frame)
        #expect(grade.applyOrPassThrough(to: frame, deliveredIn: Pixels.hlg) === frame)
    }
}
