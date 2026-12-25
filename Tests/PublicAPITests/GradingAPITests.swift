//
//  GradingAPITests.swift
//  PublicAPITests
//
//  What a caller does around a grade: saying what went wrong, and rendering a
//  graph of their own.
//

import TrimlyMediaKit
import CoreImage
import Foundation
import Testing
import TrimlyLUTKit

/// Why a table could not be used, in words of the caller's own.
private func explanation(of error: LUTError) -> String {
    switch error {
    case .unreadableFile(let cause) where cause.code == .fileReadNoSuchFile:
        "The file is gone."
    case .oneDimensionalTable:
        "Only 3D tables are supported."
    default:
        "This is not a usable 3D LUT."
    }
}

@Suite("Around a grade")
struct GradingAPITests {
    @Test("errors are cases to switch over, with a description for logs")
    func errors() async {
        let missing = Samples.temporaryURL("cube")
        do {
            _ = try await LUT.loadCube(from: missing)
            Issue.record("a file that is not there was read")
        } catch let error as LUTError {
            #expect(explanation(of: error) == "The file is gone.")
            #expect(!error.description.contains(missing.lastPathComponent))
        } catch {
            Issue.record("\(error)")
        }
        #expect(throws: LUTError.oneDimensionalTable) { try LUT(cubeData: Data("LUT_1D_SIZE 2\n".utf8)) }
        #expect(explanation(of: .missingDimension) == "This is not a usable 3D LUT.")
    }

    @Test("a still through your own graph, around the grade")
    func ownStill() throws {
        let grade = try Samples.inverting().prepare(source: VideoColorInfo(colorSpace: Samples.rec709))
        let image = Samples.picture(in: Samples.rec709)
        let flipped = CIImage(cgImage: image).oriented(.upMirrored)
        let graded = try grade.apply(to: flipped, deliveredIn: image.colorSpace)
        let picture = try grade.plan.makeCGImage(from: graded)
        // The light half moved to the left, and was inverted.
        #expect(abs(Samples.leftCode(of: picture, in: Samples.rec709) - (1 - Float(Samples.light) / 255)) < 0.02)
    }
}
