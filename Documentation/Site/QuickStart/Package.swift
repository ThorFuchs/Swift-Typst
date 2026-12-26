// swift-tools-version: 6.0
import PackageDescription

// The program under "Get started". The site builds it against the documented
// checkout; a copy of it in your own project depends on the released package.
let source = Context.environment["SWIFT_TYPST_SOURCE"] ?? "../../.."

let package = Package(
    name: "QuickStart",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "Swift-Typst", path: source)],
    targets: [
        .executableTarget(name: "QuickStart", dependencies: [.product(name: "SwiftTypst", package: "Swift-Typst")]),
    ],
    swiftLanguageModes: [.v6]
)
