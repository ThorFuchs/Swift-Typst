/// Converts between the UTF-8 byte offsets that Typst reports, the UTF-16
/// offsets of text views and `NSRange`, and the line and UTF-16 column
/// positions of the Language Server Protocol.
///
/// Every offset in Swift-Typst, such as ``TypstDiagnostic/range``,
/// ``TypstSemanticToken/range`` or the cursor of
/// ``TypstSession/completions(in:at:explicit:)``, counts UTF-8 bytes. Make a
/// map once per revision of a source and convert with it:
///
/// ```swift
/// let map = TypstSourceMap(text)
/// let cursor = map.utf8Offset(utf16: 3)
/// let items = try session.completions(at: cursor)
/// if let range = try session.semanticTokens().first?.range {
///     let highlighted = map.utf16Range(utf8: range)   // for the text view
///     print(highlighted)
/// }
/// ```
///
/// Lines end at `\n`, `\r\n` or `\r`, as in the Language Server Protocol.
public struct TypstSourceMap: Sendable, Hashable {
    /// The UTF-16 offset of every UTF-8 byte boundary, plus the end. Bytes
    /// inside a character map to the character's start.
    private let utf16ByUTF8: [Int]
    /// The UTF-8 offset of every UTF-16 code unit boundary, plus the end. The
    /// second unit of a surrogate pair maps to the character's start.
    private let utf8ByUTF16: [Int]
    /// The UTF-16 offset where each line starts.
    private let lineStarts: [Int]

    /// Indexes a source once; conversions are then constant time, or
    /// logarithmic in the number of lines for line positions.
    /// - Parameter text: The source text, exactly as given to the session.
    public init(_ text: String) {
        var utf16ByUTF8 = [Int]()
        var utf8ByUTF16 = [Int]()
        var lineStarts = [0]
        utf16ByUTF8.reserveCapacity(text.utf8.count + 1)
        utf8ByUTF16.reserveCapacity(text.utf16.count + 1)
        var utf8 = 0
        var utf16 = 0
        var previousWasCR = false
        for scalar in text.unicodeScalars {
            let units = UTF16.width(scalar)
            let bytes = UTF8.width(scalar)
            for _ in 0..<bytes { utf16ByUTF8.append(utf16) }
            for _ in 0..<units { utf8ByUTF16.append(utf8) }
            utf8 += bytes
            utf16 += units
            switch scalar {
            case "\n":
                if previousWasCR { lineStarts[lineStarts.count - 1] = utf16 } else { lineStarts.append(utf16) }
            case "\r":
                lineStarts.append(utf16)
            default:
                break
            }
            previousWasCR = scalar == "\r"
        }
        utf16ByUTF8.append(utf16)
        utf8ByUTF16.append(utf8)
        self.utf16ByUTF8 = utf16ByUTF8
        self.utf8ByUTF16 = utf8ByUTF16
        self.lineStarts = lineStarts
    }

    /// The source's length in UTF-8 bytes.
    public var utf8Count: Int { utf16ByUTF8.count - 1 }

    /// The source's length in UTF-16 code units.
    public var utf16Count: Int { utf8ByUTF16.count - 1 }

    /// The number of lines; an empty source has one.
    public var lineCount: Int { lineStarts.count }

    /// The UTF-16 offset of a UTF-8 offset.
    /// - Parameter offset: A UTF-8 offset; values outside the source are
    ///   clamped to it, and an offset inside a character maps to its start.
    /// - Returns: The UTF-16 offset.
    public func utf16Offset(utf8 offset: Int) -> Int {
        utf16ByUTF8[min(max(offset, 0), utf16ByUTF8.count - 1)]
    }

    /// The UTF-8 offset of a UTF-16 offset.
    /// - Parameter offset: A UTF-16 offset; values outside the source are
    ///   clamped to it, and the middle of a surrogate pair maps to its start.
    /// - Returns: The UTF-8 offset.
    public func utf8Offset(utf16 offset: Int) -> Int {
        utf8ByUTF16[min(max(offset, 0), utf8ByUTF16.count - 1)]
    }

    /// The UTF-16 range of a UTF-8 range.
    /// - Parameter range: A half-open UTF-8 range, such as ``TypstSourceRange/start``
    ///   up to ``TypstSourceRange/end``.
    /// - Returns: The half-open UTF-16 range, for `NSRange(_:)` or a text view.
    public func utf16Range(utf8 range: Range<Int>) -> Range<Int> {
        let lower = utf16Offset(utf8: range.lowerBound)
        return lower..<max(lower, utf16Offset(utf8: range.upperBound))
    }

    /// The UTF-8 range of a UTF-16 range.
    /// - Parameter range: A half-open UTF-16 range, such as a text view's selection.
    /// - Returns: The half-open UTF-8 range.
    public func utf8Range(utf16 range: Range<Int>) -> Range<Int> {
        let lower = utf8Offset(utf16: range.lowerBound)
        return lower..<max(lower, utf8Offset(utf16: range.upperBound))
    }

    /// The zero-based line and UTF-16 column of a UTF-8 offset, as the
    /// Language Server Protocol counts them.
    /// - Parameter offset: A UTF-8 offset, clamped to the source.
    /// - Returns: The line and the UTF-16 column in that line.
    public func position(utf8 offset: Int) -> (line: Int, column: Int) {
        let utf16 = utf16Offset(utf8: offset)
        let line = line(utf16: utf16)
        return (line, utf16 - lineStarts[line])
    }

    /// The UTF-8 offset of a zero-based line and UTF-16 column.
    /// - Parameters:
    ///   - line: The line; lines past the source map to its end.
    ///   - column: The UTF-16 column; columns past the line clamp to the
    ///     start of the next line.
    /// - Returns: The UTF-8 offset.
    public func utf8Offset(line: Int, column: Int) -> Int {
        guard line >= 0 else { return 0 }
        guard line < lineStarts.count else { return utf8Count }
        let start = lineStarts[line]
        let end = line + 1 < lineStarts.count ? lineStarts[line + 1] : utf16Count
        return utf8Offset(utf16: min(start + max(column, 0), end))
    }

    private func line(utf16 offset: Int) -> Int {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if lineStarts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return low
    }
}
