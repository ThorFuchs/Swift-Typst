import Foundation
import Testing
@testable import SwiftTypstUniverse

private let outer = try! TypstPackageSpec("@preview/outer:1.0.0")
private let inner = try! TypstPackageSpec("@preview/inner:0.2.0")
private let registry = URL(string: "https://registry.test")!

/// Serves canned responses and counts requests.
private final class MockTransport: TypstUniverseTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [String: TypstHTTPResponse]
    private var failures: [String: any Error] = [:]
    private(set) var requests: [String] = []
    private(set) var conditionalRequests: [String] = []
    var delay: Duration?

    init(_ responses: [String: TypstHTTPResponse] = [:]) { self.responses = responses }

    static func packages(_ archives: [TypstPackageSpec: Data] = [outer: PackageFixtures.outer, inner: PackageFixtures.inner]) -> MockTransport {
        var responses: [String: TypstHTTPResponse] = [:]
        for (spec, data) in archives { responses[path(spec)] = .init(status: 200, data: data) }
        return MockTransport(responses)
    }

    static func path(_ spec: TypstPackageSpec) -> String { "/preview/\(spec.name)-\(spec.version).tar.gz" }

    func set(_ path: String, _ response: TypstHTTPResponse) { lock.withLock { responses[path] = response } }
    func fail(_ path: String, _ error: any Error) { lock.withLock { failures[path] = error } }
    var count: Int { lock.withLock { requests.count } }

    func get(_ url: URL, ifNoneMatch: String?, maximumBytes: Int) async throws -> TypstHTTPResponse {
        let (response, failure): (TypstHTTPResponse?, (any Error)?) = lock.withLock {
            requests.append(url.path)
            if let ifNoneMatch { conditionalRequests.append(ifNoneMatch) }
            return (responses[url.path], failures[url.path])
        }
        if let delay { try await Task.sleep(for: delay) }
        if let failure { throw failure }
        guard let response else { return .init(status: 404, data: Data()) }
        if let ifNoneMatch, ifNoneMatch == response.etag { return .init(status: 304, data: Data(), etag: response.etag) }
        if response.data.count > maximumBytes { throw TypstUniverseError.tooLarge("too large") }
        return response
    }
}

private struct Offline: Error {}

/// A cache in a fresh temporary folder, deleted with the value.
private final class Scratch {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("swift-typst-universe-\(UUID().uuidString)", isDirectory: true)
    var cache: TypstPackageCache { TypstPackageCache(directory: root.appendingPathComponent("cache"), localDirectory: root.appendingPathComponent("local")) }
    deinit { try? FileManager.default.removeItem(at: root) }
}

private func makeSession(_ text: String = "#import \"@preview/outer:1.0.0\": greet\n#greet") throws -> TypstSession {
    try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(text)]), options: .init(clock: .unavailable))
}

private func index(_ entries: [(String, String)]) -> Data {
    let items = entries.map { #"{"name":"\#($0.0)","version":"\#($0.1)","description":"About \#($0.0)"}"# }
    return Data(("[" + (items + [#"{"name":"broken"}"#, #"{"name":"bad","version":"x"}"#]).joined(separator: ",") + "]").utf8)
}

@Test func resolvesNestedPackagesAndCachesThem() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let transport = MockTransport.packages()
    let universe = TypstUniverse(cache: cache, transport: transport, registry: registry)
    let events = EventLog()
    let session = try makeSession()
    let resolution = try await universe.resolve(session) { events.append($0) }
    #expect(resolution.downloaded == [outer, inner])
    #expect(resolution.unresolved.isEmpty && resolution.isComplete)
    #expect(resolution.rounds == 3)
    #expect(try session.compile().pdf.starts(with: Data("%PDF".utf8)))
    #expect(events.all.first == .missing([outer]))
    #expect(events.all.contains(.loaded(inner, fromCache: false)))
    let lock = await universe.lock
    #expect(Set(lock.digests.keys) == [outer, inner])

    // The Typst CLI layout, plus our record.
    let folder = cache.directory.appendingPathComponent("preview/outer/1.0.0")
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("typst.toml").path))
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("src/lib.typ").path))
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent(".swift-typst.json").path))

    // A second client with no network gets everything from the cache.
    let offline = MockTransport()
    let again = TypstUniverse(cache: cache, transport: offline, policy: .cacheOnly, lock: lock, registry: registry)
    let second = try await again.resolve(try makeSession())
    #expect(second.fromCache == [outer, inner] && second.downloaded.isEmpty && second.isComplete)
    #expect(offline.count == 0)
}

