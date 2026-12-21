import Foundation

/// A one-click fix for a diagnostic, as ``TypstSession/fixes(for:)`` reports it.
public struct TypstFix: Sendable, Equatable, Decodable {
    /// What a fix does. Apps can localize ``TypstFix/title`` by kind; new
    /// kinds may appear in later releases, so handle unknown ones.
    public struct Kind: RawRepresentable, Sendable, Hashable, Decodable {
        /// The kind's stable string, such as `"spelling"`.
        public let rawValue: String
        /// Creates a kind from its string.
        /// - Parameter rawValue: The kind's stable string.
        public init(rawValue: String) { self.rawValue = rawValue }
        /// Decodes a kind from its string.
        public init(from decoder: any Decoder) throws {
            rawValue = try decoder.singleValueContainer().decode(String.self)
        }

        /// A misspelled variable or function, replaced by a name in scope.
        public static let spelling = Kind(rawValue: "spelling")
        /// `a-b` read as a name, rewritten as the subtraction `a - b`.
        public static let subtraction = Kind(rawValue: "subtraction")
        /// A name in math that only exists in code, prefixed with `#`.
        public static let addHash = Kind(rawValue: "addHash")
        /// A standard library name in math, accessed through `std.`.
        public static let useStd = Kind(rawValue: "useStd")
        /// Letters in math meant as single variables, separated by spaces.
        public static let separateLetters = Kind(rawValue: "separateLetters")
        /// Letters in math meant as text, put in quotes.
        public static let quoteText = Kind(rawValue: "quoteText")
        /// An unknown font family, replaced by the closest installed one.
        public static let font = Kind(rawValue: "font")
        /// A reference to a missing label, replaced by the closest label.
        public static let label = Kind(rawValue: "label")
        /// A misspelled named argument, replaced by a parameter of the function.
        public static let argument = Kind(rawValue: "argument")
        /// A number where a length is expected, given a unit.
        public static let addUnit = Kind(rawValue: "addUnit")
        /// An expression that needs context, wrapped in `context`.
        public static let wrapInContext = Kind(rawValue: "wrapInContext")
        /// A `#` in code, removed.
        public static let removeHash = Kind(rawValue: "removeHash")
        /// A `#` in markup that starts code by accident, escaped as `\#`.
        public static let escapeHash = Kind(rawValue: "escapeHash")
        /// An operator from another language (`!`, `&&`, `||`, `~=`), replaced
        /// by Typst's.
        public static let replaceOperator = Kind(rawValue: "replaceOperator")
    }

    /// A replacement of a UTF-8 byte range of a source.
    public struct Edit: Sendable, Equatable, Decodable {
        /// The virtual source path.
        public let path: String
        /// The inclusive UTF-8 byte offset.
        public let start: Int
        /// The exclusive UTF-8 byte offset; equal to ``start`` for an insertion.
        public let end: Int
        /// The replacement text.
        public let text: String

        /// The replaced range.
        public var range: TypstSourceRange { TypstSourceRange(path: path, start: start, end: end) }

        /// Creates an edit.
        /// - Parameters:
        ///   - path: The virtual source path.
        ///   - start: The inclusive UTF-8 byte offset.
        ///   - end: The exclusive UTF-8 byte offset.
        ///   - text: The replacement text.
        public init(path: String, start: Int, end: Int, text: String) {
            self.path = path
            self.start = start
            self.end = end
            self.text = text
        }
    }

    /// What the fix does, in English, for a menu, such as "Change to `box`".
    public let title: String
    /// What kind of fix this is.
    public let kind: Kind
    /// Whether this is the fix most likely meant, for a shortcut that applies
    /// it directly. At most one fix of a diagnostic is preferred.
    public let isPreferred: Bool
    /// The changes, which don't overlap. Apply them from the last to the first
    /// so earlier offsets stay valid.
    public let edits: [Edit]

    private enum CodingKeys: String, CodingKey { case title, kind, isPreferred = "preferred", edits }
}
