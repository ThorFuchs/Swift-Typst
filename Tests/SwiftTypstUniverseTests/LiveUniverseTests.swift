import Foundation
import Testing
@testable import SwiftTypstUniverse

private let live = ProcessInfo.processInfo.environment["SWIFT_TYPST_LIVE_UNIVERSE"] == "1"

#if !os(WASI)
/// Talks to the real registry. Runs only with SWIFT_TYPST_LIVE_UNIVERSE=1
/// (weekly workflow `universe-live.yml`), so ordinary test runs need no network.
@Test(.enabled(if: live, "set SWIFT_TYPST_LIVE_UNIVERSE=1 to reach packages.typst.org"))
func liveUniverseResolvesRealPackages() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("swift-typst-live-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let universe = TypstUniverse(cache: TypstPackageCache(directory: root))
    let index = try await universe.index()
    #expect(index.count > 100, "the index lists the registry's packages")
    let cetz = try await universe.latestVersion(of: "cetz")
    let text = """
    #import "@preview/cetz:\(cetz)": canvas, draw
    #canvas({ draw.circle((0, 0)) })
    """
    let session = try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(text)]), options: .init(clock: .unavailable))
    let resolution = try await universe.resolve(session)
    #expect(resolution.isComplete, "\(resolution.unresolved)")
    #expect(try session.compile().pdf.starts(with: Data("%PDF".utf8)))
    let lock = await universe.lock
    #expect(lock.digests.keys.contains { $0.name == "cetz" })
}
#endif