@Test func cacheOnlyAndNetworkFailuresLeavePackagesUnresolved() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let none = MockTransport()
    let universe = TypstUniverse(cache: cache, transport: none, policy: .cacheOnly, registry: registry)
    let resolution = try await universe.resolve(try makeSession())
    #expect(resolution.unresolved == [outer: .offline(outer)])
    #expect(resolution.rounds == 2 && !resolution.isComplete)
    #expect(none.count == 0)

    let failing = MockTransport()
    failing.fail(MockTransport.path(outer), Offline())
    let online = TypstUniverse(cache: cache, transport: failing, registry: registry)
    let failed = try await online.resolve(try makeSession())
    guard case .network = failed.unresolved[outer] else { Issue.record("\(failed)"); return }
}

@Test func reportsMissingVersionsWithTheNewestOne() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let transport = MockTransport([
        "/preview/index.json": .init(status: 200, data: index([("outer", "0.9.0"), ("outer", "1.2.0"), ("other", "3.0.0")])),
    ])
    let universe = TypstUniverse(cache: scratch.cache, transport: transport, registry: registry)
    await #expect(throws: TypstUniverseError.versionNotFound(outer, latest: try TypstPackageVersion("1.2.0"))) {
        try await universe.package(outer)
    }
    await #expect(throws: TypstUniverseError.notFound(inner)) { try await universe.package(inner) }
    #expect(try await universe.latestVersion(of: "other") == TypstPackageVersion(major: 3, minor: 0, patch: 0))
}

@Test func enforcesTheLockAndArchiveChecks() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let wrong = TypstPackageLock(digests: [outer: String(repeating: "0", count: 64)])
    let universe = TypstUniverse(cache: cache, transport: MockTransport.packages(), lock: wrong, registry: registry)
    let error = await #expect(throws: TypstUniverseError.self) { try await universe.package(outer) }
    guard case .checksumMismatch(outer, _, _) = error else { Issue.record("\(String(describing: error))"); return }
    #expect(!FileManager.default.fileExists(atPath: cache.directory.appendingPathComponent("preview/outer").path))

    // The archive of another package under this name.
    let swapped = MockTransport.packages([outer: PackageFixtures.inner])
    let checked = TypstUniverse(cache: cache, transport: swapped, registry: registry)
    let mismatch = await #expect(throws: TypstUniverseError.self) { try await checked.package(outer) }
    guard case .invalidArchive(let archive) = mismatch, archive.reason == .manifestMismatch else { Issue.record("\(String(describing: mismatch))"); return }

    let small = TypstUniverse(cache: cache, transport: MockTransport.packages(), registry: registry, maximumDownloadBytes: 16)
    let large = await #expect(throws: TypstUniverseError.self) { try await small.package(outer) }
    guard case .tooLarge = large else { Issue.record("\(String(describing: large))"); return }

    // A cached package whose record no longer matches the lock.
    let good = TypstUniverse(cache: cache, transport: MockTransport.packages(), registry: registry)
    _ = try await good.package(outer)
    let strict = TypstUniverse(cache: cache, transport: MockTransport(), policy: .cacheOnly, lock: wrong, registry: registry)
    await #expect(throws: TypstUniverseError.self) { try await strict.package(outer) }
}

@Test func lockRoundTripsAsSortedJSON() throws {
    let lock = TypstPackageLock(digests: [outer: String(repeating: "a", count: 64), inner: String(repeating: "b", count: 64)])
    let json = String(decoding: try lock.jsonData(), as: UTF8.self)
    #expect(json.range(of: "@preview/inner:0.2.0")!.lowerBound < json.range(of: "@preview/outer:1.0.0")!.lowerBound)
    #expect(try JSONDecoder().decode(TypstPackageLock.self, from: Data(json.utf8)) == lock)
    #expect(throws: (any Error).self) { try JSONDecoder().decode(TypstPackageLock.self, from: Data(#"{"@preview/a:1.0.0":"XYZ"}"#.utf8)) }
}

@Test func concurrentRequestsShareOneDownload() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let transport = MockTransport.packages()
    transport.delay = .milliseconds(100)
    let universe = TypstUniverse(cache: scratch.cache, transport: transport, registry: registry)
    async let first = universe.package(outer)
    async let second = universe.package(outer)
    let (a, b) = try await (first, second)
    #expect(a == b)
    #expect(transport.count == 1)
}

@Test func cancellationStoresNothing() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let transport = MockTransport.packages()
    transport.delay = .seconds(5)
    let universe = TypstUniverse(cache: cache, transport: transport, registry: registry)
    let session = try makeSession()
    let task = Task { try await universe.resolve(session) }
    try await Task.sleep(for: .milliseconds(100))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(!FileManager.default.fileExists(atPath: cache.directory.appendingPathComponent("preview/outer/1.0.0").path))
}

