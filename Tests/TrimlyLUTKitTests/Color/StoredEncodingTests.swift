//
//  StoredEncodingTests.swift
//  TrimlyLUTKitTests
//
//  Apps store these two types. Keys, values and what is left out are fixed; a
//  change here loses other people's data.
//

import TrimlyMediaKit
import Foundation
import Testing
@testable import TrimlyLUTKit

@Suite("Stored encoding")
struct StoredEncodingTests {
    private func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    @Test("dynamic ranges are their names")
    func ranges() throws {
        #expect(try json(MediaDynamicRange.allCases) == #"["sdr","hlg","pq"]"#)
        #expect(try JSONDecoder().decode([MediaDynamicRange].self, from: Data(#"["pq","hlg","sdr"]"#.utf8)) == [.pq, .hlg, .sdr])
    }

    private static let full = VideoColorInfo(
        range: .hlg, primaries: "ITU_R_2020", transferFunction: "ITU_R_2100_HLG", yCbCrMatrix: "ITU_R_2020",
        bitsPerComponent: 10, logTransferFunction: "log", dolbyVisionProfile: 8
    )
    private static let fullJSON = #"{"bitsPerComponent":10,"dolbyVisionProfile":8,"logTransferFunction":"log","#
        + #""primaries":"ITU_R_2020","range":"hlg","transferFunction":"ITU_R_2100_HLG","yCbCrMatrix":"ITU_R_2020"}"#

    @Test("a source with every value")
    func fullInfo() throws {
        #expect(try json(Self.full) == Self.fullJSON)
        #expect(try JSONDecoder().decode(VideoColorInfo.self, from: Data(Self.fullJSON.utf8)) == Self.full)
    }

    @Test("a source without tags leaves their keys out")
    func bareInfo() throws {
        #expect(try json(VideoColorInfo.unknownSDR) == #"{"range":"sdr"}"#)
        #expect(try JSONDecoder().decode(VideoColorInfo.self, from: Data(#"{"range":"sdr"}"#.utf8)) == .unknownSDR)
    }
}
