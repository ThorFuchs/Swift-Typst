// swift-tools-version: 6.4
import PackageDescription

// The prebuilt Rust bridge ships as two release assets. Manifests are
// evaluated on the host, so macOS hosts (Xcode, Xcode Cloud, SwiftPM on a Mac)
// resolve the Apple-only asset for macOS and iOS, and other hosts resolve the
// Linux and WASI asset. Cross-compiling from macOS to Linux or WASI therefore
// needs a locally built bridge (see Artifacts/README.md).
let appleBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.0.0/CTypstBridge.zip", checksum: "c27788475defb885943d978406ab787a87339314251b9a3305e5499207c1cf76")
let portableBridge: Target = .binaryTarget(name: "CTypstBridge", url: "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.0.0/CTypstBridge.zip", checksum: "c27788475defb885943d978406ab787a87339314251b9a3305e5499207c1cf76")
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
