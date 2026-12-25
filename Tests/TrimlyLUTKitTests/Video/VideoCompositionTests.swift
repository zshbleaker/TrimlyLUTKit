//
//  VideoCompositionTests.swift
//  TrimlyLUTKitTests
//
//  The composition keeps its frame handler through every change, tags what it
//  renders, and hands a failed frame's error to AVFoundation.
//
//  `replacing` rebuilds a composition field by field, and the handler has no
//  public accessor: it rides along inside `customVideoCompositorClass` +
//  `instructions`. A composition that merely *has* a compositor class proves
//  nothing about the filter still running, so these tests render pixels.
//

import TrimlyMediaKit
import AVFoundation
import CoreImage
import Testing
@testable import TrimlyLUTKit

@Suite("Video compositions", .serialized)
struct VideoCompositionTests {
    /// Whether every quadrant of `image` is blue. The movie's own quadrants
    /// are red, green, blue and yellow.
    private func isBlue(_ image: CGImage) -> Bool {
        let source = CIImage(cgImage: image)
        let context = CIContext()
        return [0.25, 0.75].allSatisfy { x in
            [0.25, 0.75].allSatisfy { y in
                var rgba = [UInt8](repeating: 0, count: 4)
                context.render(
                    source, toBitmap: &rgba, rowBytes: 4,
                    bounds: CGRect(
                        x: (Double(image.width) * x).rounded(), y: (Double(image.height) * y).rounded(),
                        width: 1, height: 1
                    ),
                    format: .RGBA8, colorSpace: Pixels.sRGB
                )
                return Int(rgba[2]) > Int(rgba[0]) + 50 && Int(rgba[2]) > Int(rgba[1]) + 50
            }
        }
    }

    @Test func theWholeEntryGradesAndTags() async throws {
        let lut = try Tables.blue()
        try await TestMovie.withQuadrants { asset in
            #expect(!isBlue(try await TestMovie.frame(of: asset)))
            let (composition, plan) = try await lut.videoComposition(for: asset)
            #expect(isBlue(try await TestMovie.frame(of: asset, composition: composition)))
            #expect(plan.colorProperties == TestMovie.rec709Tags)
            #expect(composition.colorPrimaries == AVVideoColorPrimaries_ITU_R_709_2)
            #expect(composition.colorTransferFunction == AVVideoTransferFunction_ITU_R_709_2)
            #expect(composition.colorYCbCrMatrix == AVVideoYCbCrMatrix_ITU_R_709_2)
            #expect(composition.renderSize == TestMovie.size)

            let hlg = try await lut.videoComposition(for: asset, input: .cameraLog, output: .hlg).composition
            #expect(hlg.colorTransferFunction == AVVideoTransferFunction_ITU_R_2100_HLG)
        }
    }

    @Test func intensityZeroLeavesRec709Alone() async throws {
        let lut = try Tables.inverting()
        try await TestMovie.withGray(code: 0x40, tags: TestMovie.rec709Tags) { asset in
            let composition = try await lut.videoComposition(for: asset, intensity: 0).composition
            let code = Pixels.center(try await TestMovie.frame(of: asset, composition: composition), in: Pixels.rec709)
            #expect(abs(code - 64.0 / 255) < 0.01, "\(code)")
        }
    }

    @Test func aHandlerOfYourOwnRunsUnderThePlansTags() async throws {
        try await TestMovie.withQuadrants { asset in
            let plan = LUTColorPlan(source: await VideoColorInfo.load(from: asset), input: .automatic, output: .sdr)
            let composition = try await plan.videoComposition(for: asset) {
                CIImage(color: CIColor(red: 0, green: 0, blue: 1)).cropped(to: $0.extent)
            }
            #expect(composition.colorPrimaries == AVVideoColorPrimaries_ITU_R_709_2)
            #expect(isBlue(try await TestMovie.frame(of: asset, composition: composition)))
        }
    }

    @Test func replacingTheRenderSizeKeepsTheHandlerAndTheTags() async throws {
        let lut = try Tables.blue()
        try await TestMovie.withQuadrants { asset in
            let graded = try await lut.videoComposition(for: asset).composition
            let smaller = graded.replacing(renderSize: CGSize(width: 80, height: 120))

            #expect(AVVideoComposition.carriesCustomCompositor(of: graded, into: smaller))
            #expect(smaller.renderSize == CGSize(width: 80, height: 120))
            #expect(smaller.colorPrimaries == graded.colorPrimaries)
            let image = try await TestMovie.frame(of: asset, composition: smaller)
            #expect(image.width == 80)
            #expect(image.height == 120)
            #expect(isBlue(image))
        }
    }

    @Test func aLostCompositorIsNoticed() async throws {
        try await TestMovie.withQuadrants { asset in
            let filtered = try await AVVideoComposition(applyingFiltersTo: asset) { params in
                AVCIImageFilteringResult(resultImage: params.sourceImage, ciContext: CIContext())
            }
            let bare = AVVideoComposition(configuration: AVVideoComposition.Configuration())

            #expect(filtered.customVideoCompositorClass != nil)
            #expect(!AVVideoComposition.carriesCustomCompositor(of: filtered, into: bare))
            #expect(AVVideoComposition.carriesCustomCompositor(of: filtered, into: filtered))
            // A composition that never had one has nothing to lose.
            #expect(AVVideoComposition.carriesCustomCompositor(of: bare, into: bare))
        }
    }

    // MARK: - A frame that fails

    /// An export must fail instead of writing ungraded frames, so the error has
    /// to come out of the reader, through the rebuild that sets the tags.
    @Test func aFramesErrorReachesTheReader() async throws {
        try await TestMovie.withQuadrants { asset in
            let plan = LUTColorPlan(source: await VideoColorInfo.load(from: asset), input: .automatic, output: .sdr)
            let composition = try await plan.videoComposition(for: asset) { _ in throw LUTError.renderFailed }

            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderVideoCompositionOutput(
                videoTracks: try await asset.loadTracks(withMediaType: .video),
                videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: plan.pixelFormat]
            )
            output.videoComposition = composition
            reader.add(output)
            #expect(reader.startReading())
            while output.copyNextSampleBuffer() != nil {}

            #expect(reader.status == .failed)
            let error = try #require(reader.error)
            #expect(contains(error, LUTError.renderFailed), "\(error)")
        }
    }

    /// The error itself, or one that holds it.
    private func contains(_ error: any Error, _ wanted: LUTError) -> Bool {
        if error as? LUTError == wanted { return true }
        return (error as NSError).underlyingErrors.contains { contains($0, wanted) }
    }
}
