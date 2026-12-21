internal import CTypstBridge
import Foundation

/// Unpacks Typst package archives (`.tar.gz`, as served by Typst Universe)
/// in memory, without file system or network access.
///
/// The archive must contain only regular files and directories with safe
/// relative paths, stay within ``Limits``, and contain a `typst.toml` whose
/// name and version match the expected spec and whose minimum compiler
/// version this engine satisfies.
///
/// ```swift
/// let unpacked = try TypstPackageArchive.unpack(data, expecting: spec)
/// try session.setPackage(unpacked.package)
/// ```
public enum TypstPackageArchive {
    /// Bounds applied while unpacking.
    public struct Limits: Sendable, Hashable, Encodable {
        /// Maximum number of files.
        public var maximumFiles: Int
        /// Maximum unpacked bytes.
        public var maximumBytes: Int
        /// Maximum ratio of unpacked to packed bytes, checked past 1 MiB.
        public var maximumRatio: Int

        /// Defaults that fit every Universe package by a wide margin:
        /// 4096 files, 128 MiB and a ratio of 100.
        public static let `default` = Limits(maximumFiles: 4096, maximumBytes: 128 << 20, maximumRatio: 100)

        /// Creates limits.
        /// - Parameters:
        ///   - maximumFiles: Maximum number of files.
        ///   - maximumBytes: Maximum unpacked bytes.
        ///   - maximumRatio: Maximum ratio of unpacked to packed bytes.
        public init(maximumFiles: Int, maximumBytes: Int, maximumRatio: Int) {
            self.maximumFiles = maximumFiles
            self.maximumBytes = maximumBytes
            self.maximumRatio = maximumRatio
        }

        private enum CodingKeys: String, CodingKey { case maximumFiles = "maxFiles", maximumBytes = "maxBytes", maximumRatio = "maxRatio" }
    }

    /// Why an archive was rejected.
    public struct Error: Swift.Error, Sendable, Equatable, CustomStringConvertible {
        /// The rejection category.
        public enum Reason: String, Sendable, Equatable {
            /// The spec or limits were invalid.
            case invalidRequest
            /// The archive exceeds ``Limits``.
            case tooLarge
            /// The archive is corrupt, has unsafe paths or unsupported entries, or no valid `typst.toml`.
            case invalidArchive
            /// The manifest names another package or version, or its entrypoint is missing.
            case manifestMismatch
            /// The package needs a newer Typst than this engine.
            case incompatibleCompiler
        }
        /// The rejection category.
        public let reason: Reason
        /// Details from the engine.
        public let message: String
        /// The reason and message.
        public var description: String { "\(reason.rawValue): \(message)" }
    }

    /// The `[package]` section of a package's `typst.toml`.
    public struct Manifest: Sendable, Hashable, Decodable {
        /// The package name.
        public let name: String
        /// The package version.
        public let version: TypstPackageVersion
        /// The path of the file `#import` loads.
        public let entrypoint: String
        /// The authors as written in the manifest.
        public let authors: [String]
        /// The SPDX license expression.
        public let license: String?
        /// A short description.
        public let description: String?
        /// The minimum Typst version, if any.
        public let compiler: String?
        /// The source repository URL.
        public let repository: String?
        /// The homepage URL.
        public let homepage: String?
        /// Search keywords.
        public let keywords: [String]
        /// Typst Universe categories, such as `visualization` or `thesis`.
        public let categories: [String]
        /// Disciplines the package is meant for, such as `physics`.
        public let disciplines: [String]

        private enum CodingKeys: String, CodingKey {
            case name, version, entrypoint, authors, license, description, compiler, repository, homepage, keywords, categories, disciplines
        }

