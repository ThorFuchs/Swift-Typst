import Foundation
import SwiftTypst

/// Packages on disk, in the layout the Typst CLI uses:
/// `<directory>/<namespace>/<name>/<version>/`.
///
/// Downloads are written to a temporary folder next to their destination and
/// then moved into place, so a cancelled or failed download never leaves a
/// partial package. Each downloaded package also gets a small
/// `.swift-typst.json` record with the archive's SHA-256. Packages placed by
/// other tools, such as the Typst CLI, are read as well; they have no record.
///
/// The cache reads only file contents and types. It uses no file timestamp or
/// disk space APIs, so it needs no required-reason entry in an app's privacy
/// manifest.
public struct TypstPackageCache: Sendable {
    /// The folder downloaded packages are stored in.
    public let directory: URL
    /// A read-only folder with the same layout for `@local` and other
    /// packages that are never downloaded, or `nil`.
    public let localDirectory: URL?

    /// Creates a cache in the given folders.
    /// - Parameters:
    ///   - directory: The folder for downloaded packages.
    ///   - localDirectory: The folder for packages that are never downloaded, or `nil`.
    public init(directory: URL, localDirectory: URL? = nil) {
        self.directory = directory
        self.localDirectory = localDirectory
    }

    /// The platform's standard folders, shared with the Typst CLI:
    ///
    /// | Platform | Downloads | Local packages |
    /// | --- | --- | --- |
    /// | macOS, iOS | `Library/Caches/typst/packages` | `Library/Application Support/typst/packages` |
    /// | Linux | `$XDG_CACHE_HOME/typst/packages` or `~/.cache/typst/packages` | `$XDG_DATA_HOME/typst/packages` or `~/.local/share/typst/packages` |
    ///
    /// In a sandboxed app both are inside the app's container. iOS may clear
    /// `Library/Caches` when storage runs low.
    public static var `default`: TypstPackageCache {
        let manager = FileManager.default
        #if canImport(Darwin)
        let caches = manager.urls(for: .cachesDirectory, in: .userDomainMask).first ?? manager.temporaryDirectory
        let support = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return TypstPackageCache(
            directory: caches.appendingPathComponent("typst/packages", isDirectory: true),
            localDirectory: support?.appendingPathComponent("typst/packages", isDirectory: true)
        )
        #else
        let environment = ProcessInfo.processInfo.environment
        let home = URL(fileURLWithPath: environment["HOME"] ?? NSHomeDirectory(), isDirectory: true)
        func base(_ variable: String, _ fallback: String) -> URL {
            if let value = environment[variable], value.hasPrefix("/") { return URL(fileURLWithPath: value, isDirectory: true) }
            return home.appendingPathComponent(fallback, isDirectory: true)
        }
        return TypstPackageCache(
            directory: base("XDG_CACHE_HOME", ".cache").appendingPathComponent("typst/packages", isDirectory: true),
            localDirectory: base("XDG_DATA_HOME", ".local/share").appendingPathComponent("typst/packages", isDirectory: true)
        )
        #endif
    }

    static let recordName = ".swift-typst.json"
    static let indexFolder = ".swift-typst-index"

    struct Record: Codable {
        var sha256: String
        /// The manifest's `[template]` section, kept because the cache
        /// can't parse `typst.toml` itself.
        var template: TypstPackageArchive.Template?
    }

    /// A package read from disk.
    struct Entry {
        var package: TypstPackage
        /// The archive digest, if this cache downloaded it.
        var sha256: String?
        /// The template section, if this cache downloaded it.
        var template: TypstPackageArchive.Template?
    }

    func folder(for spec: TypstPackageSpec, in root: URL) -> URL {
        root.appendingPathComponent(spec.namespace, isDirectory: true)
            .appendingPathComponent(spec.name, isDirectory: true)
            .appendingPathComponent(spec.version.description, isDirectory: true)
    }

    /// Reads a package from the local folder first, then the download folder.
    func read(_ spec: TypstPackageSpec, limits: TypstPackageArchive.Limits) throws -> Entry? {
        for root in [localDirectory, directory].compactMap({ $0 }) {
            let folder = folder(for: spec, in: root)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            let files = try Self.files(in: folder, limits: limits)
            let record = files[Self.recordName].flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
            var package = files.filter { $0.key != Self.recordName }.mapValues(TypstFile.bytes)
            guard package["typst.toml"] != nil else { continue }
            package.removeValue(forKey: Self.recordName)
            return Entry(package: TypstPackage(spec: spec, files: package), sha256: record?.sha256, template: record?.template)
        }
        return nil
    }

