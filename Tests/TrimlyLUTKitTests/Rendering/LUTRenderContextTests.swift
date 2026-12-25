//
//  LUTRenderContextTests.swift
//  TrimlyLUTKitTests
//
//  One context per configuration, all of them working in linear light.
//

import TrimlyMediaKit
import AVFoundation
import CoreGraphics
import CoreImage
import Testing
@testable import TrimlyLUTKit

@Suite("Render contexts")
struct LUTRenderContextTests {
    private func plan(_ source: VideoColorInfo = .unknownSDR, _ output: MediaDynamicRange = .sdr) -> LUTColorPlan {
        LUTColorPlan(source: source, input: .automatic, output: output)
    }

    @Test func plansOfOneShapeShareOneContext() {
        let p3 = VideoColorInfo(
            range: .sdr,
            primaries: AVVideoColorPrimaries_P3_D65,
            transferFunction: AVVideoTransferFunction_ITU_R_709_2,
            yCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_709_2
        )
        let first = LUTRenderContext.context(for: plan())
        #expect(first === LUTRenderContext.context(for: plan(p3)))
        #expect(first === LUTRenderContext.context(output: Pixels.sRGB))
        #expect(first !== LUTRenderContext.context(for: plan(.unknownSDR, .hlg)))
        #expect(first !== LUTRenderContext.context(for: plan(), memoryTarget: 512))
        #expect(first !== LUTRenderContext.context(format: .RGBA8, output: Pixels.sRGB))
    }

    @Test func theWorkingSpaceIsLinearHalfFloat() {
        let context = LUTRenderContext.context(for: plan())
        #expect(context.workingColorSpace?.name == CGColorSpace.extendedLinearSRGB)
        #expect(context.workingFormat == .RGBAh)
    }

    /// Every filter in a graph runs in the context's working space. The average
    /// of black and white is linear 0.5, sRGB code 0.735; averaging the *codes*
    /// would give 0.5.
    @Test func filtersRunInLinearLight() throws {
        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, colorSpace: Pixels.sRGB)!)
            .cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, colorSpace: Pixels.sRGB)!)
            .cropped(to: CGRect(x: 1, y: 0, width: 1, height: 1))
        let average = try #require(CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: white.composited(over: black),
            kCIInputExtentKey: CIVector(cgRect: CGRect(x: 0, y: 0, width: 2, height: 1)),
        ])?.outputImage)

        let code = Pixels.green(
            of: average, at: .zero, in: Pixels.sRGB, context: LUTRenderContext.context(for: plan())
        )
        #expect(abs(code - 0.735) < 0.01, "averaged in the working space: \(code)")
    }
}
