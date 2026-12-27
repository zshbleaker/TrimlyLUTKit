//
//  CubeTextTests.swift
//  TrimlyLUTKitTests
//
//  What a `.cube` file may say. A file the renderer cannot interpret faithfully
//  is refused by name: a table with ACEScct's input range, looked up as if that
//  range were 0…1, gives a plausible and wrong picture.
//

import Foundation
import Testing
@testable import TrimlyLUTKit

@Suite("Cube text")
struct CubeTextTests {
    private func parse(_ text: String) throws -> LUT {
        try LUT(cubeData: Data(text.utf8))
    }

    // MARK: - Accepted

    @Test("rows become RGBA entries in the file's order")
    func entries() throws {
        let lut = try parse(Tables.cubeText())
        #expect(lut.dimension == 2)
        #expect(Tables.floats(lut) == [
            0, 0, 0, 1,
            1, 0, 0, 1,
            0, 1, 0, 1,
            1, 1, 0, 1,
            0, 0, 1, 1,
            1, 0, 1, 1,
            0, 1, 1, 1,
            1, 1, 1, 1,
        ])
    }

    @Test("a stated input range of 0…1 is accepted")
    func defaultDomain() throws {
        let lut = try parse(Tables.cubeText(
            header: "TITLE \"ok\"\nDOMAIN_MIN 0 0 0\nDOMAIN_MAX 1.0 1.0 1.0\nLUT_3D_INPUT_RANGE 0 1\n"
        ))
        #expect(lut.dimension == 2)
    }

    @Test("comments, unknown keywords, tabs, CRLF, a byte order mark and lower case do not matter")
    func tolerance() throws {
        let text = "\u{FEFF}# made by hand\r\nLUT_IN_VIDEO_RANGE\r\nlut_3d_size\t1\r\n\r\n  0.25\t0.5 0.75 9\r\n"
        let lut = try parse(text)
        #expect(lut.dimension == 1)
        #expect(Tables.floats(lut) == [0.25, 0.5, 0.75, 1])
    }

    @Test("output values are clamped to 0…1")
    func clamping() throws {
        #expect(Tables.floats(try parse("LUT_3D_SIZE 1\n-0.5 0.5 1.5\n")) == [0, 0.5, 1, 1])
    }

    @Test("infinite values are clamped like any other")
    func infinity() throws {
        #expect(Tables.floats(try parse("LUT_3D_SIZE 1\n-inf 0.5 inf\n")) == [0, 0.5, 1, 1])
    }

    @Test("a value that is not a number reads as 0", arguments: ["nan", "NaN", "-nan"])
    func notANumber(value: String) throws {
        let lut = try parse("LUT_3D_SIZE 1\n\(value) 0.5 \(value)\n")
        #expect(Tables.floats(lut) == [0, 0.5, 0, 1])
    }

    // MARK: - Refused

    @Test("another input range is refused with its line", arguments: [
        "DOMAIN_MIN -0.3584 -0.3584 -0.3584",
        "DOMAIN_MAX 1.468 1.468 1.468",
        "LUT_3D_INPUT_RANGE -0.07 1.09",
        "DOMAIN_MIN 0 0",
    ])
    func nonUnitDomain(line: String) {
        #expect(throws: LUTError.unsupportedInputDomain(line)) {
            try parse(Tables.cubeText(header: line + "\n"))
        }
    }

    /// A Resolve-style file: a 1D shaper ahead of the 3D table. Its rows would
    /// otherwise be counted as 3D entries.
    @Test("a 1D shaper is refused by name")
    func shaper() {
        var shaper = "LUT_1D_SIZE 4\nLUT_1D_INPUT_RANGE 0 1\n"
        for step in 0..<4 { shaper += "\(Float(step) / 3) \(Float(step) / 3) \(Float(step) / 3)\n" }
        #expect(throws: LUTError.oneDimensionalTable) {
            try parse(Tables.cubeText(header: shaper))
        }
    }

    @Test("too many and too few entries are counted")
    func entryCount() {
        #expect(throws: LUTError.entryCountMismatch(expected: 8, actual: 9)) {
            try parse(Tables.cubeText(extraEntries: 1))
        }
        #expect(throws: LUTError.entryCountMismatch(expected: 8, actual: 1)) {
            try parse("LUT_3D_SIZE 2\n0 0 0\n")
        }
    }

    @Test("a size that is missing or not a number", arguments: ["", "0 0 0\n", "LUT_3D_SIZE\n", "LUT_3D_SIZE two\n"])
    func missingDimension(text: String) {
        #expect(throws: LUTError.missingDimension) { try parse(text) }
    }

    @Test("a size out of range", arguments: [-1, 0, 129])
    func dimension(size: Int) {
        #expect(throws: LUTError.unsupportedDimension(size)) { try parse("LUT_3D_SIZE \(size)\n") }
    }

    @Test("data that is not UTF-8")
    func encoding() {
        #expect(throws: LUTError.notUTF8Text) { try LUT(cubeData: Data([0xFF, 0xFE, 0x4C, 0x00])) }
    }

    @Test("text above the size limit is not parsed")
    func textLimit() {
        let count = LUT.maximumTextSize + 1
        #expect(throws: LUTError.tooLarge(byteCount: count)) { try LUT(cubeData: Data(count: count)) }
    }
}