    /// Lists regular files below a folder by relative path. Symbolic links
    /// and other entries are skipped.
    static func files(in folder: URL, limits: TypstPackageArchive.Limits) throws -> [String: Data] {
        let manager = FileManager.default
        let base = folder.standardizedFileURL.path
        guard let enumerator = manager.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else {
            throw TypstUniverseError.cache("Can't read \(folder.path)")
        }
        var files: [String: Data] = [:]
        var total = 0
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            guard values.isRegularFile == true else { continue }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(base + "/") else { continue }
            let relative = String(path.dropFirst(base.count + 1))
            let data = try Data(contentsOf: url)
            total += data.count
            guard files.count < limits.maximumFiles, total <= limits.maximumBytes else {
                throw TypstUniverseError.tooLarge("Cached package in \(folder.path) exceeds its limits")
            }
            files[relative] = data
        }
        return files
    }

    /// Stores an unpacked package atomically. If another process stored the
    /// same package meanwhile, its copy is kept.
    func store(_ unpacked: TypstPackageArchive.Unpacked, as spec: TypstPackageSpec) throws {
        let manager = FileManager.default
        let destination = folder(for: spec, in: directory)
        let parent = destination.deletingLastPathComponent()
        let temporary = parent.appendingPathComponent(".tmp-\(spec.version)-\(UUID().uuidString)", isDirectory: true)
        do {
            try manager.createDirectory(at: temporary, withIntermediateDirectories: true)
            defer { try? manager.removeItem(at: temporary) }
            for (path, file) in unpacked.package.files {
                let url = temporary.appendingPathComponent(path)
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try file.contents.write(to: url)
            }
            try JSONEncoder().encode(Record(sha256: unpacked.sha256, template: unpacked.template))
                .write(to: temporary.appendingPathComponent(Self.recordName))
            if manager.fileExists(atPath: destination.path) { return }
            do {
                try manager.moveItem(at: temporary, to: destination)
            } catch where manager.fileExists(atPath: destination.path) {
                // Another writer won the race; its copy is equivalent.
            }
        } catch let error as TypstUniverseError {
            throw error
        } catch {
            throw TypstUniverseError.cache("Can't store \(spec): \(error.localizedDescription)")
        }
    }

    /// Reads a package from the local folder or the download folder.
    /// - Parameters:
    ///   - spec: The package to read.
    ///   - limits: Bounds for the package's files and bytes.
    /// - Throws: ``TypstUniverseError/cache(_:)`` if the folder can't be read,
    ///   ``TypstUniverseError/tooLarge(_:)`` if it exceeds `limits`.
    /// - Returns: The package, or `nil` if neither folder has it.
    public func package(_ spec: TypstPackageSpec, limits: TypstPackageArchive.Limits = .default) throws -> TypstPackage? {
        try read(spec, limits: limits)?.package
    }

    /// Every package in the download folder, sorted. Packages in
    /// ``localDirectory`` are not listed.
    /// - Returns: The packages' specs.
    public func downloadedPackages() -> [TypstPackageSpec] {
        Self.packages(in: directory)
    }

    /// Every package in a folder with the `<namespace>/<name>/<version>/`
    /// layout that has a `typst.toml`, sorted.
    /// - Parameter root: The folder to search.
    /// - Returns: The packages' specs.
    public static func packages(in root: URL) -> [TypstPackageSpec] {
        let manager = FileManager.default
        func folders(_ url: URL) -> [String] {
            ((try? manager.contentsOfDirectory(atPath: url.path)) ?? []).filter { !$0.hasPrefix(".") }
        }
        var specs: [TypstPackageSpec] = []
        for namespace in folders(root) {
            let namespaceURL = root.appendingPathComponent(namespace, isDirectory: true)
            for name in folders(namespaceURL) {
                let nameURL = namespaceURL.appendingPathComponent(name, isDirectory: true)
                for version in folders(nameURL) {
                    guard manager.fileExists(atPath: nameURL.appendingPathComponent(version).appendingPathComponent("typst.toml").path),
                          let parsed = try? TypstPackageVersion(version),
                          let spec = try? TypstPackageSpec(namespace: namespace, name: name, version: parsed)
                    else { continue }
                    specs.append(spec)
                }
            }
        }
        return specs.sorted()
    }

    /// Deletes a downloaded package, for example after its digest no longer
    /// matches the lock. Local packages are never deleted.
    /// - Parameter spec: The package to delete; a package that isn't there is ignored.
    /// - Throws: ``TypstUniverseError/cache(_:)`` if the folder can't be removed.
    public func remove(_ spec: TypstPackageSpec) throws {
        let folder = folder(for: spec, in: directory)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            throw TypstUniverseError.cache("Can't remove \(spec): \(error.localizedDescription)")
        }
    }

    // MARK: Index

    struct StoredIndex: Codable {
        var etag: String?
        var fetched: Date
        var data: Data
    }

    private func indexURL(_ namespace: String) -> URL {
        directory.appendingPathComponent(Self.indexFolder, isDirectory: true).appendingPathComponent("\(namespace).json")
    }

    func readIndex(_ namespace: String) -> StoredIndex? {
        guard let data = try? Data(contentsOf: indexURL(namespace)) else { return nil }
        return try? JSONDecoder().decode(StoredIndex.self, from: data)
    }

    func writeIndex(_ index: StoredIndex, _ namespace: String) {
        let url = indexURL(namespace)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(WASI)
        // WASI has no temporary files; a torn write only costs a re-download.
        try? JSONEncoder().encode(index).write(to: url)
        #else
        try? JSONEncoder().encode(index).write(to: url, options: .atomic)
        #endif
    }
}

extension TypstFile {
    /// The file's bytes.
    var contents: Data {
        switch self {
        case .text(let text): Data(text.utf8)
        case .bytes(let data): data
        }
    }
}
