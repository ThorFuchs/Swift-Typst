// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Check",
  dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-Typst.git", exact: "1.1.0")],
  targets: [.executableTarget(name: "Check", dependencies: [.product(name: "SwiftTypst", package: "Swift-Typst")])])
