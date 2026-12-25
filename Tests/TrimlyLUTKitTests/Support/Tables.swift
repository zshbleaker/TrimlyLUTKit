//
//  Tables.swift
//  TrimlyLUTKitTests
//
//  Tables made of numbers, so that no test needs a LUT file.
//

import Foundation
@testable import TrimlyLUTKit

enum Tables {
    /// A 2³ table whose every entry is `value`: the output code, whatever the input.
    static func constant(_ value: Float) throws -> LUT {
        try grid(2) { _, _, _ in (value, value, value) }
    }

    /// A 2³ table that returns its input.
    static func identity() throws -> LUT {
        try grid(2) { ($0, $1, $2) }
    }

    /// `1 − x`, which is exact under trilinear interpolation on a 2³ grid.
    static func inverting() throws -> LUT {
        try grid(2) { (1 - $0, 1 - $1, 1 - $2) }
    }

    /// Every colour becomes pure blue.
    static func blue() throws -> LUT {
        try grid(2) { _, _, _ in (0, 0, 1) }
    }

    /// A table Core Image refuses, so that the lookup fails: it has a size and
    /// no numbers, which only this module can make.
    static func unusable() -> LUT {
        LUT(uncheckedDimension: 2, rgbaFloat32: Data())
    }

    static func grid(
        _ dimension: Int, _ entry: (Float, Float, Float) -> (Float, Float, Float)
    ) throws -> LUT {
        var values: [Float] = []
        let last = Float(max(dimension - 1, 1))
        for blue in 0..<dimension { for green in 0..<dimension { for red in 0..<dimension {
            let (r, g, b) = entry(Float(red) / last, Float(green) / last, Float(blue) / last)
            values += [r, g, b, 1]
        } } }
        return try LUT(dimension: dimension, rgbaFloat32: data(values))
    }

    static func data(_ values: [Float]) -> Data {
        values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    static func floats(_ lut: LUT) -> [Float] {
        lut.rgbaFloat32.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    /// The text of an identity `.cube` file, with `header` ahead of its size.
    static func cubeText(header: String = "", dimension: Int = 2, extraEntries: Int = 0) -> String {
        var text = header + "LUT_3D_SIZE \(dimension)\n"
        for blue in 0..<dimension { for green in 0..<dimension { for red in 0..<dimension {
            let scale = Float(max(dimension - 1, 1))
            text += "\(Float(red) / scale) \(Float(green) / scale) \(Float(blue) / scale)\n"
        } } }
        for _ in 0..<extraEntries { text += "0.5 0.5 0.5\n" }
        return text
    }
}