@Test func readsLocalAndCLIPlacedPackages() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let local = try TypstPackageSpec("@local/mine:0.1.0")
    let folder = cache.localDirectory!.appendingPathComponent("local/mine/0.1.0")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("[package]\nname = \"mine\"\nversion = \"0.1.0\"\nentrypoint = \"lib.typ\"\n".utf8).write(to: folder.appendingPathComponent("typst.toml"))
    try Data("#let mine = [Local]".utf8).write(to: folder.appendingPathComponent("lib.typ"))
    // A package placed by the Typst CLI: no record.
    let cli = cache.directory.appendingPathComponent("preview/inner/0.2.0/src")
    try FileManager.default.createDirectory(at: cli, withIntermediateDirectories: true)
    let unpacked = try TypstPackageArchive.unpack(PackageFixtures.inner, expecting: inner)
    for (path, file) in unpacked.package.files {
        let url = cache.directory.appendingPathComponent("preview/inner/0.2.0").appendingPathComponent(path)
        if case .bytes(let data) = file { try data.write(to: url) }
    }
    let universe = TypstUniverse(cache: cache, transport: MockTransport(), policy: .cacheOnly, registry: registry)
    let session = try makeSession("#import \"@local/mine:0.1.0\": mine\n#import \"@preview/inner:0.2.0\": name\n#mine #name")
    let resolution = try await universe.resolve(session)
    #expect(Set(resolution.fromCache) == [local, inner] && resolution.isComplete)
    #expect(await universe.lock.digests.isEmpty, "packages without a record are not added to the lock")
    await #expect(throws: TypstUniverseError.unsupportedNamespace(try TypstPackageSpec("@local/other:1.0.0"))) {
        try await TypstUniverse(cache: cache, transport: MockTransport(), registry: registry).package(TypstPackageSpec("@local/other:1.0.0"))
    }
}

@Test func indexIsCachedRefreshedWithETagAndLenient() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let transport = MockTransport(["/preview/index.json": .init(status: 200, data: index([("cetz", "0.4.2"), ("cetz", "0.3.0")]), etag: "\"v1\"")])
    let universe = TypstUniverse(cache: cache, transport: transport, registry: registry)
    let entries = try await universe.index()
    #expect(entries.map(\.spec.description) == ["@preview/cetz:0.4.2", "@preview/cetz:0.3.0"])
    #expect(entries.first?.description == "About cetz")
    _ = try await universe.index()
    #expect(transport.count == 1, "kept in memory")

    let fresh = TypstUniverse(cache: cache, transport: transport, registry: registry)
    _ = try await fresh.index()
    #expect(transport.count == 1, "fresh on disk")
    _ = try await fresh.index(refresh: true)
    #expect(transport.conditionalRequests == ["\"v1\""])

    let offline = MockTransport()
    offline.fail("/preview/index.json", Offline())
    let stale = TypstUniverse(cache: cache, transport: offline, policy: .preferCache(maximumIndexAge: .zero), registry: registry)
    #expect(try await stale.index().count == 2, "falls back to the stored copy")

    let session = try makeSession("#import \"@\"")
    try session.setPackageIndex(try await universe.completionIndex())
    let labels = try #require(try session.completions(at: 10, explicit: true)).completions.map(\.label)
    #expect(labels.contains { $0.contains("cetz:0.4.2") }, "\(labels)")
}

private final class EventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [TypstUniverseEvent] = []
    func append(_ event: TypstUniverseEvent) { lock.withLock { events.append(event) } }
    var all: [TypstUniverseEvent] { lock.withLock { events } }
}

private let thesis = try! TypstPackageSpec("@preview/thesis:1.0.0")

@Test func templatesBecomeProjectsThatCompile() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    let transport = MockTransport.packages([thesis: PackageFixtures.thesis, outer: PackageFixtures.outer])
    let universe = TypstUniverse(cache: cache, transport: transport, registry: registry)
    let project = try await universe.project(fromTemplate: thesis)
    #expect(project.main == "main.typ")
    #expect(project.files.keys.sorted() == ["chapters/intro.typ", "main.typ"], "only the template folder, without its prefix")

    // The template section survives in the cache record: no index needed offline.
    let offline = TypstUniverse(cache: cache, transport: MockTransport(), policy: .cacheOnly, registry: registry)
    #expect(try await offline.project(fromTemplate: thesis) == project)
    await #expect(throws: TypstUniverseError.notATemplate(outer)) { try await universe.project(fromTemplate: outer) }

    let folder = scratch.root.appendingPathComponent("New Thesis")
    try project.write(to: folder)
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("chapters/intro.typ").path))
    #expect(throws: TypstUniverseError.self, "never overwrites") { try project.write(to: folder) }

    let session = try TypstSession(project.typstProject, options: .init(clock: .unavailable))
    let resolution = try await offline.resolve(session)
    #expect(resolution.fromCache == [thesis] && resolution.isComplete)
    #expect(try session.compile().pdf.starts(with: Data("%PDF".utf8)))
}

