//
//  LUT.swift
//  TrimlyLUTKit
//
//  A 3D lookup table as Core Image reads it: the numbers and nothing else. It
//  knows no file, no name and no colour space; what its input and output codes
//  mean is said where it is used (`LUTInput`, `MediaDynamicRange`), because a
//  `.cube` file does not say it either.
//

import TrimlyMediaKit
import Foundation

/// A 3D lookup table: `dimension³` colours on a grid over the unit cube.
///
/// A table does not know what its numbers mean. Whether it expects camera log,
/// and whether it writes SDR, HLG or PQ codes, is given when it is used; see
/// ``LUTInput`` and ``MediaDynamicRange``.
///
/// Make one from a `.cube` file (``loadCube(from:)``), from the text of one
/// (``init(cubeData:)``) or from numbers (``init(dimension:rgbaFloat32:)``).
/// Reading a large file takes noticeable time, so keep the value and use it for
/// every picture.
public nonisolated struct LUT: Sendable {
    /// The dimensions a `.cube` text may declare. `CIColorCube` takes no larger one.
    static let dimensions = 1...128

    /// The dimensions supported for rendering and numeric construction.
    /// Text parsing also accepts a single point for compatibility.
    public static let gridDimensions = 2...128

    /// The number of grid points on each axis.
    public let dimension: Int

    /// The table's entries: `dimension³` of them, each red, green, blue and
    /// alpha as a native `Float`, with alpha 1.
    ///
    /// Red varies fastest, then green, then blue, which is the order of a
    /// `.cube` file: the entry for grid point (r, g, b) is number
    /// `r + g · dimension + b · dimension²`.
    public let rgbaFloat32: Data

    /// For tables made in this module, whose numbers are known to be right.
    init(uncheckedDimension dimension: Int, rgbaFloat32: Data) {
        self.dimension = dimension
        self.rgbaFloat32 = rgbaFloat32
    }

    /// Makes a table from numbers.
    ///
    /// Nothing is corrected here: a value outside 0…1 is refused, while a
    /// `.cube` file's is clamped.
    ///
    /// - Parameters:
    ///   - dimension: grid points on each axis, 2 to 128. Core Image renders a
    ///     table of a single point as transparent black, so that one is refused
    ///     here, although a `.cube` file may declare it.
    ///   - rgbaFloat32: `dimension³` entries laid out as ``rgbaFloat32``
    ///     describes: 16 bytes each, red varying fastest. Every component must
    ///     be finite and within 0…1, and alpha exactly 1.
    /// - Throws: ``LUTError/unsupportedDimension(_:)``,
    ///   ``LUTError/byteCountMismatch(expected:actual:)``,
    ///   ``LUTError/invalidComponent(index:)`` or
    ///   ``LUTError/invalidAlpha(entry:)``.
    public init(dimension: Int, rgbaFloat32: Data) throws {
        // First, so that the product below cannot overflow.
        guard Self.gridDimensions.contains(dimension) else {
            throw LUTError.unsupportedDimension(dimension)
        }
        let components = dimension * dimension * dimension * 4
        let byteCount = components * MemoryLayout<Float>.size
        guard rgbaFloat32.count == byteCount else {
            throw LUTError.byteCountMismatch(expected: byteCount, actual: rgbaFloat32.count)
        }
        // A copy: a slice or a mapped file may be unaligned, and `blended` and
        // Core Image read floats.
        let table = rgbaFloat32.withUnsafeBytes { Data($0) }
        try table.withUnsafeBytes { bytes in
            let values = bytes.bindMemory(to: Float.self)
            for index in 0..<components {
                let value = values[index]
                if index % 4 == 3 {
                    guard value == 1 else { throw LUTError.invalidAlpha(entry: index / 4) }
                } else {
                    // False for NaN as well.
                    guard value >= 0, value <= 1 else { throw LUTError.invalidComponent(index: index) }
                }
            }
        }
        self.init(uncheckedDimension: dimension, rgbaFloat32: table)
    }

    /// The table at `intensity` strength: each entry moved from the identity
    /// table towards its own value.
    ///
    /// At 1 this is the table itself, at 0 the identity table. A value outside
    /// 0…1 is clamped, and one that is not finite counts as 1.
    ///
    /// Blending the table instead of the pictures keeps stills, previews and
    /// video on one grade, and costs nothing per frame. It blends *codes*, and
    /// intensity 0 is not a bypass: a picture graded with the identity table
    /// still goes through every colour conversion its ``LUTColorPlan`` asks
    /// for, tone mapping and the output's encoding included. To leave the
    /// colour alone, use ``LUTColorPlan/ungraded(source:)`` or no grade at all.
    public func blended(intensity: Double) -> LUT {
        let strength = Float(intensity.isFinite ? min(max(intensity, 0), 1) : 1)
        guard strength < 1 else { return self }
        let n = dimension
        let entries = n * n * n
        guard n > 1, rgbaFloat32.count == entries * 4 * MemoryLayout<Float>.size else { return self }
        let step = 1 / Float(n - 1)
        var values = rgbaFloat32.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        for index in 0..<entries {
            // `.cube` order, which `CIColorCube` shares: red varies fastest.
            let identity = (
                Float(index % n) * step,
                Float((index / n) % n) * step,
                Float(index / (n * n)) * step
            )
            let base = index * 4
            values[base] = identity.0 + (values[base] - identity.0) * strength
            values[base + 1] = identity.1 + (values[base + 1] - identity.1) * strength
            values[base + 2] = identity.2 + (values[base + 2] - identity.2) * strength
        }
        return LUT(
            uncheckedDimension: n,
            rgbaFloat32: values.withUnsafeBufferPointer { Data(buffer: $0) }
        )
    }
}