        /// Decodes the manifest section from the bridge's JSON.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            version = try container.decode(TypstPackageVersion.self, forKey: .version)
            entrypoint = try container.decode(String.self, forKey: .entrypoint)
            authors = try container.decodeIfPresent([String].self, forKey: .authors) ?? []
            license = try container.decodeIfPresent(String.self, forKey: .license)
            description = try container.decodeIfPresent(String.self, forKey: .description)
            compiler = try container.decodeIfPresent(String.self, forKey: .compiler)
            repository = try container.decodeIfPresent(String.self, forKey: .repository)
            homepage = try container.decodeIfPresent(String.self, forKey: .homepage)
            keywords = try container.decodeIfPresent([String].self, forKey: .keywords) ?? []
            categories = try container.decodeIfPresent([String].self, forKey: .categories) ?? []
            disciplines = try container.decodeIfPresent([String].self, forKey: .disciplines) ?? []
        }
    }

    /// The `[template]` section of a template package's `typst.toml`.
    ///
    /// A new project made from the template gets the files below ``path``
    /// and opens ``entrypoint``, as `typst init` does.
    public struct Template: Sendable, Hashable, Codable {
        /// The folder inside the package whose files make up a new project.
        public let path: String
        /// The main file of a new project, relative to ``path``.
        public let entrypoint: String
        /// The preview image, relative to the package root. Typst Universe
        /// leaves it out of the archive and serves it separately.
        public let thumbnail: String?

        /// Creates a template section.
        /// - Parameters:
        ///   - path: The template folder, relative to the package root.
        ///   - entrypoint: The main file of a new project, relative to `path`.
        ///   - thumbnail: The preview image, relative to the package root.
        public init(path: String, entrypoint: String, thumbnail: String? = nil) {
            self.path = path
            self.entrypoint = entrypoint
            self.thumbnail = thumbnail
        }
    }

    /// An unpacked and checked package.
    public struct Unpacked: Sendable, Equatable {
        /// The package, ready for ``TypstSession/setPackage(_:)`` or ``TypstProject/packages``.
        public let package: TypstPackage
        /// The parsed manifest.
        public let manifest: Manifest
        /// The lowercase hex SHA-256 of the archive bytes as given.
        public let sha256: String
        /// The `[template]` section, for template packages.
        public var template: Template? = nil
    }

    /// Unpacks and checks an archive.
    /// - Parameters:
    ///   - archive: The `.tar.gz` bytes.
    ///   - spec: The package the archive must contain.
    ///   - limits: Bounds for files and bytes.
    /// - Returns: The package, its manifest, its checksum and any template section.
    /// - Throws: ``Error`` if the archive is rejected, ``TypstError`` if the bridge fails.
    public static func unpack(_ archive: Data, expecting spec: TypstPackageSpec, limits: Limits = .default) throws -> Unpacked {
        guard limits.maximumFiles >= 0, limits.maximumBytes >= 0, limits.maximumRatio >= 0 else {
            throw Error(reason: .invalidRequest, message: "Limits must be nonnegative")
        }
        let request = try TypstCompiler.encode(UnpackRequest(spec: spec.description, limits: limits))
        var archive = archive
        let length = archive.count
        if archive.isEmpty { archive.append(0) }
        let handle = request.withUnsafeBytes { request in
            archive.withUnsafeBytes { archive in
                swift_typst_package_unpack(
                    request.bindMemory(to: UInt8.self).baseAddress, request.count,
                    archive.bindMemory(to: UInt8.self).baseAddress, length
                )
            }
        }
        let (reply, data) = try TypstCompiler.metadata(handle, as: UnpackReply.self)
        guard reply.status == "ok", let package = reply.package, let sha256 = reply.sha256, let ranges = reply.files else {
            throw Error(reason: reply.reason.flatMap(Error.Reason.init(rawValue:)) ?? .invalidArchive, message: reply.message ?? "Unknown error")
        }
        var files: [String: TypstFile] = [:]
        for range in ranges {
            guard range.offset >= 0, range.length >= 0, range.offset + range.length <= data.count else {
                throw TypstError(.bridgeError, message: "Bridge returned an invalid file range")
            }
            let bytes = data.subdata(in: data.startIndex + range.offset..<data.startIndex + range.offset + range.length)
            // Bytes stay exact; the engine reads valid UTF-8 files as sources.
            files[range.path] = .bytes(bytes)
        }
        return Unpacked(package: TypstPackage(spec: spec, files: files), manifest: package, sha256: sha256, template: reply.template)
    }
}

private struct UnpackRequest: Encodable {
    let spec: String
    let limits: TypstPackageArchive.Limits
}

private struct UnpackReply: Decodable {
    struct Range: Decodable { let path: String; let offset: Int; let length: Int }
    let status: String
    let reason: String?
    let message: String?
    let sha256: String?
    let package: TypstPackageArchive.Manifest?
    let template: TypstPackageArchive.Template?
    let files: [Range]?
}