@Test func templateSectionFallsBackToTheIndex() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let cache = scratch.cache
    // Placed by another tool: no record, so the index supplies the section.
    let unpacked = try TypstPackageArchive.unpack(PackageFixtures.thesis, expecting: thesis)
    for (path, file) in unpacked.package.files {
        let url = cache.directory.appendingPathComponent("preview/thesis/1.0.0").appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if case .bytes(let data) = file { try data.write(to: url) }
    }
    let entry = #"[{"name":"thesis","version":"1.0.0","template":{"path":"./template/","entrypoint":"main.typ"}}]"#
    let transport = MockTransport(["/preview/index.json": .init(status: 200, data: Data(entry.utf8))])
    let universe = TypstUniverse(cache: cache, transport: transport, registry: registry)
    #expect(try await universe.project(fromTemplate: thesis).main == "main.typ")
    #expect(cache.downloadedPackages() == [thesis])
}

@Test func indexCarriesBrowserMetadata() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let json = """
    [{"name":"cetz","version":"0.3.0","description":"Drawing","categories":["visualization"],"updatedAt":1700000000},
     {"name":"cetz","version":"0.4.2","description":"Drawing with CeTZ","authors":["Johannes Wolf"],"keywords":["canvas","tikz"],
      "categories":["visualization"],"disciplines":["mathematics"],"repository":"https://github.com/cetz-package/cetz","compiler":"0.13.0","updatedAt":1750000000},
     {"name":"charged-ieee","version":"0.1.4","description":"IEEE paper","categories":["paper"],
      "template":{"path":"template","entrypoint":"main.typ","thumbnail":"thumbnail.png"}},
     {"name":"odd","version":"1.0.0","template":"not an object","keywords":7}]
    """
    let transport = MockTransport(["/preview/index.json": .init(status: 200, data: Data(json.utf8))])
    let universe = TypstUniverse(cache: scratch.cache, transport: transport, registry: registry)
    let latest = try await universe.latestPackages()
    #expect(latest.map(\.spec.description) == ["@preview/cetz:0.4.2", "@preview/charged-ieee:0.1.4", "@preview/odd:1.0.0"])
    let cetz = latest[0]
    #expect(cetz.authors == ["Johannes Wolf"] && cetz.keywords == ["canvas", "tikz"] && cetz.disciplines == ["mathematics"])
    #expect(cetz.repository == "https://github.com/cetz-package/cetz" && cetz.compiler == "0.13.0")
    #expect(cetz.updated == Date(timeIntervalSince1970: 1_750_000_000) && !cetz.isTemplate)
    #expect(latest[2].template == nil && latest[2].keywords.isEmpty, "bad optional fields are dropped, the entry kept")
    #expect(try await universe.templates().map(\.spec.name) == ["charged-ieee"])
    #expect(try await universe.versions(of: "cetz").map(\.spec.version.description) == ["0.4.2", "0.3.0"])
    #expect(cetz.matches("TIKZ mathe") && cetz.matches("  ") && !cetz.matches("tikz physics"))
    let ieee = try TypstPackageSpec("@preview/charged-ieee:0.1.4")
    #expect(universe.thumbnailURL(for: ieee).absoluteString == "https://registry.test/preview/thumbnails/charged-ieee-0.1.4-small.webp")
    #expect(universe.thumbnailURL(for: ieee, small: false).lastPathComponent == "charged-ieee-0.1.4.webp")
}

@Test func copiedPackagesResolveWithoutCacheOrNetwork() async throws {
    let scratch = Scratch()
    defer { withExtendedLifetime(scratch) {} }
    let universe = TypstUniverse(cache: scratch.cache, transport: MockTransport.packages(), registry: registry)
    let vendored = scratch.root.appendingPathComponent("project/typst-packages")
    for spec in [outer, inner] { try await universe.copy(spec, into: vendored) }
    #expect(try await universe.copy(outer, into: vendored) == vendored.appendingPathComponent("preview/outer/1.0.0", isDirectory: true))
    #expect(TypstPackageCache.packages(in: vendored) == [inner, outer])
    #expect(!FileManager.default.fileExists(atPath: vendored.appendingPathComponent("preview/outer/1.0.0/.swift-typst.json").path))

    let empty = Scratch()
    defer { withExtendedLifetime(empty) {} }
    let transport = MockTransport()
    let offline = TypstUniverse(cache: empty.cache, transport: transport, policy: .cacheOnly, registry: registry)
    let session = try makeSession()
    let resolution = try await offline.resolve(session, vendored: [vendored])
    #expect(resolution.fromCache == [outer, inner] && resolution.isComplete)
    #expect(await offline.lock.digests.isEmpty && transport.count == 0)
    #expect(try session.compile().pdf.starts(with: Data("%PDF".utf8)))
}
