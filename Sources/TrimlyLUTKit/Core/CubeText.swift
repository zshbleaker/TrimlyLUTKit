//
//  CubeText.swift
//  TrimlyLUTKit
//
//  Reads the text of a `.cube` file. What the renderer cannot apply faithfully
//  (another input range, a 1D table or shaper) is refused by name; what does
//  not matter to it (comments, unknown keywords) is skipped.
//

import Foundation

extension LUT {
    /// The largest `.cube` text that is read, in bytes. A table of the largest
    /// dimension fits with room to spare.
    static let maximumTextSize = 50 * 1024 * 1024

    /// Reads a `.cube` file, off the caller's executor: a large file takes
    /// noticeable time to parse, and the caller is often the main actor.
    ///
    /// See ``init(cubeData:)`` for what is accepted. The caller keeps `url`
    /// readable (a security-scoped URL, for example) until this returns.
    ///
    /// - Throws: ``LUTError``; ``LUTError/unreadableFile(_:)`` holds the
    ///   system's own error.
    @concurrent
    public static func loadCube(from url: URL) async throws -> LUT {
        try LUT(contentsOf: url)
    }

    /// Reads a `.cube` file on the calling thread, for a caller that is
    /// already in the background. Elsewhere use ``loadCube(from:)``.
    ///
    /// - Throws: ``LUTError``; ``LUTError/unreadableFile(_:)`` holds the
    ///   system's own error.
    public init(contentsOf url: URL) throws {
        try self.init(cubeData: Self.readCubeData(from: url))
    }

    /// Reads a table and its descriptive text together on the calling thread.
    /// The strings are nonempty comments and TITLE values, in file order,
    /// before the first numeric row. Only complete lines within the first
    /// 16 KiB are included. The table retains none of the header text.
    ///
    /// - Throws: The same errors as ``init(contentsOf:)``.
    public static func readCubeWithHeader(from url: URL) throws -> (cube: LUT, headerLines: [String]) {
        try parse(readCubeData(from: url), includeHeader: true)
    }

    private static func readCubeData(from url: URL) throws -> Data {
        var file = url
        // A URL remembers the values it was asked for before.
        file.removeAllCachedResourceValues()
        let fileSize = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard fileSize <= Self.maximumTextSize else {
            throw LUTError.tooLarge(byteCount: fileSize)
        }
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError {
            throw LUTError.unreadableFile(error)
        } catch {
            throw LUTError.unreadableFile(CocoaError(.fileReadUnknown, userInfo: [NSUnderlyingErrorKey: error]))
        }
    }

    /// Makes a table from the text of a `.cube` file.
    ///
    /// Accepted is UTF-8 text of at most 50 MiB with a `LUT_3D_SIZE` of 1 to
    /// 128 and exactly that many rows cubed, red varying fastest. (Core Image
    /// looks up tables from dimension 2; one of dimension 1 renders transparent
    /// black.)
    ///
    /// - Output values are clamped to 0…1, so a table that writes values above
    ///   white loses them. A value that is not a number (`nan`, as some tools
    ///   write where a logarithm was given a negative number) reads as 0.
    /// - The input range must be 0…1. `DOMAIN_MIN`, `DOMAIN_MAX` and
    ///   `LUT_3D_INPUT_RANGE` are accepted when they say just that.
    /// - A 1D table, or a 1D shaper ahead of a 3D table, is refused.
    /// - Titles, comments and lines that are neither a known keyword nor three
    ///   numbers are skipped.
    ///
    /// - Throws: ``LUTError``.
    public init(cubeData: Data) throws {
        self = try Self.parse(cubeData, includeHeader: false).cube
    }

