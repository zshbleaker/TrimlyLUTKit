// swift-tools-version: 6.2
import PackageDescription

// What "Approachable Concurrency" turns on in an Xcode project, so that a project
// which compiles these sources itself gets the same semantics.
let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

// Only the media package is needed, for the colour of a video and the shared context.
let media = Target.Dependency.product(name: "TrimlyMediaKit", package: "TrimlyMediaKit")

let package = Package(
    name: "TrimlyLUTKit",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .visionOS(.v26)],
    products: [
        // Dynamic: an app embeds one framework, which the app, its extensions
        // and its other frameworks share, so that every type exists once.
        .library(name: "TrimlyLUTKit", type: .dynamic, targets: ["TrimlyLUTKit"]),
    ],
    dependencies: [.package(url: "https://github.com/zshbleaker/TrimlyMediaKit", from: "1.0.0")],
    targets: [
        .target(name: "TrimlyLUTKit", dependencies: [media], swiftSettings: swiftSettings),
        .testTarget(name: "TrimlyLUTKitTests", dependencies: ["TrimlyLUTKit", media], swiftSettings: swiftSettings),
        // What a caller outside of the package can do: plain `import` only.
        .testTarget(
            name: "LUTPublicAPITests",
            dependencies: ["TrimlyLUTKit", media],
            path: "Tests/PublicAPITests",
            swiftSettings: swiftSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
