# LUTViewer

A small SwiftUI app for macOS and iOS that uses TrimlyLUTKit and system
frameworks only. It starts with a picture and a table that it generates. Open a
picture or a video, open a `.cube` file, and choose what the table is fed, what
it writes and how strong it is. A video plays through the graded composition.

## Running it

Open `LUTViewer.xcodeproj` and run the scheme on a Mac. For an iPhone or iPad,
copy `Local.xcconfig.example` to `Local.xcconfig` first and fill in your Team ID.
The package is used from this checkout.

From a terminal, without signing:

```sh
xcodebuild build -project LUTViewer.xcodeproj -scheme LUTViewer \
    -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

## Where to look

| | |
|---|---|
| `App/Viewer.swift` | the calls into the library |
| `App/Generated.swift` | the generated picture and table |
| `App/PickedFile.swift` | security-scoped access |
| `App/PlayerSurface.swift` | the video view |
