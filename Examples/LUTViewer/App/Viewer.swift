//
//  Viewer.swift
//  LUTViewer
//
//  What is open, how it is graded, and the calls into the library that grade it.
//

import TrimlyMediaKit
import AVFoundation
import ImageIO
import Observation
import TrimlyLUTKit
import UniformTypeIdentifiers

@Observable
final class Viewer {
    var input = LUTInput.automatic {
        didSet { render() }
    }
    var output = MediaDynamicRange.sdr {
        didSet { render() }
    }
    var intensity = 1.0 {
        didSet { render() }
    }

    /// The graded still, while no video is open.
    private(set) var picture: CGImage?
    /// Shows the video, when one is open.
    let player = AVPlayer()
    private(set) var isShowingVideo = false
    private(set) var tableName = Viewer.generatedName
    private(set) var plan: LUTColorPlan?
    private(set) var failure: String?

    private static let generatedName = "Generated: warm contrast"

    private var lut = Generated.table()
    private var original = Generated.picture()
    /// The access to the file lasts as long as the player reads it.
    private var video: (file: PickedFile, asset: AVURLAsset)?
    private var opening: Task<Void, Never>?
    private var rendering: Task<Void, Never>?

    init() {
        render()
    }

    func openSource(_ url: URL) {
        opening?.cancel()
        rendering?.cancel()
        let file = PickedFile(url: url)
        opening = Task {
            do {
                if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
                    let image = try await Self.decode(file.url)
                    try Task.checkCancellation()
                    close()
                    original = image
                } else {
                    close()
                    video = (file, AVURLAsset(url: url))
                    isShowingVideo = true
                }
                render()
            } catch {
                if !Task.isCancelled { failure = "\(error)" }
            }
        }
    }

    func openTable(_ url: URL) {
        let file = PickedFile(url: url)
        Task {
            // Held until the file is read.
            defer { withExtendedLifetime(file) {} }
            do {
                lut = try await LUT.loadCube(from: file.url)
                tableName = url.lastPathComponent
                render()
            } catch {
                failure = "\(error)"
            }
        }
    }

    func useGeneratedTable() {
        lut = Generated.table()
        tableName = Self.generatedName
        render()
    }

    private func close() {
        player.replaceCurrentItem(with: nil)
        isShowingVideo = false
        video = nil
        picture = nil
    }

    /// Grades what is open with the settings as they are now.
    private func render() {
        rendering?.cancel()
        rendering = Task {
            do {
                if let video {
                    try await grade(video.asset)
                } else {
                    let graded = try await Self.grade(
                        original, with: lut, input: input, output: output, intensity: intensity
                    )
                    try Task.checkCancellation()
                    (picture, plan) = (graded.picture, graded.plan)
                }
                failure = nil
            } catch {
                if !Task.isCancelled { failure = "\(error)" }
            }
        }
    }

    /// A new composition on the same item keeps the position of the playback.
    private func grade(_ asset: AVURLAsset) async throws {
        let graded = try await lut.videoComposition(
            for: asset, input: input, output: output, intensity: intensity
        )
        try Task.checkCancellation()
        plan = graded.plan
        if let item = player.currentItem {
            item.videoComposition = graded.composition
        } else {
            let item = AVPlayerItem(asset: asset)
            item.videoComposition = graded.composition
            player.replaceCurrentItem(with: item)
            player.play()
        }
    }

    /// Off the main actor: a large picture takes a while.
    @concurrent
    private nonisolated static func grade(
        _ image: CGImage, with lut: LUT, input: LUTInput, output: MediaDynamicRange, intensity: Double
    ) async throws -> (picture: CGImage, plan: LUTColorPlan) {
        let prepared = lut.prepare(
            source: VideoColorInfo(colorSpace: image.colorSpace),
            input: input,
            output: output,
            intensity: intensity
        )
        return (try prepared.render(image), prepared.plan)
    }

    /// The picture upright, at no more than 2048 points to a side.
    @concurrent
    private nonisolated static func decode(_ url: URL) async throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }
}
