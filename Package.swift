// swift-tools-version: 6.4
import PackageDescription

// The prebuilt Rust bridge ships as two release assets. Manifests are
// evaluated on the host, so macOS hosts (Xcode, Xcode Cloud, SwiftPM on a Mac)
// resolve the Apple-only asset for macOS and iOS, and other hosts resolve the
// Linux and WASI asset. Cross-compiling from macOS to Linux or WASI therefore
// needs a locally built bridge (see Artifacts/README.md).
let appleBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.1.0/CTypstBridge-apple.zip", checksum: "aeeb0f232f2b2d9e7ffe4fae03d394824e525b18b032934ed6630c1f209dddcb")
let portableBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.1.0/CTypstBridge-portable.zip", checksum: "0cb3bdb4104de0e6ea69eb0b32c003b585a22593e0437135ca8f4ed80cc3ccc1")
#if os(macOS)
let bridge = appleBridge
#else
let bridge = portableBridge
#endif

let package = Package(
    name: "Swift-Typst",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "SwiftTypst", targets: ["SwiftTypst"])],
    targets: [
        bridge,
        .target(name: "SwiftTypst", dependencies: ["CTypstBridge"]),
        .testTarget(name: "SwiftTypstTests", dependencies: ["SwiftTypst"]),
    ],
    swiftLanguageModes: [.v6]
)
