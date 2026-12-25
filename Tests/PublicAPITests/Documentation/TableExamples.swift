//
//  TableExamples.swift
//  PublicAPITests
//
//  The code of the README about tables and stills, word for word
//  (`DocumentationTests` compares them), and what it gives.
//

import CoreGraphics
import Foundation
import Testing
import TrimlyLUTKit

/// Grades a photo with a table from a file.
func grade(_ image: CGImage, withCubeAt url: URL) async throws -> CGImage {
    let lut = try await LUT.loadCube(from: url)
    return try lut.render(image, intensity: 0.8)
}

/// The same kind of table, from the text of a file or from numbers of your own.
func tables(text: Data, dimension: Int, values: Data) throws -> [LUT] {
    [
        try LUT(cubeData: text),
        try LUT(dimension: dimension, rgbaFloat32: values),
    ]
}

@Suite("Tables and stills")
struct TableExampleTests {
    @Test("a still graded with a table from a file")
    func still() async throws {
        let url = Samples.temporaryURL("cube")
        try Samples.invertingText.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let picture = Samples.picture(in: Samples.rec709)

        let graded = try await grade(picture, withCubeAt: url)
        // 80 % of the way from the dark code to its inverse.
        #expect(Samples.leftCode(of: graded, in: Samples.rec709) > 0.6)
        #expect(try LUT(contentsOf: url).dimension == 2)
    }

    @Test("the text and the numbers make the same table")
    func makingTables() throws {
        let made = try tables(text: Samples.invertingText, dimension: 2, values: Samples.invertingValues)
        #expect(made.map(\.rgbaFloat32) == [Samples.invertingValues, Samples.invertingValues])
    }
}
