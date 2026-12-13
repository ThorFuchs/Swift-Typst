// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "Bench", platforms: [.macOS(.v14)],
  dependencies: [.package(name: "Swift-Typst", path: "/tmp/claude-0/s/930045544621/scratchpad/wt10")],
  targets: [.executableTarget(name: "Bench", dependencies: [.product(name: "SwiftTypst", package: "Swift-Typst")])])
