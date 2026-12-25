# Contributing

## Layout

```text
Package.swift
Sources/TrimlyLUTKit/     the library, one target and one dynamic product
  Core/                   the table, the .cube parser, errors
  Color/                  tone mapping and the colour plan of a render
  Rendering/              the lookup, tone mapping, still images, plan-specific context selection
  Video/                  an AVVideoComposition: making one, copying it with other tags or size
Tests/TrimlyLUTKitTests/  tests that may use @testable
Tests/PublicAPITests/     what a caller can do with a plain import
Examples/LUTViewer/       an app for macOS and iOS
Tools/                    test script
```

## Testing

```sh
Tools/test.sh               # all tests, on this Mac
Tools/test.sh --asan        # under AddressSanitizer
Tools/test.sh --tsan        # under ThreadSanitizer
Tools/test.sh --platforms   # compile for iOS, tvOS and visionOS devices
Tools/test.sh --example     # build the example app for macOS and iOS
```

A fix starts with a test that fails for the reason of the fault. Tests use Swift
Testing.

Test colour with a table that changes the picture, such as one that inverts it or
one with a single value everywhere. An identity table can undo on the way out an
encoding mistake it was given on the way in, and then the test passes.

Code in the README, and in the example's, has to stand, line for line, in a test
under `Tests/PublicAPITests`, and `DocumentationTests` compares them. Change the
test and the text together.

## Rules that must not be lost

**The table's layout is fixed.** RGBA, native `Float32`, interleaved, with red
varying fastest, then green, then blue. It is the order of a `.cube` file and of
`CIColorCube`.

**Input and output spaces are separate and explicit.** The space a table is looked
up in and the space its values are read in can differ, as in a table from a camera
log to HLG. Neither is guessed from the numbers in the table, and one is never
used for the other. That is why `CIColorCubeWithColorSpace`, with one space for
both directions, is not used.

**The order of a render.** The colour plan is first corrected to the frame as it
was delivered, because a decoder may already have tone-mapped it. Then:

1. tone-map, if the plan says so,
2. encode from the working space into the table's input space,
3. look up with `CIColorCube`,
4. decode from the table's output space back into the working space.

**One context per configuration.** A `CIContext` is expensive, so there is one for
each configuration in the process, shared by every render, and none is made per
frame or per picture. It works in extended linear sRGB at half float: an HDR
source needs the headroom, a wide gamut source must not be clipped, and scaling
and other geometry must resample light, not encoded values.

**Stored encodings stay.** Callers keep `VideoColorInfo` and `MediaDynamicRange`
in their own files. Keys and raw values do not change, and an older record keeps
decoding. `StoredEncodingTests` holds their written form.

**The composition copy is complete.** `AVVideoComposition` is immutable, so
another render size or other colour tags need a copy, which carries over each
property by name. Add a property that a new SDK brings. The per-frame filter
travels in the custom compositor, which the system does not promise: keep the test
that renders a frame through a copy.

**No resources.** The package has none and does not use `Bundle.module`, so an app
can embed the framework alone.

**No required-reason API.** The library has no privacy manifest and must not need
one. Among others, do not read file timestamps, disk space, the system's uptime or
`UserDefaults`.

## Test data

Tests generate their tables and pictures in code. Never commit a LUT file of a
camera maker or of anyone else who sells or distributes one, or anything computed
from such a file, and never footage from a real camera. Neither belongs in an
issue or a pull request. To report a table that is read wrongly, make a small one
with invented values that shows the same.

## Changes

- Behaviour that callers can see is a promise: formulas, filter order, what the
  parser accepts, limits, colour tags, pixel formats and fallbacks. Say in
  `CHANGELOG.md` when one changes, and which sources or files it affects.
- Make something `public` only when a caller outside of the package needs it,
  give it a documentation comment that says what the caller must know, and use it
  in a test in `PublicAPITests`.
- A value read from a file is checked before it is used in arithmetic, an index,
  a conversion or an allocation. A damaged file never traps.

## Style

- English. File headers say why the file exists. Comments are short and state what
  the code cannot show.
- Swift 6 language mode, no default actor isolation, only TrimlyMediaKit and system frameworks,
  and no SwiftUI, UIKit, AppKit or Photos.
- At most 10 Swift files in a directory, and under 1000 lines in a file.
- No `print`.
- Errors describe themselves in English for logs. They are no `LocalizedError`: the
  words an app shows are the app's.

## Releasing

1. In `CHANGELOG.md`, put the changes under the new version and its date, and add
   the link to the release at the bottom. Say which sources or files a change of
   behaviour affects.
2. Run `Tools/test.sh`, `Tools/test.sh --asan` and `Tools/test.sh --tsan`.
3. Run `Tools/test.sh --platforms` and `Tools/test.sh --example`.
4. Tag the commit with the bare version, such as `1.0.0`, and push the tag. A tag
   that has been pushed is never moved.
5. Make a GitHub release of the tag, with the changelog entries as its notes.

A new case of a public enum breaks the exhaustive switches of callers, so it waits
for a major version.
