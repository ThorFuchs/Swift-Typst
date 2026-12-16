// swift-tools-version: 6.4
import PackageDescription

// The prebuilt Rust bridge ships as two release assets. Manifests are
// evaluated on the host, so macOS hosts (Xcode, Xcode Cloud, SwiftPM on a Mac)
// resolve the Apple-only asset for macOS and iOS, and other hosts resolve the
// Linux and WASI asset. Cross-compiling from macOS to Linux or WASI therefore
// needs a locally built bridge (see Artifacts/README.md).
let appleBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.5.0/CTypstBridge-apple.zip", checksum: "d14fe73a0447e78790ac88f30b427003a65004e4f026f8a8be6cd27451f78e1f")
let portableBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.5.0/CTypstBridge-portable.zip", checksum: "43cdf9fc175af49956e3e0fa9a2f849afaa0595d78ea73991aa0a9863d3e65fe")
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
