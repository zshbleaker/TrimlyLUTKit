//
//  SystemFrameworksTests.swift
//  TrimlyLUTKitTests
//
//  The library stands on a few system frameworks and TrimlyMediaKit, and on no UI framework.
//  Read from its sources, as a module that is only there on the machine of
//  whoever added it would build.
//

#if os(macOS)
import Foundation
import Testing

@Suite("System frameworks")
struct SystemFrameworksTests {
    private static let known: Set<String> = [
        "AVFoundation", "CoreFoundation", "CoreGraphics", "CoreImage", "CoreMedia", "CoreVideo", "Foundation",
        "Synchronization", "os", "TrimlyMediaKit",
    ]

    @Test("every import of the library is one of these")
    func imports() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        #expect(files.count > 8)
        for file in files {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                let words = line.split(separator: " ")
                guard let at = words.firstIndex(of: "import"), at + 1 < words.count,
                      words[..<at].allSatisfy({ $0.hasPrefix("@") }) else { continue }
                #expect(Self.known.contains(String(words[at + 1])), "\(file.lastPathComponent): \(line)")
            }
        }
    }
}
#endif
