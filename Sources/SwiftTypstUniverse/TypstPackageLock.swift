import Foundation
@_exported import SwiftTypst

/// The SHA-256 of each package archive a document was resolved with.
///
/// Save it next to the document and pass it to ``TypstUniverse`` again: a
/// later download or cache entry with different contents is rejected with
/// ``TypstUniverseError/checksumMismatch(_:expected:actual:)``. Packages not
/// in the lock are trusted on first use and added.
///
/// The JSON form is an object from spec to lowercase hex digest, with sorted keys:
/// `{"@preview/cetz:0.4.2": "3f1c…"}`.
public struct TypstPackageLock: Sendable, Hashable, Codable {
    /// Digests by package.
    public var digests: [TypstPackageSpec: String]

    /// Creates a lock.
    /// - Parameter digests: The lowercase hex SHA-256 of each package's archive.
    public init(digests: [TypstPackageSpec: String] = [:]) {
        self.digests = digests
    }

    /// Decodes a lock from its JSON object form.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode([String: String].self)
        var digests: [TypstPackageSpec: String] = [:]
        for (key, value) in raw {
            guard value.count == 64, value.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid SHA-256 for \(key)"))
            }
            digests[try TypstPackageSpec(key)] = value
        }
        self.digests = digests
    }

    /// Encodes the lock as a JSON object.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Dictionary(uniqueKeysWithValues: digests.map { ($0.key.description, $0.value) }))
    }

    /// The lock as JSON with sorted keys, suitable for saving.
    /// - Returns: The UTF-8 JSON bytes.
    /// - Throws: An encoding error, which a valid lock never raises.
    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
