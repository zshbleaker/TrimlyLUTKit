# TrimlyLUTKit

A Swift library that applies a 3D lookup table, from a `.cube` file or from
numbers, to pictures and video on Apple platforms. It handles the colour around
the lookup: what the table is fed, what its output means, SDR, HLG and PQ. A
still, a preview and an export follow the same rules. It is built on Core Image
and AVFoundation. It shares video colour and render contexts with
[TrimlyMediaKit](https://github.com/zshbleaker/TrimlyMediaKit), the same package
that [Trimly360Kit](https://github.com/zshbleaker/Trimly360Kit) is built on.

[`Examples/LUTViewer`](Examples/LUTViewer/README.md) is a small app for macOS
and iOS that shows it.

## Requirements

iOS, macOS, tvOS or visionOS 26 or later, with a Swift 6.2 toolchain or later
(tested with Xcode 27.3). Tests run on macOS; the other platforms are only
compiled.

## Installation

With SwiftPM, in `Package.swift`:

```swift
platforms: [.macOS(.v26), .iOS(.v26)],  // and .tvOS(.v26), .visionOS(.v26)
dependencies: [
    .package(url: "https://github.com/zshbleaker/TrimlyMediaKit", from: "1.0.0"),
    .package(url: "https://github.com/zshbleaker/TrimlyLUTKit", from: "2.0.1"),
],
targets: [
    .target(name: "MyTarget", dependencies: [
        .product(name: "TrimlyLUTKit", package: "TrimlyLUTKit"),
        .product(name: "TrimlyMediaKit", package: "TrimlyMediaKit"),
    ]),
]
```

In Xcode: File > Add Package Dependencies, with both URLs above. Add
`TrimlyMediaKit` to targets that use `VideoColorInfo` or `MediaDynamicRange`.
Use `import TrimlyMediaKit` in those files, including when naming a case such as `.hlg`.

The product is a dynamic library. In an app with extensions, **link it
everywhere and embed it once**: add the product to every target that imports it,
and let only the app embed `TrimlyLUTKit.framework`. Extensions find the app's
copy through their runpath: `@executable_path/../../Frameworks` on iOS,
`@executable_path/../../../../Frameworks` on macOS.

The examples here need `import AVFoundation`, `import CoreImage`, `import TrimlyMediaKit` and
`import TrimlyLUTKit`.

## A still

```swift
/// Grades a photo with a table from a file.
func grade(_ image: CGImage, withCubeAt url: URL) async throws -> CGImage {
    let lut = try await LUT.loadCube(from: url)
    return try lut.render(image, intensity: 0.8)
}
```

A table can also come from the text of a file or from numbers: `dimension³`
entries of RGBA `Float32`, red varying fastest.

```swift
/// The same kind of table, from the text of a file or from numbers of your own.
func tables(text: Data, dimension: Int, values: Data) throws -> [LUT] {
    [
        try LUT(cubeData: text),
        try LUT(dimension: dimension, rgbaFloat32: values),
    ]
}
```

Reading a large file takes noticeable time, so keep the `LUT`.

## Playback and export

An `AVVideoComposition` grades every frame, for a player item, an image
generator, an asset reader or an export session. These say that the table
expects camera log and writes SDR:

```swift
/// A player item that shows the graded video.
@MainActor
func playerItem(for asset: AVURLAsset, lut: LUT) async throws -> AVPlayerItem {
    let (composition, _) = try await lut.videoComposition(for: asset, input: .cameraLog, output: .sdr)
    let item = AVPlayerItem(asset: asset)
    item.videoComposition = composition
    return item
}
```

```swift
/// Writes the graded video to a new file.
func export(_ asset: AVURLAsset, lut: LUT, preset: String, to url: URL) async throws {
    let (composition, _) = try await lut.videoComposition(for: asset, input: .cameraLog, output: .sdr)
    guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
        throw CocoaError(.featureUnsupported)
    }
    session.videoComposition = composition
    try await session.export(to: url, as: .mov)
}
```

The second value returned with the composition is its `LUTColorPlan`. An encoder
of your own reads `colorProperties`, `pixelFormat` and `isHighBitDepthOutput`
from it.

A frame the table cannot be applied to fails, and you get the error from the
player item, the reader or the export session. Where an ungraded frame is better
than an error, ask for it:

```swift
/// A player item that shows a frame it cannot grade as it was, instead of failing.
@MainActor
func forgivingPlayerItem(for asset: AVURLAsset, lut: LUT) async throws -> AVPlayerItem {
    let (composition, _) = try await lut.videoComposition(for: asset, onFrameFailure: .passThrough)
    let item = AVPlayerItem(asset: asset)
    item.videoComposition = composition
    return item
}
```

Nothing reports such a frame, so an export made this way can hold ungraded
frames.

## A pipeline of your own

`prepare` applies the intensity and decides the colour once. `PreparedLUT.apply`
then grades one `CIImage`, before or after your own filters.

```swift
/// Mirrors the picture and grades it.
func mirroredComposition(of asset: AVURLAsset, lut: LUT) async throws -> AVVideoComposition {
    let source = await VideoColorInfo.load(from: asset)
    // Do this once, not in the frame handler.
    let grade = lut.prepare(source: source, input: .cameraLog, output: .sdr, intensity: 0.8)
    return try await grade.plan.videoComposition(for: asset) { frame in
        // Geometry filters drop the frame's colour space, so read it first.
        let delivered = frame.colorSpace
        let mirrored = frame.oriented(.upMirrored)
        return try grade.apply(to: mirrored, deliveredIn: delivered)
    }
}
```

`applyOrPassThrough` is the same choice for a handler of your own. It hands back
the frame you gave it when the grade cannot be applied:

```swift
/// Mirrors the picture and grades it; a frame it cannot grade is only mirrored.
func forgivingMirroredComposition(of asset: AVURLAsset, lut: LUT) async throws -> AVVideoComposition {
    let grade = lut.prepare(source: await VideoColorInfo.load(from: asset))
    return try await grade.plan.videoComposition(for: asset) { frame in
        grade.applyOrPassThrough(to: frame.oriented(.upMirrored), deliveredIn: frame.colorSpace)
    }
}
```

`replacing` copies a composition with another render size or other colour tags.
`LUTColorPlan.ungraded(source:)` is the plan of a render without a table, which
keeps the source's colour:

```swift
/// The middle square of a video in its own colour, without a table.
func squareComposition(of asset: AVURLAsset, side: CGFloat) async throws -> AVVideoComposition {
    let plan = LUTColorPlan.ungraded(source: await VideoColorInfo.load(from: asset))
    let composition = try await plan.videoComposition(for: asset) { frame in
        let x = (frame.extent.width - side) / 2
        let y = (frame.extent.height - side) / 2
        return frame
            .cropped(to: CGRect(x: x, y: y, width: side, height: side))
            .transformed(by: CGAffineTransform(translationX: -x, y: -y))
    }
    return composition.replacing(renderSize: CGSize(width: side, height: side))
}
```

For a still of your own graph, `plan.makeCGImage(from:)` renders and tags what
`apply` returns. To render elsewhere, such as into a Metal texture, use the
shared context of `LUTRenderContext`, or one of your own that works in extended
linear sRGB at half float. In a smaller or gamma-encoded working space HDR clips.

## Errors

What the library itself refuses or cannot render is a `LUTError`, with a case
for each reason and, for a file, the system's own error. Its `description` is
English for logs and names no file; write what people read from the case.

## Things that are easy to get wrong

- **`.cameraLog` describes the table.** It does not encode a picture into log.
  It matters for footage with BT.2020 primaries and no transfer function, which
  is otherwise taken for HLG; a source tagged HLG or PQ is HDR either way.
- **HLG and PQ output has to be declared.** A `.cube` file does not say what it
  writes, and `output` is `.sdr` unless you say otherwise.
- **SDR video is tagged Rec. 709, SDR stills sRGB.**
- **An sRGB still shifts in the mid-tones**, even with an identity table,
  because an SDR table's output is read as Rec. 709 video codes.
- **Intensity 0 is no bypass.** The picture still goes through every colour
  conversion, tone mapping included. To leave the colour alone, use no table.
- **A composition that was made can still fail.** A frame's error reaches you
  from the player item, the reader or the export session. With `.passThrough` a
  frame that cannot be graded is no error, and nothing tells you of it.
- **Whether HDR survives an export is the encoder's matter**: the preset, codec
  and container you choose.
- **PQ highlights above about 1600 nits roll off** when mapped to SDR.

Omitting `source` in `render` uses `VideoColorInfo(colorSpace: image.colorSpace)`.
For a standalone HDR photo with MediaKit 1.3 or later, pass
`VideoColorInfo(stillColorSpace: image.colorSpace)` to retain the HDR transfer
for tone mapping even with camera Log input. For a decoded video frame pass
`trackColor.asDecoded(in: image)` to retain the track evidence.

## What is accepted

- `.cube` text: UTF-8, at most 50 MiB, a `LUT_3D_SIZE` of 1 to 128 and exactly
  that many rows cubed. Output values are clamped to 0…1, and one that is not a
  number (`nan`) reads as 0. A single point cannot be rendered reliably.
  Check `LUT.gridDimensions.contains(table.dimension)` before rendering.
- Numbers: a dimension of 2 to 128, finite values in 0…1, alpha 1.
- The input range must be 0…1. `DOMAIN_MIN`, `DOMAIN_MAX` and
  `LUT_3D_INPUT_RANGE` may only say that.

## What it does not do

No 1D tables or shapers, no other input ranges, no conversion between camera log
curves, no platforms but Apple's. No user interface, and it does not manage
exports: sessions, files, progress and the Photos library are yours.

## Where tables come from

The library includes none. Camera makers publish their log-to-display tables as
`.cube` files under their own terms, and colour grading applications export
them. Check those terms before you ship a table inside an app.

Also [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md) and
[CHANGELOG.md](CHANGELOG.md).

## Used in Trimly

[Trimly](https://apps.apple.com/app/id6773276396) uses this library throughout,
and the library continues to change with that app.

## License

MIT, see [`LICENSE`](LICENSE).
