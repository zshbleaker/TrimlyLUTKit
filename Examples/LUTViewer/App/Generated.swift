//
//  Generated.swift
//  LUTViewer
//
//  A picture and a table made from formulas, so that the app shows something
//  before any file is open.
//

import CoreGraphics
import Foundation
import TrimlyLUTKit

nonisolated enum Generated {
    /// More contrast and a warmer tone: a 17³ table for SDR.
    static func table() -> LUT {
        let dimension = 17
        var values: [Float] = []
        func curve(_ step: Int) -> Float {
            let x = Float(step) / Float(dimension - 1)
            return (x + x * x * (3 - 2 * x)) / 2
        }
        for blue in 0..<dimension {
            for green in 0..<dimension {
                for red in 0..<dimension {
                    values += [min(curve(red) * 1.06, 1), curve(green), curve(blue) * 0.9, 1]
                }
            }
        }
        // Every number above is finite and within 0…1.
        return try! LUT(
            dimension: dimension,
            rgbaFloat32: values.withUnsafeBufferPointer { Data(buffer: $0) }
        )
    }

    /// Hues that get darker downwards, over a gray ramp.
    static func picture() -> CGImage {
        let width = 640
        let height = 360
        let hues = height * 2 / 3
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let across = Double(x) / Double(width - 1)
                let value = 1 - 0.7 * Double(y) / Double(hues)
                for (component, offset) in [0.0, 4, 2].enumerated() {
                    let wheel = abs((across * 6 + offset).truncatingRemainder(dividingBy: 6) - 3) - 1
                    let code = y < hues ? value * (0.3 + 0.7 * min(max(wheel, 0), 1)) : across
                    bytes[(y * width + x) * 4 + component] = UInt8(code * 255)
                }
            }
        }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: CGDataProvider(data: Data(bytes) as CFData)!,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )!
    }
}