    private static func parse(_ cubeData: Data, includeHeader: Bool) throws -> (cube: LUT, headerLines: [String]) {
        guard cubeData.count <= Self.maximumTextSize else {
            throw LUTError.tooLarge(byteCount: cubeData.count)
        }
        guard let text = String(data: cubeData, encoding: .utf8) else {
            throw LUTError.notUTF8Text
        }
        let headerEnd = text.utf8.index(text.startIndex, offsetBy: includeHeader ? min(16 * 1024, cubeData.count) : 0)
        var headerLines: [String] = []
        var dimension: Int?
        var rgbaValues: [Float] = []

        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("#") {
                if rgbaValues.isEmpty, rawLine.endIndex <= headerEnd {
                    let comment = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                    if !comment.isEmpty { headerLines.append(comment) }
                }
                continue
            }

            let parts = line.split { $0 == " " || $0 == "\t" }.map(String.init)
            guard let first = parts.first else { continue }

            switch first.uppercased() {
            case "TITLE":
                if rgbaValues.isEmpty, rawLine.endIndex <= headerEnd {
                    let title = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                    if !title.isEmpty { headerLines.append(title) }
                }
            case "DOMAIN_MIN", "DOMAIN_MAX", "LUT_3D_INPUT_RANGE":
                try Self.requireUnitDomain(parts, line: line)
            case "LUT_1D_SIZE", "LUT_1D_INPUT_RANGE":
                throw LUTError.oneDimensionalTable
            case "LUT_3D_SIZE":
                if parts.count > 1 {
                    dimension = Int(parts[1])
                }
            default:
                guard parts.count >= 3,
                      let red = Float(parts[0]),
                      let green = Float(parts[1]),
                      let blue = Float(parts[2]) else {
                    continue
                }
                rgbaValues.append(contentsOf: [Self.clamp(red), Self.clamp(green), Self.clamp(blue), 1])
            }
        }

        guard let dimension else {
            throw LUTError.missingDimension
        }
        guard Self.dimensions.contains(dimension) else {
            throw LUTError.unsupportedDimension(dimension)
        }

        let expectedFloatCount = dimension * dimension * dimension * 4
        guard rgbaValues.count == expectedFloatCount else {
            throw LUTError.entryCountMismatch(
                expected: expectedFloatCount / 4,
                actual: rgbaValues.count / 4
            )
        }

        // Unchecked: the text's own rules above decide what loads, not the
        // stricter ones for numbers.
        let cube = LUT(
            uncheckedDimension: dimension,
            rgbaFloat32: rgbaValues.withUnsafeBufferPointer { Data(buffer: $0) }
        )
        return (cube, headerLines)
    }

    /// The table's input domain must be the unit cube the renderer looks up in.
    ///
    /// `DOMAIN_MIN` / `DOMAIN_MAX` (Adobe) and `LUT_3D_INPUT_RANGE` (Resolve)
    /// only restate that when they say 0 and 1. Anything else (ACEScct's
    /// −0.3584…1.468, a Resolve extended-range grade) describes inputs the
    /// lookup would read at the wrong grid positions, so it is refused rather
    /// than guessed into a scale and bias. So is a 1D table (a Resolve shaper):
    /// its rows would be counted as 3D entries.
    private static func requireUnitDomain(_ parts: [String], line: String) throws {
        let expected: Float = parts[0].uppercased() == "DOMAIN_MIN" ? 0 : 1
        let values = parts.dropFirst().map(Float.init)
        let isUnit: Bool
        if parts[0].uppercased() == "LUT_3D_INPUT_RANGE" {
            isUnit = values.count == 2
                && abs((values[0] ?? .nan) - 0) < 1e-6
                && abs((values[1] ?? .nan) - 1) < 1e-6
        } else {
            isUnit = values.count == 3 && values.allSatisfy { abs(($0 ?? .nan) - expected) < 1e-6 }
        }
        guard isUnit else {
            throw LUTError.unsupportedInputDomain(line)
        }
    }

    private static func clamp(_ value: Float) -> Float {
        // `min` and `max` pass a NaN through.
        value.isNaN ? 0 : min(max(value, 0), 1)
    }
}
