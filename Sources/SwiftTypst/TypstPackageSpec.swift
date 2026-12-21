import Foundation

/// A package version, `major.minor.patch`.
public struct TypstPackageVersion: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    /// The major version.
    public var major: UInt32
    /// The minor version.
    public var minor: UInt32
    /// The patch version.
    public var patch: UInt32

    /// Creates a version from its parts.
    /// - Parameters:
    ///   - major: The major version.
    ///   - minor: The minor version.
    ///   - patch: The patch version.
    public init(major: UInt32, minor: UInt32, patch: UInt32) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    /// Parses `major.minor.patch`.
    /// - Parameter string: The version, such as `"1.2.0"`.
    /// - Throws: ``TypstError/Code/invalidRequest`` for any other form.
    public init(_ string: String) throws {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              let major = UInt32(parts[0]), let minor = UInt32(parts[1]), let patch = UInt32(parts[2])
        else { throw TypstError(.invalidRequest, message: "Invalid package version: \(string)") }
        self.init(major: major, minor: minor, patch: patch)
    }

    /// The version as `major.minor.patch`.
    public var description: String { "\(major).\(minor).\(patch)" }

    /// Orders by major, then minor, then patch.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }

    /// Decodes a version from its string form.
    public init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes the version as its string form.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// A package identity such as `@preview/cetz:0.4.2`.
///
/// The engine reports missing packages with this type
/// (``TypstCompileResult/missingPackages``, ``TypstError/missingPackages``),
/// and ``TypstSession/setPackage(_:)`` accepts packages for it. Fetching
/// packages is up to the caller, for example with `SwiftTypstUniverse`.
public struct TypstPackageSpec: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    /// The namespace without `@`, such as `preview` or `local`.
    public var namespace: String
    /// The package name.
    public var name: String
    /// The exact version.
    public var version: TypstPackageVersion

    /// Creates a spec from its parts.
    /// - Parameters:
    ///   - namespace: The namespace, such as `preview`.
    ///   - name: The package name.
    ///   - version: The exact version.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the namespace or name
    ///   is not a Typst identifier.
    public init(namespace: String, name: String, version: TypstPackageVersion) throws {
        guard Self.isIdentifier(namespace) else { throw TypstError(.invalidRequest, message: "Invalid package namespace: \(namespace)") }
        guard Self.isIdentifier(name) else { throw TypstError(.invalidRequest, message: "Invalid package name: \(name)") }
        self.namespace = namespace
        self.name = name
        self.version = version
    }

    /// Parses `@namespace/name:major.minor.patch`.
    /// - Parameter string: The spec, such as `"@preview/cetz:0.4.2"`.
    /// - Throws: ``TypstError/Code/invalidRequest`` for any other form.
    public init(_ string: String) throws {
        guard string.hasPrefix("@"), let slash = string.firstIndex(of: "/"), let colon = string.lastIndex(of: ":"), slash < colon else {
            throw TypstError(.invalidRequest, message: "Invalid package spec: \(string)")
        }
        try self.init(
            namespace: String(string[string.index(after: string.startIndex)..<slash]),
            name: String(string[string.index(after: slash)..<colon]),
            version: TypstPackageVersion(String(string[string.index(after: colon)...]))
        )
    }

    /// The spec as `@namespace/name:version`.
    public var description: String { "@\(namespace)/\(name):\(version)" }

    /// Orders by namespace, name and version.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.namespace, lhs.name) == (rhs.namespace, rhs.name) ? lhs.version < rhs.version : (lhs.namespace, lhs.name) < (rhs.namespace, rhs.name)
    }

    /// Decodes a spec from its string form.
    public init(from decoder: any Decoder) throws {
        try self.init(decoder.singleValueContainer().decode(String.self))
    }

    /// Encodes the spec as its string form.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    /// Typst identifiers as used for package names: a letter or `_`, then
    /// letters, digits, `_` and `-`. Non-ASCII letters are allowed as in Typst.
    static func isIdentifier(_ string: String) -> Bool {
        guard let first = string.unicodeScalars.first else { return false }
        let start = first == "_" || first.properties.isXIDStart
        return start && string.unicodeScalars.dropFirst().allSatisfy { $0 == "_" || $0 == "-" || $0.properties.isXIDContinue }
    }
}

/// One entry of the package list offered by import completions.
public struct TypstPackageIndexEntry: Sendable, Hashable {
    /// The package and version.
    public var spec: TypstPackageSpec
    /// A short description shown next to the completion.
    public var description: String?

    /// Creates an index entry.
    /// - Parameters:
    ///   - spec: The package and version.
    ///   - description: A short description shown next to the completion.
    public init(spec: TypstPackageSpec, description: String? = nil) {
        self.spec = spec
        self.description = description
    }
}

extension TypstPackage {
    /// Creates a package for a parsed spec.
    /// - Parameters:
    ///   - spec: The package identity.
    ///   - files: The package files keyed by relative path.
    public init(spec: TypstPackageSpec, files: [String: TypstFile]) {
        self.init(name: spec.description, files: files)
    }

    /// The parsed ``name``, or `nil` if it is not a valid spec.
    public var spec: TypstPackageSpec? { try? TypstPackageSpec(name) }
}
