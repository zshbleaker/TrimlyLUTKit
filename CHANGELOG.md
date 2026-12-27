# Changelog

All notable changes to this package are described here. It follows
[Semantic Versioning](https://semver.org).

## [2.1.1] - 2026-12-27

Expose LUT.gridDimensions for checking parsed tables before rendering.
Text parsing and default colour handling are unchanged.

## [2.1.0] - 2026-12-27

- `LUT.readCubeWithHeader(from:)` returns the table and the complete comments
  and titles within the first 16 KiB before its first row, in file order.
- Existing loading APIs, validation errors, colour plans and rendering are unchanged.

## [2.0.1] - 2026-12-25

What the same file gives now:

- Colour plans, grades and rendered pictures: unchanged.
- `VideoColorInfo` and `MediaDynamicRange`, and their stored form: unchanged.

### Changed

- `TrimlyMediaKit` is now a package of its own,
  [zshbleaker/TrimlyMediaKit](https://github.com/zshbleaker/TrimlyMediaKit) 1.0.0,
  with the sources and the module name it had in Trimly360Kit 2.0.0. This package
  depends on it, and no longer on Trimly360Kit. Add the new package where you added
  `TrimlyMediaKit` from Trimly360Kit; the `import` lines do not change.

## [2.0.0] - 2026-12-25

### Breaking changes

- Add the TrimlyMediaKit product from Trimly360Kit 2.x for direct use of
  `VideoColorInfo` and `MediaDynamicRange`. Their stored representation is unchanged.
- Use `MediaRenderContext` for general Core Image work. The LUT-specific
  `context(for:memoryTarget:)` extension uses the same cache.
- The package depends only on the media product and system frameworks.

## [1.1.0] - 2026-12-25

### Added

- `LUTFrameFailure`: whether a frame the table cannot be applied to fails
  (`failFrame`) or is handed on without the grade (`passThrough`).
- `onFrameFailure:` on `LUT.videoComposition(for:…)`. It is `failFrame` unless
  you say otherwise, which is what 1.0 did. Calls compile as they did; a
  reference to the method by its full name, without calling it, now has to
  include the new label.
- `PreparedLUT.applyOrPassThrough(to:deliveredIn:)`: `apply`, returning the frame
  as it was given when the grade cannot be applied.

No source or file gives another picture than in 1.0.1.

## [1.0.1] - 2026-12-25

### Fixed

- A value that is not a number (`nan`) in a `.cube` file reads as 0. It used to
  reach the table as it was, although output values are clamped to 0…1. Only
  files that hold such a value give another picture than before; they load as
  they did, and infinite values are still clamped to 0 and 1.

## [1.0.0] - 2026-12-25

The first version.

### Tables

- `LUT`: a 3D lookup table, loaded from a `.cube` file or from `.cube` text, or
  made from a grid of RGBA `Float32` values.
- Tables with an input range of 0 to 1 and at most 128 points to a side, from
  files of up to 50 MiB. 1D tables and shapers are refused. A table made from
  numbers has at least 2 points to a side.
- `blended(intensity:)`: a table at part of its strength.
- `LUTError`: why a table could not be read or applied, described in English for
  logs.

### Colour

- `VideoColorInfo`: the colour of a video source, with its bit depth and log
  encoding.
- `MediaDynamicRange`: SDR, HLG or PQ.
- `LUTInput` and `LUTColorPlan`: what a table is given and what its values mean.
  HDR sources are tone-mapped before an SDR table, a table can write HDR, and the
  output is tagged accordingly.

### Rendering

- Still images: a `CGImage` graded and tagged with its colour space.
- Video: an `AVVideoComposition` for preview and export, tagged as its plan
  declares. The plan names the pixel format to give an encoder.
- `PreparedLUT`: a table and its plan, to apply to each `CIImage` of a pipeline of
  your own.
- A composition with your own step for each frame, a copy of a composition with
  another render size or other colour tags, and the shared Core Image contexts.

### Requirements

- iOS, macOS, tvOS or visionOS 26 or later, a Swift 6.2 toolchain or later. Tests
  run on macOS only.

[2.1.0]: https://github.com/zshbleaker/TrimlyLUTKit/releases/tag/2.1.0
[2.0.0]: https://github.com/zshbleaker/TrimlyLUTKit/releases/tag/2.0.0
[1.1.0]: https://github.com/zshbleaker/TrimlyLUTKit/releases/tag/1.1.0
[1.0.1]: https://github.com/zshbleaker/TrimlyLUTKit/releases/tag/1.0.1
[1.0.0]: https://github.com/zshbleaker/TrimlyLUTKit/releases/tag/1.0.0
