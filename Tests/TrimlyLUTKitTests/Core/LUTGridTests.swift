//
//  LUTGridTests.swift
//  TrimlyLUTKitTests
//
//  Tables made from numbers: what is refused, and what an intensity does.
//

import Foundation
import Testing
@testable import TrimlyLUTKit

@Suite("Tables from numbers")
struct LUTGridTests {
    /// The smallest table, 2³, gray with alpha 1 but for one of its floats.
    private func table(float index: Int? = nil, is value: Float = 0) -> Data {
        var values = [Float](repeating: 1, count: 32)
        for entry in 0..<8 { values.replaceSubrange(entry * 4..<entry * 4 + 3, with: [0, 0.5, 1]) }
        if let index { values[index] = value }
        return Tables.data(values)
    }

    @Test("a valid table keeps its bytes")
    func valid() throws {
        let data = table()
        let lut = try LUT(dimension: 2, rgbaFloat32: data)
        #expect(lut.dimension == 2)
        #expect(lut.rgbaFloat32 == data)
    }

    @Test("one point is no grid: Core Image would render it transparent black")
    func singlePoint() {
        #expect(throws: LUTError.unsupportedDimension(1)) {
            try LUT(dimension: 1, rgbaFloat32: Tables.data([0, 0.5, 1, 1]))
        }
    }

    @Test("a slice that starts at an odd offset is read as the same table")
    func unalignedSlice() throws {
        let table = try Tables.inverting()
        let slice = (Data([7]) + table.rgbaFloat32).dropFirst()
        let lut = try LUT(dimension: 2, rgbaFloat32: slice)
        #expect(lut.rgbaFloat32 == table.rgbaFloat32)
        #expect(Tables.floats(lut.blended(intensity: 0)) == Tables.floats(try Tables.identity()))
    }

    @Test("dimensions out of range, before their size is computed", arguments: [Int.min, -1, 0, 129, Int.max])
    func dimension(_ dimension: Int) {
        #expect(throws: LUTError.unsupportedDimension(dimension)) {
            try LUT(dimension: dimension, rgbaFloat32: Data())
        }
    }

    @Test("the largest dimension")
    func largest() throws {
        let entries = 128 * 128 * 128
        let data = Tables.data([Float](repeating: 1, count: entries * 4))
        #expect(try LUT(dimension: 128, rgbaFloat32: data).dimension == 128)
    }

    @Test("a byte count that does not fit the dimension", arguments: [0, 127, 129, 96])
    func byteCount(_ count: Int) {
        #expect(throws: LUTError.byteCountMismatch(expected: 128, actual: count)) {
            try LUT(dimension: 2, rgbaFloat32: Data(count: count))
        }
    }

    @Test("components that are not finite or not in 0…1", arguments: [
        Float.nan, .infinity, -.infinity, -0.001, 1.001,
    ])
    func component(_ value: Float) {
        #expect(throws: LUTError.invalidComponent(index: 6)) {
            try LUT(dimension: 2, rgbaFloat32: table(float: 6, is: value))
        }
    }

    @Test("an alpha other than 1", arguments: [Float(0), 0.5, 2, .nan])
    func alpha(_ value: Float) {
        #expect(throws: LUTError.invalidAlpha(entry: 1)) {
            try LUT(dimension: 2, rgbaFloat32: table(float: 7, is: value))
        }
    }
}

@Suite("Intensity")
struct LUTBlendTests {
    @Test("full strength is the table itself")
    func full() throws {
        let lut = try Tables.constant(0.25)
        #expect(Tables.floats(lut.blended(intensity: 1)) == Tables.floats(lut))
    }

    @Test("zero strength is the identity table, red varying fastest")
    func zero() throws {
        let values = Tables.floats(try Tables.constant(0.25).blended(intensity: 0))
        // Entry index = r + g·n + b·n², components RGBA.
        #expect(Array(values[0..<4]) == [0, 0, 0, 1])
        #expect(Array(values[4..<8]) == [1, 0, 0, 1])
        #expect(Array(values[8..<12]) == [0, 1, 0, 1])
        #expect(Array(values[16..<20]) == [0, 0, 1, 1])
        #expect(Array(values[28..<32]) == [1, 1, 1, 1])
    }

    @Test("half strength is halfway between identity and the table; alpha stays 1")
    func half() throws {
        let values = Tables.floats(try Tables.constant(0.25).blended(intensity: 0.5))
        #expect(Array(values[0..<4]) == [0.125, 0.125, 0.125, 1])
        #expect(Array(values[28..<32]) == [0.625, 0.625, 0.625, 1])
    }

    @Test("strengths out of range clamp, and one that is not finite is full")
    func clamps() throws {
        let lut = try Tables.constant(0.25)
        #expect(Tables.floats(lut.blended(intensity: 3)) == Tables.floats(lut))
        #expect(Tables.floats(lut.blended(intensity: -1)) == Tables.floats(lut.blended(intensity: 0)))
        #expect(Tables.floats(lut.blended(intensity: .nan)) == Tables.floats(lut))
        #expect(Tables.floats(lut.blended(intensity: -.infinity)) == Tables.floats(lut))
    }
}

@Suite("Errors")
struct LUTErrorTests {
    @Test("a log line says what was wrong, and nothing offers itself as text for people")
    func description() {
        let error = LUTError.entryCountMismatch(expected: 8, actual: 9)
        #expect("\(error)" == "9 entries, expected 8")
        #expect(!(error as any Error is any LocalizedError))
    }

    @Test("the description of an unreadable file does not name it")
    func privacy() {
        let error = LUTError.unreadableFile(CocoaError(.fileReadNoSuchFile, userInfo: [
            NSFilePathErrorKey: "/private/holiday.cube",
        ]))
        #expect(error.description == "the file cannot be read (Cocoa error 260)")
    }
}
