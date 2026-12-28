// swift-tools-version: 6.4
import PackageDescription

// The prebuilt Rust bridge ships as two release assets. Manifests are
// evaluated on the host, so macOS hosts (Xcode, Xcode Cloud, SwiftPM on a Mac)
// resolve the Apple-only asset for macOS and iOS, and other hosts resolve the
// Linux and WASI asset. Cross-compiling from macOS to Linux or WASI therefore
// needs a locally built bridge (see Artifacts/README.md).
let appleBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.8.1/CTypstBridge-apple.zip", checksum: "762ac055684a751a7835d297588b33bf612b9e627cf221b7f10c80756c2bb840")
let portableBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.8.1/CTypstBridge-portable.zip", checksum: "45f45abe92285438d2d4319ec0f93181cc7269e2755782a33136df335dc0dc37")
#if os(macOS)
let bridge = appleBridge
#else
let bridge = portableBridge
#endif

let package = Package(
    name: "Swift-Typst",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "SwiftTypst", targets: ["SwiftTypst"]),
        // Experimental in 1.4.0: fetches Typst Universe packages. Kept apart
        // so the core library stays free of network access.
        .library(name: "SwiftTypstUniverse", targets: ["SwiftTypstUniverse"]),
    ],
    targets: [
        bridge,
        .target(name: "SwiftTypst", dependencies: ["CTypstBridge"]),
        .target(name: "SwiftTypstUniverse", dependencies: ["SwiftTypst"]),
        .testTarget(name: "SwiftTypstTests", dependencies: ["SwiftTypst"]),
        .testTarget(name: "SwiftTypstUniverseTests", dependencies: ["SwiftTypstUniverse"]),
    ],
    swiftLanguageModes: [.v6]
)