@Suite("Cube files")
struct CubeFileTests {
    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("lut-\(UUID().uuidString).cube")
    }

    @Test(arguments: ["+0.5 0 0", "-0.5 0 0", ".1 0 0", "NaN 0 0"])
    func headerStopsAtFirstRow(row: String) throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let text = """
        ## First
        TITLE ""
        title "夜景"
        TITLE
        LUT_3D_SIZE 1
        # Last
        \(row)
        # Ignored
        TITLE "Ignored"
        """
        try text.write(to: url, atomically: true, encoding: .utf8)
        let result = try LUT.readCubeWithHeader(from: url)
        #expect(result.headerLines == ["First", "夜景", "Last"])
        #expect(result.cube.rgbaFloat32 == (try LUT(contentsOf: url)).rgbaFloat32)
    }

    @Test func headerLimitCountsBytes() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let prefix = "# Keep\r\n# "
        let padding = String(repeating: "a", count: 16 * 1024 - prefix.utf8.count - 1)
        let text = prefix + padding + "夜\n# Too late\nLUT_3D_SIZE 1\n1 0 0"
        try text.write(to: url, atomically: true, encoding: .utf8)
        let result = try LUT.readCubeWithHeader(from: url)
        #expect(result.headerLines == ["Keep"])
        #expect(result.cube.dimension == 1)
        try Data([0xff]).write(to: url)
        #expect(throws: LUTError.notUTF8Text) { try LUT.readCubeWithHeader(from: url) }
    }

    @Test("a file reads the same on both paths")
    func load() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        try Tables.cubeText(dimension: 3).write(to: url, atomically: true, encoding: .utf8)

        let lut = try await LUT.loadCube(from: url)
        #expect(lut.dimension == 3)
        #expect(try LUT(contentsOf: url).rgbaFloat32 == lut.rgbaFloat32)
    }

    @Test("a missing file reports the system's error")
    func missing() async {
        let error = await #expect(throws: LUTError.self) { try await LUT.loadCube(from: temporaryURL()) }
        guard case .unreadableFile(let cocoa) = error else {
            Issue.record("\(String(describing: error))")
            return
        }
        #expect(cocoa.code == .fileReadNoSuchFile)
    }

    @Test("a file above the size limit is refused by its size, without being read")
    func fileLimit() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(FileManager.default.createFile(atPath: url.path, contents: nil))
        let handle = try FileHandle(forWritingTo: url)
        let count = LUT.maximumTextSize + 1
        try handle.truncate(atOffset: UInt64(count))
        try handle.close()
        #expect(throws: LUTError.tooLarge(byteCount: count)) { try LUT(contentsOf: url) }
    }
}
