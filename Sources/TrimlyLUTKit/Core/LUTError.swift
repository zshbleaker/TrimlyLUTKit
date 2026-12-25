//
//  LUTError.swift
//  TrimlyLUTKit
//
//  Everything that can go wrong, as facts. The words a person reads belong to
//  the app, which knows the file's name and the language, so this is not a
//  `LocalizedError`; `description` is for logs.
//

import Foundation

/// Why a table was refused or a picture could not be graded.
///
/// ``description`` is English, meant for logs, and names no file. Write what
/// people read from the case and its values.
public nonisolated enum LUTError: Error, Equatable, Sendable {
    /// The system could not read the file. Holds its error, whose `code` says
    /// whether the file is gone or access was denied.
    case unreadableFile(CocoaError)
    /// The text is larger than 50 MiB.
    case tooLarge(byteCount: Int)
    /// The data is not UTF-8 text.
    case notUTF8Text
    /// The text has no `LUT_3D_SIZE` with a number.
    case missingDimension
    /// The dimension is not one a table can have: 2…128 for a table made from
    /// numbers, 1…128 for the `LUT_3D_SIZE` of a `.cube` text.
    case unsupportedDimension(Int)
    /// The text's rows are not as many as its `LUT_3D_SIZE` asks for.
    case entryCountMismatch(expected: Int, actual: Int)
    /// The table's input range is not 0…1. Holds the line that says so.
    case unsupportedInputDomain(String)
    /// The text holds a 1D table or shaper.
    case oneDimensionalTable
    /// The data is not `dimension³` entries of 16 bytes.
    case byteCountMismatch(expected: Int, actual: Int)
    /// A colour component is not finite or not within 0…1. Holds its position
    /// among all the table's floats, alpha included.
    case invalidComponent(index: Int)
    /// An entry's alpha is not 1. Holds the entry's position in the table.
    case invalidAlpha(entry: Int)
    /// Core Image has no usable filter for a step of the grade.
    case filterUnavailable
    /// Core Image could not render the result.
    case renderFailed
}

extension LUTError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .unreadableFile(let error):
            "the file cannot be read (Cocoa error \(error.code.rawValue))"
        case .tooLarge(let byteCount):
            "\(byteCount) bytes of text, more than \(LUT.maximumTextSize)"
        case .notUTF8Text:
            "not UTF-8 text"
        case .missingDimension:
            "no LUT_3D_SIZE"
        case .unsupportedDimension(let dimension):
            "unsupported dimension \(dimension) (from numbers \(LUT.gridDimensions.lowerBound)…"
                + "\(LUT.gridDimensions.upperBound), in .cube text from \(LUT.dimensions.lowerBound))"
        case .entryCountMismatch(let expected, let actual):
            "\(actual) entries, expected \(expected)"
        case .unsupportedInputDomain(let line):
            "input range other than 0…1 (\(line))"
        case .oneDimensionalTable:
            "a 1D table or shaper; only 3D tables are supported"
        case .byteCountMismatch(let expected, let actual):
            "\(actual) bytes of table, expected \(expected)"
        case .invalidComponent(let index):
            "component \(index) is not a finite value in 0…1"
        case .invalidAlpha(let entry):
            "entry \(entry) has an alpha other than 1"
        case .filterUnavailable:
            "a Core Image filter the grade needs is unavailable"
        case .renderFailed:
            "Core Image could not render the picture"
        }
    }
}
