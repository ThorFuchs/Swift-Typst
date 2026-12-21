internal import CTypstBridge
import Foundation

/// An immutable set of font files that is parsed once and reused across compiles.
///
/// Creating a font set copies and parses the files a single time. Pass the set
/// as `fonts:` when creating a ``TypstProject`` for every compilation that
/// needs the fonts: the bytes are not copied into each compile request and the
/// font book for the set is built only once.
///
/// Font files are also cached process-wide by SHA-256 while any set holding
/// them is alive, so two sets created from identical bytes share the parsed
/// faces. Two sets are equal when they contain the same files in the same order.
///
/// ```swift
/// let fonts = try TypstFontSet(data: [interRegular, interBold])
/// let project = TypstProject(main: "main.typ", files: files, fonts: fonts)
/// ```
public struct TypstFontSet: Sendable, Hashable {
    final class Storage: @unchecked Sendable {
        // The Rust set is immutable after creation and safe to share.
        let handle: OpaquePointer
        init(handle: OpaquePointer) { self.handle = handle }
        deinit { swift_typst_font_set_free(handle) }
    }

    let storage: Storage
    /// The SHA-256 digest over the ordered SHA-256 digests of the font files.
    public let digest: Data
    /// The number of font faces in all files, counting each face of a collection.
    public let faceCount: Int
    /// The combined size of the font files in bytes.
    public let byteCount: Int

    /// Parses OpenType, TrueType or collection font files.
    /// - Parameter data: The font files, in search order.
    /// - Throws: ``TypstError/Code/invalidRequest`` if a file contains no
    ///   readable font face.
    @available(*, deprecated, renamed: "init(fonts:)")
    public init(data: [Data]) throws {
        try self.init(fonts: data)
    }

    /// Parses OpenType, TrueType or collection font files.
    /// - Parameter fonts: The font files, in search order.
    /// - Throws: ``TypstError/Code/invalidRequest`` if a file contains no
    ///   readable font face.
    public init(fonts: [Data]) throws {
        let data = fonts
        var joined = Data()
        var offsets: [Int] = []
        for font in data {
            offsets.append(joined.count)
            joined.append(font)
        }
        if joined.isEmpty { joined.append(0) }
        var failedIndex = 0
        let handle: OpaquePointer? = joined.withUnsafeBytes { buffer in
            let base = buffer.bindMemory(to: UInt8.self).baseAddress!
            let pointers: [UnsafePointer<UInt8>?] = offsets.map { base + $0 }
            let lengths = data.map(\.count)
            return pointers.withUnsafeBufferPointer { pointers in
                lengths.withUnsafeBufferPointer { lengths in
                    swift_typst_font_set_create(pointers.baseAddress, lengths.baseAddress, data.count, &failedIndex)
                }
            }
        }
        guard let handle else {
            throw TypstError(.invalidRequest, message: failedIndex < data.count
                ? "Font file at index \(failedIndex) contains no readable faces"
                : "Failed to create a font set")
        }
        storage = Storage(handle: handle)
        var bytes = [UInt8](repeating: 0, count: 32)
        swift_typst_font_set_digest(handle, &bytes)
        digest = Data(bytes)
        faceCount = swift_typst_font_set_face_count(handle)
        byteCount = swift_typst_font_set_byte_count(handle)
    }

    /// Whether both sets contain the same font files in the same order.
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.digest == rhs.digest }

    /// Hashes the set's content digest.
    public func hash(into hasher: inout Hasher) { hasher.combine(digest) }
}

/// A token that asks a running compilation to stop early.
///
/// Cancellation is cooperative: the compiler checks the token before layout,
/// between layout and PDF export, and after export. Layout and export
/// themselves are not interruptible, so a cancelled call can still take as long
/// as the current phase. A cancelled call throws ``TypstError`` with the code
/// ``TypstError/Code/cancelled``. Once cancelled, a token stays cancelled; use
/// a new token for each compilation.
///
/// ```swift
/// let token = TypstCancellationToken()
/// let result = try await withTaskCancellationHandler {
///     try compiler.compile(project, options: .init(cancellation: token))
/// } onCancel: {
///     token.cancel()
/// }
/// ```
public final class TypstCancellationToken: @unchecked Sendable, Hashable {
    // The Rust flag is atomic; the pointer itself never changes.
    let handle: OpaquePointer

    /// Creates a token that is not cancelled.
    public init() { handle = swift_typst_cancellation_create() }
    deinit { swift_typst_cancellation_free(handle) }

    /// Requests cancellation. Safe to call from any thread, more than once.
    public func cancel() { swift_typst_cancellation_cancel(handle) }

    /// Whether ``cancel()`` has been called.
    public var isCancelled: Bool { swift_typst_cancellation_is_cancelled(handle) }

    /// Tokens are equal only to themselves.
    public static func == (lhs: TypstCancellationToken, rhs: TypstCancellationToken) -> Bool { lhs === rhs }

    /// Hashes the token's identity.
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
