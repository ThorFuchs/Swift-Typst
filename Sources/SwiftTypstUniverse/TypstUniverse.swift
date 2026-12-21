import Foundation
import SwiftTypst

/// When ``TypstUniverse`` may use the network.
public enum TypstUniversePolicy: Sendable, Equatable {
    /// Use the cache first and download what's missing. The package index is
    /// refreshed when it is older than a day.
    case online
    /// Never use the network: only cached and local packages.
    case cacheOnly
    /// Like ``online``, but refresh the index only when it is older than the given age.
    case preferCache(maximumIndexAge: Duration)

    var allowsNetwork: Bool { self != .cacheOnly }

    var maximumIndexAge: Duration {
        switch self {
        case .online: .seconds(86_400)
        case .cacheOnly: .seconds(Int64.max)
        case .preferCache(let age): age
        }
    }
}

/// One entry of the Typst Universe package index.
public struct TypstUniversePackageInfo: Sendable, Hashable {
    /// The package in the `@preview` namespace.
    public let spec: TypstPackageSpec
    /// The package description.
    public let description: String?
    /// The SPDX license expression.
    public let license: String?
    /// The authors as written in the manifest.
    public var authors: [String] = []
    /// Search keywords.
    public var keywords: [String] = []
    /// Typst Universe categories, such as `visualization` or `thesis`.
    public var categories: [String] = []
    /// Disciplines, such as `physics`.
    public var disciplines: [String] = []
    /// The source repository URL.
    public var repository: String?
    /// The homepage URL.
    public var homepage: String?
    /// The minimum Typst version, if any.
    public var compiler: String?
    /// The `[template]` section, for template packages.
    public var template: TypstPackageArchive.Template?
    /// When this version was published, if the index says.
    public var updated: Date?

    /// Creates an entry.
    /// - Parameters:
    ///   - spec: The package and version.
    ///   - description: A short description.
    ///   - license: The SPDX license expression.
    public init(spec: TypstPackageSpec, description: String? = nil, license: String? = nil) {
        self.spec = spec
        self.description = description
        self.license = license
    }

    /// Whether the package is a template.
    public var isTemplate: Bool { template != nil }

    /// The entry as offered by import completions.
    public var indexEntry: TypstPackageIndexEntry { .init(spec: spec, description: description) }

