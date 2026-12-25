//
//  Pixels.swift
//  TrimlyLUTKitTests
//
//  Reads pixels as numbers in a stated colour space, and makes small tagged
//  bitmaps.
//

import CoreGraphics
import CoreImage
import Foundation

enum Pixels {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    /// The space a Rec. 709-tagged video frame is decoded in.
    static let rec709 = CGColorSpace(name: CGColorSpace.coreMedia709)!
    static let hlg = CGColorSpace(name: CGColorSpace.itur_2100_HLG)!
    static let pq = CGColorSpace(name: CGColorSpace.itur_2100_PQ)!
    static let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

    /// One pixel's green value, as a float code in `space`.
    static func green(
        of image: CIImage, at point: CGPoint, in space: CGColorSpace, context: CIContext
    ) -> Float {
        var pixel = [Float](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { raw in
            context.render(
                image,
                toBitmap: raw.baseAddress!,
                rowBytes: 16,
                bounds: CGRect(x: point.x, y: point.y, width: 1, height: 1),
                format: .RGBAf,
                colorSpace: space
            )
        }
        return pixel[1]
    }

    /// The centre's green value, as a float code in `space`.
    static func center(_ image: CGImage, in space: CGColorSpace) -> Float {
        green(
            of: CIImage(cgImage: image),
            at: CGPoint(x: image.width / 2, y: image.height / 2),
            in: space,
            context: CIContext(options: [.workingColorSpace: linear, .workingFormat: CIFormat.RGBAf])
        )
    }

    /// A 1-pixel-tall image as linear extended sRGB, so that values from
    /// different output spaces compare directly and HDR shows up as > 1.
    static func linearRow(_ image: CGImage) -> [Double] {
        let context = CIContext(options: [
            .workingColorSpace: linear, .workingFormat: CIFormat.RGBAf, .outputColorSpace: linear,
        ])
        let source = CIImage(cgImage: image)
        return (0..<image.width).map {
            Double(green(of: source, at: CGPoint(x: $0, y: 0), in: linear, context: context))
        }
    }

    /// A 1-pixel-tall ramp of the given 8-bit codes, tagged `space`.
    static func ramp(_ codes: [UInt8], space: CGColorSpace) -> CGImage {
        let bytes = codes.flatMap { code -> [UInt8] in [code, code, code, 255] }
        return CGImage(
            width: codes.count,
            height: 1,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: codes.count * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: CGDataProvider(data: Data(bytes) as CFData)!,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }
}
