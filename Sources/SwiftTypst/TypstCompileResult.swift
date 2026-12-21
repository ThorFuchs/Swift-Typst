import Foundation

/// The PDF, warnings and requested label positions produced by one compilation.
public struct TypstCompileResult: Sendable {
    /// The exported PDF bytes.
    public let pdf: Data
    /// Pages in the exported PDF, after page selection.
    public let pageCount: Int
    /// Pages in the laid-out document, before page selection.
    public let documentPageCount: Int
    /// Non-fatal diagnostics emitted during compilation and export.
    public let warnings: [TypstDiagnostic]
    /// The located elements for ``TypstCompileOptions/labels``, grouped by
    /// label in the requested order and in document order within each label.
    public let positions: [TypstLabelPosition]
    /// Packages the document imports that were not supplied, sorted.
    /// Usually empty here: a missing import fails the compile, and the
    /// packages are then in ``TypstError/missingPackages``.
    public var missingPackages: [TypstPackageSpec] = []
}

/// The layout position of one labelled element.
///
/// Coordinates are in typographic points (1/72 inch) from the top-left corner
/// of the page, before page selection. For `#metadata(…) <label>` elements,
/// ``value`` contains the metadata value as JSON.
public struct TypstLabelPosition: Sendable, Equatable {
    /// The label name, without angle brackets.
    public let label: String
    /// The one-based page number in the laid-out document.
    public let page: Int
    /// The horizontal distance from the left page edge, in points.
    public let x: Double
    /// The vertical distance from the top page edge, in points.
    public let y: Double
    /// The value of a `metadata` element, or `nil` for other elements.
    public let value: TypstJSON?

    /// The element's place in the document.
    public var position: TypstDocumentPosition { TypstDocumentPosition(page: page, x: x, y: y) }

    /// Decodes ``value`` into a `Decodable` type.
    /// - Parameter type: The type to decode.
    /// - Returns: The decoded value.
    /// - Throws: ``TypstError/Code/invalidRequest`` if there is no value, or a
    ///   decoding error if it does not match `type`.
    public func decodeValue<T: Decodable>(as type: T.Type) throws -> T {
        guard let value else { throw TypstError(.invalidRequest, message: "Element \(label) has no metadata value") }
        return try value.decode(type)
    }
}

extension TypstLabelPosition: Decodable {
    private enum CodingKeys: String, CodingKey { case label, page, x, y, value }

    /// Decodes a position from the bridge's JSON representation.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        label = try container.decode(String.self, forKey: .label)
        page = try container.decode(Int.self, forKey: .page)
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
        // A JSON null means "no metadata value"; metadata(none) is reported as nil too.
        value = try container.decodeIfPresent(TypstJSON.self, forKey: .value).flatMap { $0 == .null ? nil : $0 }
    }
}

/// A JSON value, as produced by Typst's `metadata` serialization.
public enum TypstJSON: Sendable, Hashable, Codable {
    /// `null`, Typst `none`.
    case null
    /// A boolean.
    case bool(Bool)
    /// A number. Integers are exact up to 2^53.
    case number(Double)
    /// A string.
    case string(String)
    /// An array.
    case array([TypstJSON])
    /// An object, Typst `dictionary`.
    case object([String: TypstJSON])

    /// Decodes any JSON value.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([TypstJSON].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: TypstJSON].self))
        }
    }

    /// Encodes the value as JSON.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    /// The member for `key` of an object, otherwise `nil`.
    /// - Parameter key: The member's name.
    /// - Returns: The member's value, or `nil` if there is none or this isn't an object.
    public subscript(key: String) -> TypstJSON? {
        if case .object(let object) = self { return object[key] }
        return nil
    }

    /// The string of a `.string` value.
    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    /// The number of a `.number` value.
    public var doubleValue: Double? {
        if case .number(let value) = self { return value }
        return nil
    }

    /// The number of a `.number` value that is an exactly representable integer.
    public var intValue: Int? {
        if case .number(let value) = self, let exact = Int(exactly: value) { return exact }
        return nil
    }

    /// Decodes the value into a `Decodable` type by way of JSON.
    /// - Parameter type: The type to decode.
    /// - Returns: The decoded value.
    /// - Throws: A decoding error if the value does not match `type`.
    public func decode<T: Decodable>(_ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONEncoder().encode(self))
    }
}
