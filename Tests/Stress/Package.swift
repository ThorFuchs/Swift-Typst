// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Stress",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(name: "Swift-Typst", path: "../..")],
    targets: [.executableTarget(name: "Stress", dependencies: [
        .product(name: "SwiftTypst", package: "Swift-Typst")
    ])],
    swiftLanguageModes: [.v6]
)
