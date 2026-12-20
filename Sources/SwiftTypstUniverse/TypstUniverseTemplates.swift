import Foundation
import SwiftTypst

/// The files of a new project made from a template package, as `typst init`
/// makes them.
public struct TypstTemplateProject: Sendable, Equatable {
    /// The template package.
    public let spec: TypstPackageSpec
    /// The main file, relative to the project folder.
    public let main: String
    /// Every file of the new project, keyed by relative path.
    public let files: [String: Data]

    /// Creates a project.
    /// - Parameters:
    ///   - spec: The template package.
    ///   - main: The main file, relative to the project folder.
    ///   - files: Every file of the new project, keyed by relative path.
    public init(spec: TypstPackageSpec, main: String, files: [String: Data]) {
        self.spec = spec
        self.main = main
        self.files = files
    }

    /// The project's text files as a `TypstProject`, without packages.
    public var typstProject: TypstProject {
        TypstProject(main: main, files: files.mapValues(TypstFile.bytes))
    }

    /// Writes the files into a folder, creating it and any subfolders.
    ///
    /// Nothing is overwritten: if any file already exists the call throws
    /// before writing anything.
    /// - Throws: ``TypstUniverseError/cache(_:)`` naming the first file that
    ///   exists or can't be written.
    /// - Parameter folder: The project folder.
    public func write(to folder: URL) throws {
        let manager = FileManager.default
        for path in files.keys.sorted() where manager.fileExists(atPath: folder.appendingPathComponent(path).path) {
            throw TypstUniverseError.cache("\(path) already exists in \(folder.lastPathComponent)")
        }
        do {
            for (path, data) in files {
                let url = folder.appendingPathComponent(path)
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .withoutOverwriting)
            }
        } catch {
            throw TypstUniverseError.cache("Can't write the new project: \(error.localizedDescription)")
        }
    }

    /// The files below `template.path` of a package, with that prefix removed.
    static func make(from package: TypstPackage, spec: TypstPackageSpec, template: TypstPackageArchive.Template) throws -> TypstTemplateProject {
        let root = Self.normalized(template.path)
        let prefix = root.isEmpty ? "" : root + "/"
        var files: [String: Data] = [:]
        for (path, file) in package.files where path.hasPrefix(prefix) {
            let relative = String(path.dropFirst(prefix.count))
            guard !relative.isEmpty else { continue }
            files[relative] = file.contents
        }
        let main = Self.normalized(template.entrypoint)
        guard !main.isEmpty, files[main] != nil else { throw TypstUniverseError.notATemplate(spec) }
        return TypstTemplateProject(spec: spec, main: main, files: files)
    }

    /// Removes `./`, leading and trailing slashes and empty components.
    static func normalized(_ path: String) -> String {
        path.split(separator: "/").filter { !$0.isEmpty && $0 != "." }.joined(separator: "/")
    }
}

public extension TypstUniverse {
    /// Makes a new project from a template package, downloading the package
    /// if it isn't cached.
    ///
    /// The template section comes from the cache record written at download,
    /// or else from the package index. Template files usually import the
    /// package itself (`#import "@preview/name:1.0.0"`), so compile the
    /// project with ``resolve(_:vendored:maximumRounds:progress:)``.
    /// - Throws: ``TypstUniverseError/notATemplate(_:)`` if the package has
    ///   no template, or any error of ``package(_:)``.
    /// - Parameter spec: The template package.
    /// - Returns: The new project's files.
    func project(fromTemplate spec: TypstPackageSpec) async throws -> TypstTemplateProject {
        let package = try await provide(spec, progress: nil).0
        var template = try cachedEntry(spec)?.template
        if template == nil {
            template = try? await index().first { $0.spec == spec }?.template
        }
        guard let template else { throw TypstUniverseError.notATemplate(spec) }
        return try TypstTemplateProject.make(from: package, spec: spec, template: template)
    }

    /// Copies a package, downloading it if needed, into a folder with the
    /// `<namespace>/<name>/<version>/` layout, for example to embed it in a
    /// project so the project compiles without Universe. An existing copy
    /// is left as it is.
    ///
    /// Packages a package imports are not copied; copy every package that
    /// ``resolve(_:vendored:maximumRounds:progress:)`` provided.
    /// - Parameters:
    ///   - spec: The package to copy.
    ///   - root: The folder with the `<namespace>/<name>/<version>/` layout.
    /// - Returns: The package's folder.
    /// - Throws: Any error of ``package(_:)``, or ``TypstUniverseError/cache(_:)``
    ///   if the files can't be written.
    @discardableResult
    func copy(_ spec: TypstPackageSpec, into root: URL) async throws -> URL {
        let destination = root.appendingPathComponent(spec.namespace, isDirectory: true)
            .appendingPathComponent(spec.name, isDirectory: true)
            .appendingPathComponent(spec.version.description, isDirectory: true)
        let manager = FileManager.default
        if manager.fileExists(atPath: destination.appendingPathComponent("typst.toml").path) { return destination }
        let package = try await provide(spec, progress: nil).0
        let temporary = destination.deletingLastPathComponent()
            .appendingPathComponent(".tmp-\(spec.version)-\(UUID().uuidString)", isDirectory: true)
        do {
            try manager.createDirectory(at: temporary, withIntermediateDirectories: true)
            defer { try? manager.removeItem(at: temporary) }
            for (path, file) in package.files {
                let url = temporary.appendingPathComponent(path)
                try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try file.contents.write(to: url)
            }
            if manager.fileExists(atPath: destination.path) { try manager.removeItem(at: destination) }
            try manager.moveItem(at: temporary, to: destination)
        } catch {
            throw TypstUniverseError.cache("Can't copy \(spec): \(error.localizedDescription)")
        }
        return destination
    }

    /// A package from the first vendored folder that has it.
    ///
    /// Used by ``resolve(_:vendored:maximumRounds:progress:)``; public by accident
    /// in 1.6.0 and kept until 2.0.
    /// - Parameters:
    ///   - spec: The package to look for.
    ///   - folders: Folders with the `<namespace>/<name>/<version>/` layout, in order.
    ///   - limits: Bounds for the package's files and bytes.
    /// - Returns: The package, or `nil` if no folder has it.
    /// - Throws: ``TypstUniverseError/cache(_:)`` or ``TypstUniverseError/tooLarge(_:)``
    ///   if a folder that has it can't be read.
    static func vendoredPackage(_ spec: TypstPackageSpec, in folders: [URL], limits: TypstPackageArchive.Limits) throws -> TypstPackage? {
        for folder in folders {
            if let package = try TypstPackageCache(directory: folder).package(spec, limits: limits) { return package }
        }
        return nil
    }
}
