// swift-tools-version: 6.0
import PackageDescription

// Produces every result that the documentation site shows. Scripts/Docs/site.sh
// builds it against the documented checkout.
let source = Context.environment["SWIFT_TYPST_SOURCE"] ?? "../../.."

let package = Package(
    name: "Showcase",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "Swift-Typst", path: source)],
    targets: [
        .executableTarget(name: "Showcase", dependencies: [.product(name: "SwiftTypst", package: "Swift-Typst")]),
    ],
    swiftLanguageModes: [.v6]
)
