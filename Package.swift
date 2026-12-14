// swift-tools-version: 6.4
import PackageDescription

// The prebuilt Rust bridge ships as two release assets. Manifests are
// evaluated on the host, so macOS hosts (Xcode, Xcode Cloud, SwiftPM on a Mac)
// resolve the Apple-only asset for macOS and iOS, and other hosts resolve the
// Linux and WASI asset. Cross-compiling from macOS to Linux or WASI therefore
// needs a locally built bridge (see Artifacts/README.md).
let appleBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.4.0/CTypstBridge-apple.zip", checksum: "4acddab024d0a2f7f69dd238cef1648ce181aac3d6e196d108ebb416f672b576")
let portableBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.4.0/CTypstBridge-portable.zip", checksum: "5f6bd7c53e0132b08dd9aeebda79ee1df7f4fdfc04cd09af98fe0bf62fb20918")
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
