// swift-tools-version: 6.2
import PackageDescription

// What "Approachable Concurrency" turns on in an Xcode project, so that a project
// which compiles these sources itself gets the same semantics.
let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "TrimlyLUTKit",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .visionOS(.v26)],
    products: [
        // Dynamic: an app embeds one framework, which the app, its extensions
        // and its other frameworks share, so that every type exists once.
        .library(name: "TrimlyLUTKit", type: .dynamic, targets: ["TrimlyLUTKit"]),
    ],
    targets: [
        .target(name: "TrimlyLUTKit", swiftSettings: swiftSettings),
        .testTarget(name: "TrimlyLUTKitTests", dependencies: ["TrimlyLUTKit"], swiftSettings: swiftSettings),
        // What a caller outside of the package can do: plain `import` only.
        .testTarget(name: "PublicAPITests", dependencies: ["TrimlyLUTKit"], swiftSettings: swiftSettings),
    ],
    swiftLanguageModes: [.v6]
)