    /// Whether every word of a search appears in the name, description,
    /// keywords, categories, disciplines or authors, ignoring case and accents.
    /// - Parameter search: The words to look for; an empty search matches everything.
    /// - Returns: Whether every word was found.
    public func matches(_ search: String) -> Bool {
        let words = search.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = ([spec.name, description ?? ""] + keywords + categories + disciplines + authors).joined(separator: " ")
        return words.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

/// Progress reported by ``TypstUniverse/resolve(_:vendored:maximumRounds:progress:)``.
public enum TypstUniverseEvent: Sendable, Equatable {
    /// The compile in this round reported these missing packages.
    case missing([TypstPackageSpec])
    /// A package is being downloaded.
    case downloading(TypstPackageSpec)
    /// A package was added to the session, from the cache or a download.
    case loaded(TypstPackageSpec, fromCache: Bool)
    /// A package could not be provided.
    case failed(TypstPackageSpec, TypstUniverseError)
}

/// The outcome of ``TypstUniverse/resolve(_:vendored:maximumRounds:progress:)``.
public struct TypstResolution: Sendable, Equatable {
    /// Packages downloaded and added to the session.
    public var downloaded: [TypstPackageSpec] = []
    /// Packages added to the session from the cache or the local folder.
    public var fromCache: [TypstPackageSpec] = []
    /// Packages that could not be provided, with the reason.
    public var unresolved: [TypstPackageSpec: TypstUniverseError] = [:]
    /// Compiles run, including the last one.
    public var rounds = 0
    /// Whether the last compile reported no missing packages.
    public var isComplete: Bool { unresolved.isEmpty && !stoppedEarly }
    /// Whether the round limit ended the loop while packages were still missing.
    public var stoppedEarly = false
}

/// Provides Typst Universe packages (`@preview/…`) to sessions: from a cache
/// on disk, or downloaded, checked and stored.
///
/// ```swift
/// let universe = TypstUniverse(lock: savedLock)
/// let resolution = try await universe.resolve(session)
/// for (spec, error) in resolution.unresolved { show(spec, error) }
/// save(await universe.lock)
/// let result = try session.compile()
/// ```
///
/// Downloads are limited to 32 MiB and unpacked with
/// `TypstPackageArchive`, which checks the archive and its manifest. Typst
/// Universe publishes no checksums, so integrity rests on HTTPS, those checks
/// and the ``lock``. Concurrent requests for the same package share one download.
public actor TypstUniverse {
    /// The registry, `https://packages.typst.org` by default.
    public nonisolated let registry: URL
    /// Where packages are cached.
    public nonisolated let cache: TypstPackageCache
    /// The network policy.
    public var policy: TypstUniversePolicy
    /// Digests of every package provided so far, including those passed in.
    public private(set) var lock: TypstPackageLock
    /// Limits for unpacking.
    public nonisolated let limits: TypstPackageArchive.Limits
    /// The largest download accepted.
    public nonisolated let maximumDownloadBytes: Int

    private let transport: any TypstUniverseTransport
    private var inFlight: [TypstPackageSpec: Task<(TypstPackage, Bool), any Error>] = [:]
    private var index: [TypstUniversePackageInfo]?

    static let namespace = "preview"

    /// Creates a client.
    /// - Parameters:
    ///   - cache: Where packages are stored and read.
    ///   - transport: Performs the HTTP requests.
    ///   - policy: When the network may be used.
    ///   - lock: Digests to enforce, for example saved with a document.
    ///   - registry: The registry's base URL.
    ///   - limits: Limits for unpacking.
    ///   - maximumDownloadBytes: The largest archive or index accepted.
    public init(
        cache: TypstPackageCache = .default,
        transport: any TypstUniverseTransport,
        policy: TypstUniversePolicy = .online,
        lock: TypstPackageLock = .init(),
        registry: URL = URL(string: "https://packages.typst.org")!,
        limits: TypstPackageArchive.Limits = .default,
        maximumDownloadBytes: Int = 32 << 20
    ) {
        self.cache = cache
        self.transport = transport
        self.policy = policy
        self.lock = lock
        self.registry = registry
        self.limits = limits
        self.maximumDownloadBytes = maximumDownloadBytes
    }

    #if !os(WASI)
    /// Creates a client that downloads with `URLSession`.
    /// - Parameters:
    ///   - cache: Where packages are stored and read.
    ///   - policy: When the network may be used.
    ///   - lock: Digests to enforce, for example saved with a document.
    public init(cache: TypstPackageCache = .default, policy: TypstUniversePolicy = .online, lock: TypstPackageLock = .init()) {
        self.init(cache: cache, transport: URLSessionTransport(), policy: policy, lock: lock)
    }
    #endif

    /// Sets the network policy.
    /// - Parameter policy: The new policy, used from the next request on.
    public func setPolicy(_ policy: TypstUniversePolicy) { self.policy = policy }

    // MARK: Resolving sessions

    /// Compiles the session (layout only), provides every missing package and
    /// compiles again, until nothing is missing, nothing more can be
    /// provided, or `maximumRounds` compiles have run. Packages that packages
    /// import are found in later rounds.
    ///
    /// Compile errors other than missing packages are left to the caller's
    /// next compile. Cancelling the task stops between downloads and
    /// throws `CancellationError`; nothing partial is stored.
    ///
    /// - Parameters:
    ///   - session: The session to compile and provide packages to.
    ///   - vendored: Folders with the `<namespace>/<name>/<version>/` layout,
    ///     such as a project's embedded packages (see
    ///     ``copy(_:into:)``). They are searched first, in order; their
    ///     packages are not checked against or added to the ``lock``.
    ///   - maximumRounds: The most compiles to run.
    ///   - progress: Called for every event.
    /// - Returns: Which packages came from the network or the cache, and which
    ///   could not be provided and why.
    /// - Throws: `CancellationError` if the task is cancelled.
    public func resolve(
        _ session: TypstSession,
        vendored: [URL] = [],
        maximumRounds: Int = 16,
        progress: (@Sendable (TypstUniverseEvent) -> Void)? = nil
    ) async throws -> TypstResolution {
        var resolution = TypstResolution()
        while resolution.rounds < maximumRounds {
            try Task.checkCancellation()
            resolution.rounds += 1
            let missing: [TypstPackageSpec]
            do {
                missing = try session.compile(export: false).missingPackages
            } catch let error as TypstError {
                missing = error.missingPackages
            }
            let open = missing.filter { resolution.unresolved[$0] == nil }
            guard !open.isEmpty else { return resolution }
            progress?(.missing(open))
            for spec in open {
                try Task.checkCancellation()
                do {
                    if let package = try Self.vendoredPackage(spec, in: vendored, limits: limits) {
                        try session.setPackage(package)
                        resolution.fromCache.append(spec)
                        progress?(.loaded(spec, fromCache: true))
                        continue
                    }
                    let (package, fromCache) = try await provide(spec, progress: progress)
                    try session.setPackage(package)
                    if fromCache { resolution.fromCache.append(spec) } else { resolution.downloaded.append(spec) }
                    progress?(.loaded(spec, fromCache: fromCache))
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    let failure = error as? TypstUniverseError ?? .cache(String(describing: error))
                    resolution.unresolved[spec] = failure
                    progress?(.failed(spec, failure))
                }
            }
        }
        resolution.stoppedEarly = true
        return resolution
    }

    // MARK: Packages

    /// Provides one package from the cache or by downloading it.
    /// - Parameter spec: The package to provide.
    /// - Returns: The package's files.
    /// - Throws: ``TypstUniverseError`` or `CancellationError`.
    public func package(_ spec: TypstPackageSpec) async throws -> TypstPackage {
        try await provide(spec, progress: nil).0
    }

    func provide(_ spec: TypstPackageSpec, progress: (@Sendable (TypstUniverseEvent) -> Void)?) async throws -> (TypstPackage, Bool) {
        if let running = inFlight[spec] { return try await running.value }
        let task = Task { try await self.obtain(spec, progress: progress) }
        inFlight[spec] = task
        defer { inFlight[spec] = nil }
        // The download is a task of its own so concurrent callers can share
        // it; cancelling the first caller cancels it.
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func obtain(_ spec: TypstPackageSpec, progress: (@Sendable (TypstUniverseEvent) -> Void)?) async throws -> (TypstPackage, Bool) {
        if let entry = try cachedEntry(spec) {
            // A package without a record (placed by another tool) can't be
            // checked against the lock; it is used as is.
            if let actual = entry.sha256, lock.digests[spec] == nil { lock.digests[spec] = actual }
            return (entry.package, true)
        }
        guard spec.namespace == Self.namespace else { throw TypstUniverseError.unsupportedNamespace(spec) }
        guard policy.allowsNetwork else { throw TypstUniverseError.offline(spec) }
        progress?(.downloading(spec))
        let url = registry.appendingPathComponent(Self.namespace).appendingPathComponent("\(spec.name)-\(spec.version).tar.gz")
        let response = try await fetch(url, ifNoneMatch: nil, spec: spec)
        try Task.checkCancellation()
        switch response.status {
        case 200:
            break
        case 404:
            let newest = try? await latestVersion(of: spec.name)
            if let newest { throw TypstUniverseError.versionNotFound(spec, latest: newest) }
            throw TypstUniverseError.notFound(spec)
        default:
            throw TypstUniverseError.network("HTTP \(response.status) for \(url.absoluteString)")
        }
        let unpacked: TypstPackageArchive.Unpacked
        do {
            unpacked = try TypstPackageArchive.unpack(response.data, expecting: spec, limits: limits)
        } catch let error as TypstPackageArchive.Error {
            switch error.reason {
            case .tooLarge: throw TypstUniverseError.tooLarge(error.message)
            case .incompatibleCompiler: throw TypstUniverseError.incompatibleCompiler(spec, error.message)
            default: throw TypstUniverseError.invalidArchive(error)
            }
        }
        if let expected = lock.digests[spec], expected != unpacked.sha256 {
            throw TypstUniverseError.checksumMismatch(spec, expected: expected, actual: unpacked.sha256)
        }
        try Task.checkCancellation()
        try cache.store(unpacked, as: spec)
        lock.digests[spec] = unpacked.sha256
        return (unpacked.package, false)
    }

    /// Reads a cached package and checks it against the lock.
    func cachedEntry(_ spec: TypstPackageSpec) throws -> TypstPackageCache.Entry? {
        guard let entry = try cache.read(spec, limits: limits) else { return nil }
        if let expected = lock.digests[spec], let actual = entry.sha256, expected != actual {
            throw TypstUniverseError.checksumMismatch(spec, expected: expected, actual: actual)
        }
        return entry
    }

    private func fetch(_ url: URL, ifNoneMatch: String?, spec: TypstPackageSpec?) async throws -> TypstHTTPResponse {
        do {
            return try await transport.get(url, ifNoneMatch: ifNoneMatch, maximumBytes: maximumDownloadBytes)
        } catch let error as TypstUniverseError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw TypstUniverseError.network(error.localizedDescription)
        }
    }

    // MARK: Index

    /// The Typst Universe package index: every version of every package.
    ///
    /// The index is cached on disk with its `ETag` and refreshed according to
    /// ``policy``; `refresh` forces a check. Without network the cached copy
    /// is used. Entries this version can't read are skipped, because the
    /// index format is not stable upstream.
    /// - Parameter refresh: Whether to check for a newer index even if the cached one is recent.
    /// - Returns: Every version of every package.
    /// - Throws: A ``TypstUniverseError`` only when no copy is available at all.
    public func index(refresh: Bool = false) async throws -> [TypstUniversePackageInfo] {
        if let index, !refresh { return index }
        let stored = cache.readIndex(Self.namespace)
        let age = stored.map { Date().timeIntervalSince($0.fetched) } ?? .infinity
        let fresh = age >= 0 && age < Double(policy.maximumIndexAge.components.seconds)
        if let stored, (fresh && !refresh) || !policy.allowsNetwork {
            let parsed = Self.parseIndex(stored.data)
            index = parsed
            return parsed
        }
        guard policy.allowsNetwork else { throw TypstUniverseError.network("No cached package index and the network is not allowed") }
        let url = registry.appendingPathComponent(Self.namespace).appendingPathComponent("index.json")
        do {
            let response = try await fetch(url, ifNoneMatch: stored?.etag, spec: nil)
            let data: Data
            switch response.status {
            case 200: data = response.data
            case 304 where stored != nil: data = stored!.data
            default: throw TypstUniverseError.network("HTTP \(response.status) for \(url.absoluteString)")
            }
            cache.writeIndex(.init(etag: response.status == 304 ? stored?.etag : response.etag, fetched: Date(), data: data), Self.namespace)
            let parsed = Self.parseIndex(data)
            index = parsed
            return parsed
        } catch let error as TypstUniverseError {
            guard let stored else { throw error }
            let parsed = Self.parseIndex(stored.data)
            index = parsed
            return parsed
        }
    }

    /// The newest version of a `@preview` package in the index.
    /// - Parameter name: The package name, without namespace or version.
    /// - Returns: The newest version.
    /// - Throws: ``TypstUniverseError/notFound(_:)`` if the index doesn't list it.
    public func latestVersion(of name: String) async throws -> TypstPackageVersion {
        let versions = try await index().filter { $0.spec.name == name }.map(\.spec.version)
        guard let newest = versions.max() else {
            throw TypstUniverseError.notFound(try TypstPackageSpec(namespace: Self.namespace, name: name, version: .init(major: 0, minor: 0, patch: 0)))
        }
        return newest
    }

    /// The index as entries for `TypstSession.setPackageIndex(_:)`.
    /// - Parameter refresh: Whether to check for a newer index even if the cached one is recent.
    /// - Returns: One entry per version.
    /// - Throws: A ``TypstUniverseError`` only when no copy of the index is available.
    public func completionIndex(refresh: Bool = false) async throws -> [TypstPackageIndexEntry] {
        try await index(refresh: refresh).map(\.indexEntry)
    }

    /// The newest version of every package in the index, sorted by name.
    /// - Parameter refresh: Whether to check for a newer index even if the cached one is recent.
    /// - Returns: One entry per package.
    /// - Throws: A ``TypstUniverseError`` only when no copy of the index is available.
    public func latestPackages(refresh: Bool = false) async throws -> [TypstUniversePackageInfo] {
        Self.latest(of: try await index(refresh: refresh))
    }

    /// The newest version of every template package, sorted by name.
    /// - Parameter refresh: Whether to check for a newer index even if the cached one is recent.
    /// - Returns: One entry per template package.
    /// - Throws: A ``TypstUniverseError`` only when no copy of the index is available.
    public func templates(refresh: Bool = false) async throws -> [TypstUniversePackageInfo] {
        try await latestPackages(refresh: refresh).filter(\.isTemplate)
    }

    /// Every version of a package in the index, newest first.
    /// - Parameter name: The package name, without namespace or version.
    /// - Returns: One entry per version; empty if the index doesn't list the package.
    /// - Throws: A ``TypstUniverseError`` only when no copy of the index is available.
    public func versions(of name: String) async throws -> [TypstUniversePackageInfo] {
        try await index().filter { $0.spec.name == name }.sorted { $0.spec.version > $1.spec.version }
    }

    static func latest(of entries: [TypstUniversePackageInfo]) -> [TypstUniversePackageInfo] {
        var newest: [String: TypstUniversePackageInfo] = [:]
        for entry in entries where newest[entry.spec.name].map({ $0.spec.version < entry.spec.version }) ?? true {
            newest[entry.spec.name] = entry
        }
        return newest.values.sorted { $0.spec.name < $1.spec.name }
    }

    /// Where Typst Universe serves a template's preview image, as WebP.
    ///
    /// This is the address typst.app uses; Typst publishes no stability
    /// promise for it, so treat a failed request as "no thumbnail".
    /// - Parameters:
    ///   - spec: The template package.
    ///   - small: The miniature instead of the full-size image.
    /// - Returns: The image's address.
    public nonisolated func thumbnailURL(for spec: TypstPackageSpec, small: Bool = true) -> URL {
        registry.appendingPathComponent(spec.namespace).appendingPathComponent("thumbnails")
            .appendingPathComponent("\(spec.name)-\(spec.version)\(small ? "-small" : "").webp")
    }

    private struct RawEntry: Decodable {
        let name: String
        let version: String
        let description: String?
        let license: String?
        let authors: [String]?
        let keywords: [String]?
        let categories: [String]?
        let disciplines: [String]?
        let repository: String?
        let homepage: String?
        let compiler: String?
        let template: TypstPackageArchive.Template?
        let updatedAt: Double?

        private enum CodingKeys: String, CodingKey {
            case name, version, description, license, authors, keywords, categories, disciplines, repository, homepage, compiler, template, updatedAt
        }

        // Only name and version are required; an optional field of an
        // unexpected shape is dropped instead of the whole entry.
        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            version = try c.decode(String.self, forKey: .version)
            description = try? c.decodeIfPresent(String.self, forKey: .description)
            license = try? c.decodeIfPresent(String.self, forKey: .license)
            authors = try? c.decodeIfPresent([String].self, forKey: .authors)
            keywords = try? c.decodeIfPresent([String].self, forKey: .keywords)
            categories = try? c.decodeIfPresent([String].self, forKey: .categories)
            disciplines = try? c.decodeIfPresent([String].self, forKey: .disciplines)
            repository = try? c.decodeIfPresent(String.self, forKey: .repository)
            homepage = try? c.decodeIfPresent(String.self, forKey: .homepage)
            compiler = try? c.decodeIfPresent(String.self, forKey: .compiler)
            template = try? c.decodeIfPresent(TypstPackageArchive.Template.self, forKey: .template)
            updatedAt = try? c.decodeIfPresent(Double.self, forKey: .updatedAt)
        }
    }

    private struct Lenient: Decodable {
        let entry: RawEntry?
        init(from decoder: any Decoder) throws { entry = try? RawEntry(from: decoder) }
    }

    static func parseIndex(_ data: Data) -> [TypstUniversePackageInfo] {
        guard let entries = try? JSONDecoder().decode([Lenient].self, from: data) else { return [] }
        return entries.compactMap { item in
            guard let entry = item.entry,
                  let version = try? TypstPackageVersion(entry.version),
                  let spec = try? TypstPackageSpec(namespace: namespace, name: entry.name, version: version)
            else { return nil }
            var info = TypstUniversePackageInfo(spec: spec, description: entry.description, license: entry.license)
            info.authors = entry.authors ?? []
            info.keywords = entry.keywords ?? []
            info.categories = entry.categories ?? []
            info.disciplines = entry.disciplines ?? []
            info.repository = entry.repository
            info.homepage = entry.homepage
            info.compiler = entry.compiler
            info.template = entry.template
            info.updated = entry.updatedAt.flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
            return info
        }
    }
}
