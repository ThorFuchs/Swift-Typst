internal import CTypstBridge
import Foundation

/// A long-lived Typst project for editors: sources are updated incrementally,
/// compiles reuse the engine's caches, and IDE queries (completion, hover,
/// go-to-definition, source-to-preview jumps and highlighting) read the same
/// world and the last laid-out document.
///
/// ```swift
/// let session = try TypstSession(project)
/// try session.setSource(text, at: "main.typ")
/// let result = try session.compile(options: .init(cancellation: token))
/// let items = try session.completions(at: cursorUTF8Offset)
/// ```
///
/// All offsets are UTF-8 byte offsets into the named source. Calls are
/// synchronous and thread-safe: updates and queries never wait for a running
/// compile, which works on a snapshot of the sources taken when it starts.
/// After an update, queries read the new sources together with the layout of
/// the last successful compile until the next compile finishes.
public final class TypstSession: @unchecked Sendable {
    /// The project-relative path of the entry point.
    public let main: String
    /// The `sys.inputs` values fixed when the session was created.
    public let inputs: [String: String]

    private let handle: OpaquePointer
    // Keeps the font handle alive as long as the session that refers to it.
    private let fontStorage: TypstFontSet.Storage?

    /// Creates a session from a project snapshot.
    ///
    /// The session's `sys.inputs` are ``TypstProject/inputs``.
    /// - Parameters:
    ///   - project: The entry point, its in-memory resources and its inputs.
    ///   - clock: The clock for compiles that don't pass one; ``setClock(_:)`` changes it.
    ///   - limits: Bounds for the project's bytes and for exported PDFs.
    /// - Throws: A ``TypstError`` if the project is invalid.
    public convenience init(_ project: TypstProject, clock: TypstClock = .system, limits: TypstResourceLimits = .init()) throws {
        try self.init(project, settings: TypstCompileOptions(clock: clock, limits: limits))
    }

    /// Creates a session from a project snapshot and compile options, of
    /// which only the inputs, the clock and the limits are used.
    /// - Parameters:
    ///   - project: The entry point and its in-memory resources.
    ///   - options: Settings fixed for the session's lifetime: inputs,
    ///     the initial clock and resource limits for the project bytes.
    /// - Throws: A ``TypstError`` if the project is invalid, or if
    ///   ``TypstProject/inputs`` and the options' inputs give one key
    ///   different values.
    @available(*, deprecated, message: "Put inputs in TypstProject.inputs and use init(_:clock:limits:)")
    public convenience init(_ project: TypstProject, options: TypstCompileOptions) throws {
        try self.init(project, settings: options)
    }

    private init(_ project: TypstProject, settings options: TypstCompileOptions) throws {
        var request = try TypstCompiler.encodeRequest(project, options: options)
        let blobLength = request.blob.count
        if request.blob.isEmpty { request.blob.append(0) }
        let fontStorage = project.fontSet?.storage
        var error: OpaquePointer?
        let handle = withExtendedLifetime(fontStorage) {
            request.json.withUnsafeBytes { json in
                request.blob.withUnsafeBytes { blob in
                    swift_typst_session_create(
                        json.bindMemory(to: UInt8.self).baseAddress, json.count,
                        blob.bindMemory(to: UInt8.self).baseAddress, blobLength,
                        fontStorage?.handle, &error
                    )
                }
            }
        }
        guard let handle else {
            if error != nil { _ = try TypstCompiler.compileResult(error, limits: .init()) }
            throw TypstError(.bridgeError, message: "Failed to create a Typst session")
        }
        self.handle = handle
        self.fontStorage = fontStorage
        self.main = project.main
        self.inputs = request.inputs
    }

    deinit { swift_typst_session_free(handle) }

    // MARK: Updates

    /// Replaces a source file's text, reparsing only what changed.
    /// - Parameters:
    ///   - text: The new UTF-8 source text.
    ///   - path: The project-relative path of the source; a new path adds a file.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path is invalid.
    /// - Returns: The UTF-8 range of the new text that differs from the old
    ///   one, or the whole text for a new file.
    @discardableResult
    public func setSource(_ text: String, at path: String) throws -> Range<Int> {
        let reply = try send([.setSource(text, at: path)])
        guard let edit = reply.edits.first else { return 0..<text.utf8.count }
        return edit.start..<edit.end
    }

    /// Adds or replaces a file, such as an image or a UTF-8 source.
    /// - Parameters:
    ///   - file: The file's contents.
    ///   - path: The project-relative path of the file.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path is invalid.
    public func setFile(_ file: TypstFile, at path: String) throws {
        try apply([.setFile(file, at: path)])
    }

    /// Removes a file. The entry point can't be removed.
    /// - Parameter path: The project-relative path of the file.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path is invalid
    ///   or is the entry point.
    public func removeFile(at path: String) throws {
        try apply([.removeFile(at: path)])
    }

    /// Sets the clock used by later compiles that don't pass one.
    /// - Parameter clock: The time exposed to the document.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the date or the
    ///   offset is out of range.
    public func setClock(_ clock: TypstClock) throws {
        let (seconds, offset) = try TypstCompiler.clock(clock)
        var update = UpdateRequest(kind: "setClock")
        update.unixSeconds = seconds
        update.localOffsetSeconds = offset
        try self.update([update], blob: Data())
    }

    /// Adds a package, or replaces all files of a package with the same spec.
    ///
    /// Use it after a compile reports ``TypstError/missingPackages``, for
    /// example with an archive unpacked by ``TypstPackageArchive``.
    /// - Parameter package: The package and its files.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the name is not a
    ///   valid spec, the package has no files, or a path is invalid.
    public func setPackage(_ package: TypstPackage) throws {
        try apply([.setPackage(package)])
    }

    /// Removes all files of a package.
    /// - Parameter spec: The package to remove.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the package isn't loaded.
    public func removePackage(_ spec: TypstPackageSpec) throws {
        try apply([.removePackage(spec)])
    }

    /// Sets the packages offered when completing `#import "@`. Without
    /// a colon only the newest version of each package is offered.
    /// - Parameter entries: The packages to offer, replacing the previous index.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the bridge rejects the index.
    public func setPackageIndex(_ entries: [TypstPackageIndexEntry]) throws {
        var update = UpdateRequest(kind: "setPackageIndex")
        update.entries = entries.map { .init(spec: $0.spec.description, description: $0.description) }
        try self.update([update], blob: Data())
    }

    /// Applies several updates at once: either all of them or, if one is
    /// invalid, none.
    ///
    /// Use it for changes that must not be compiled half done, such as
    /// renaming a file (``Update/removeFile(at:)`` and ``Update/setSource(_:at:)``)
    /// or replacing a folder of images.
    ///
    /// ```swift
    /// try session.apply([
    ///     .removeFile(at: "intro.typ"),
    ///     .setSource("= Introduction", at: "chapters/intro.typ"),
    ///     .setSource(#"#include "chapters/intro.typ""#, at: "main.typ"),
    /// ])
    /// ```
    /// - Parameter updates: The updates, applied in order.
    /// - Throws: ``TypstError/Code/invalidRequest`` if any update is invalid;
    ///   the session is then unchanged.
    public func apply(_ updates: [Update]) throws {
        try send(updates)
    }

    @discardableResult
    private func send(_ updates: [Update]) throws -> UpdateReply {
        var blob = Data()
        let requests = updates.map { $0.request(&blob) }
        return try update(requests, blob: blob)
    }

    @discardableResult
    private func update(_ updates: [UpdateRequest], blob: Data) throws -> UpdateReply {
        let json = try TypstCompiler.encode(updates)
        let handle = json.withUnsafeBytes { json in
            blob.withUnsafeBytes { blob in
                swift_typst_session_update(
                    self.handle, json.bindMemory(to: UInt8.self).baseAddress, json.count,
                    blob.bindMemory(to: UInt8.self).baseAddress, blob.count
                )
            }
        }
        let (reply, _) = try TypstCompiler.metadata(handle, as: UpdateReply.self)
        guard reply.status == "ok" else { throw TypstError(.invalidRequest, message: reply.message) }
        return reply
    }

    // MARK: Compiling

    /// Compiles the current sources.
    /// - Parameters:
    ///   - options: PDF, limit, cache, label, clock and cancellation settings.
    ///     ``TypstCompileOptions/inputs`` must be empty or equal ``inputs``.
    ///   - export: When false, only layout runs and the PDF stays empty,
    ///     which is enough for diagnostics and IDE queries.
    /// - Returns: The PDF (if exported), page counts, warnings and positions.
    /// - Throws: A ``TypstError`` if compilation or export fails or is cancelled.
    public func compile(options: TypstCompileOptions = .init(), export: Bool = true) throws -> TypstCompileResult {
        guard options.inputs.isEmpty || options.inputs == inputs else {
            throw TypstError(.invalidRequest, message: "Session inputs are fixed when the session is created")
        }
        guard (options.cacheRetention ?? 0) >= 0, (options.limits.maximumPDFBytes ?? 0) >= 0 else {
            throw TypstError(.invalidRequest, message: "Cache retention and limits must be nonnegative")
        }
        if options.pdf.identifier?.isEmpty == true {
            throw TypstError(.invalidRequest, message: "PDF identifier must not be empty")
        }
        let (seconds, offset) = try TypstCompiler.clock(options.clock)
        let request = CompileRequest(
            pdf: try TypstCompiler.pdf(options.pdf),
            export: export,
            cacheRetention: options.cacheRetention,
            labels: options.labels,
            clock: .init(unixSeconds: seconds, localOffsetSeconds: offset)
        )
        let json = try TypstCompiler.encode(request)
        let token = options.cancellation
        let handle = withExtendedLifetime(token) {
            json.withUnsafeBytes { json in
                swift_typst_session_compile(self.handle, json.bindMemory(to: UInt8.self).baseAddress, json.count, token?.handle)
            }
        }
        return try TypstCompiler.compileResult(handle, limits: options.limits)
    }

    // MARK: Language services

    /// Completions at a cursor, or `nil` where nothing can be completed.
    /// - Parameters:
    ///   - path: The source file; `nil` is the entry point.
    ///   - offset: The cursor's UTF-8 offset in that source.
    ///   - explicit: Whether the user asked for completions, which also
    ///     offers them where typing alone wouldn't.
    /// - Returns: The completions and the offset they replace from, or `nil`.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no
    ///   source or the offset is outside it.
    public func completions(in path: String? = nil, at offset: Int, explicit: Bool = false) throws -> TypstCompletions? {
        var completions: TypstCompletions? = try query(.init(kind: "complete", path: path ?? main, offset: offset, explicit: explicit))
        completions?.cursor = offset
        return completions
    }

    /// The hover text for the item at a cursor.
    /// - Parameters:
    ///   - path: The source file; `nil` is the entry point.
    ///   - offset: The cursor's UTF-8 offset in that source.
    ///   - side: Which side of the cursor the item is on.
    /// - Returns: The text or code to show, or `nil` where there is none.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no
    ///   source or the offset is outside it.
    public func hover(in path: String? = nil, at offset: Int, side: TypstCursorSide = .before) throws -> TypstHover? {
        try query(.init(kind: "tooltip", path: path ?? main, offset: offset, side: side))
    }

    /// The hover text for the item at a cursor.
    /// - Parameters:
    ///   - path: The source file; `nil` is the entry point.
    ///   - offset: The cursor's UTF-8 offset in that source.
    ///   - side: Which side of the cursor the item is on.
    /// - Returns: The text or code to show, or `nil` where there is none.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no
    ///   source or the offset is outside it.
    @available(*, deprecated, renamed: "hover(in:at:side:)")
    public func tooltip(in path: String? = nil, at offset: Int, side: TypstCursorSide = .before) throws -> TypstHover? {
        try hover(in: path, at: offset, side: side)
    }

    /// Where the item at a cursor is defined.
    /// - Parameters:
    ///   - path: The source file; `nil` is the entry point.
    ///   - offset: The cursor's UTF-8 offset in that source.
    ///   - side: Which side of the cursor the item is on.
    /// - Returns: The definition's location, or `nil` where there is none.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no
    ///   source or the offset is outside it.
    public func definition(in path: String? = nil, at offset: Int, side: TypstCursorSide = .before) throws -> TypstDefinition? {
        try query(.init(kind: "definition", path: path ?? main, offset: offset, side: side))
    }

    /// The source location, link or document position behind a click in the
    /// last laid-out document. Coordinates are in points from the page's top left.
    /// - Parameters:
    ///   - page: The one-based page number.
    ///   - x: The distance from the left page edge, in points.
    ///   - y: The distance from the top page edge, in points.
    /// - Returns: Where the click leads, or `nil` if nothing is there or
    ///   nothing was laid out yet.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the bridge rejects the query.
    public func jump(page: Int, x: Double, y: Double) throws -> TypstJump? {
        try query(.init(kind: "jumpFromClick", page: page, x: x, y: y))
    }

    /// Where the text at a cursor appears in the last laid-out document,
    /// for scrolling the preview to the cursor; ``jump(page:x:y:)`` goes the
    /// other way.
    /// - Parameters:
    ///   - path: The source file; `nil` is the entry point.
    ///   - offset: The cursor's UTF-8 offset in that source.
    /// - Returns: The positions in document order; empty before the first
    ///   compile or if the text isn't laid out.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no
    ///   source or the offset is outside it.
    public func previewPositions(in path: String? = nil, at offset: Int) throws -> [TypstDocumentPosition] {
        try query(.init(kind: "jumpFromCursor", path: path ?? main, offset: offset)) ?? []
    }

    /// Where the text at a cursor appears in the last laid-out document.
    /// - Parameters:
    ///   - path: The source file; `nil` is the entry point.
    ///   - offset: The cursor's UTF-8 offset in that source.
    /// - Returns: The positions in document order; empty before the first
    ///   compile or if the text isn't laid out.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no
    ///   source or the offset is outside it.
    @available(*, deprecated, renamed: "previewPositions(in:at:)")
    public func documentPositions(in path: String? = nil, at offset: Int) throws -> [TypstDocumentPosition] {
        try previewPositions(in: path, at: offset)
    }

    /// Syntax highlighting from Typst's own parser.
    /// - Parameter path: The source file; `nil` is the entry point.
    /// - Returns: The tokens in source order.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no source.
    public func semanticTokens(in path: String? = nil) throws -> [TypstSemanticToken] {
        try query(.init(kind: "semanticTokens", path: path ?? main)) ?? []
    }

    /// The markup headings of a source (`= Title`), in order, for an
    /// outline or a table of contents.
    ///
    /// The headings come from the parser alone, so they are available before
    /// the first compile and while the source has errors. Headings that code
    /// creates, such as `#heading[...]` or headings from show rules, are not
    /// included.
    /// - Parameter path: The source file; `nil` is the entry point.
    /// - Returns: The headings in source order.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the path names no source.
    public func outline(in path: String? = nil) throws -> [TypstHeading] {
        try query(.init(kind: "outline", path: path ?? main)) ?? []
    }

    /// The entry point as an HTML page, with Typst's HTML export.
    ///
    /// Typst marks HTML export as experimental: it is incomplete and may
    /// change with any Typst release. Equations become MathML; the `html`
    /// module (`#html.elem("aside")[...]`) is available, as with
    /// `typst compile --features html`, but only for this export, so the
    /// paged preview is unaffected.
    ///
    /// The export compiles the session's current sources for the HTML
    /// target, independently of ``compile(options:export:)``.
    /// - Parameter pretty: Whether to indent the HTML for reading.
    /// - Returns: The page and the warnings of the HTML compile.
    /// - Throws: A ``TypstError`` with code ``TypstError/Code/compilationFailed``
    ///   and the diagnostics, and any ``TypstError/missingPackages``, when
    ///   the document doesn't compile for HTML.
    public func html(pretty: Bool = false) throws -> TypstHTMLDocument {
        var request = QueryRequest(kind: "html")
        request.pretty = pretty
        guard let reply: HTMLReply = try query(request) else {
            throw TypstError(.bridgeError, message: "The HTML export returned nothing")
        }
        guard let html = reply.html else {
            throw TypstError(.compilationFailed, diagnostics: reply.diagnostics, missingPackages: reply.missingPackages)
        }
        return TypstHTMLDocument(html: html, warnings: reply.diagnostics, missingPackages: reply.missingPackages)
    }

    /// One-click fixes for a diagnostic of the last compile, such as the
    /// closest function name for a misspelled one, the closest installed font
    /// or label, a missing unit or a missing `context`.
    ///
    /// The fixes are computed from the session's current sources. When the
    /// text at the diagnostic has changed since the compile that reported it,
    /// the result is empty rather than a fix for text that is gone. Fixes
    /// that need the document, such as label suggestions, use the last
    /// successfully laid-out document.
    /// - Parameter diagnostic: A diagnostic from ``compile(options:export:)``
    ///   or another compile of this session. Diagnostics without a range get no fixes.
    /// - Returns: The fixes, at most one of them ``TypstFix/isPreferred``.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the bridge rejects the query.
    public func fixes(for diagnostic: TypstDiagnostic) throws -> [TypstFix] {
        guard let range = diagnostic.range else { return [] }
        let request = FixQueryRequest(
            path: range.path, start: range.start, end: range.end,
            message: diagnostic.message, hints: diagnostic.hints.map(\.message)
        )
        return try perform(request) ?? []
    }

    /// The labels of the last laid-out document, in order and without
    /// duplicates, followed by the keys of its bibliographies, as `@`
    /// reference completions offer them.
    ///
    /// Empty before the first compile; compile with `export: false` to
    /// lay out without exporting.
    /// - Returns: The labels, then the bibliography keys.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the bridge rejects the query.
    public func labels() throws -> [TypstLabel] {
        try query(.init(kind: "labels")) ?? []
    }

    // MARK: SVG export

    /// One page of the last laid-out document as an SVG image, or `nil`
    /// before the first compile.
    /// - Parameters:
    ///   - page: The one-based page number.
    ///   - renderBleed: Whether the image includes the page's bleed area.
    /// - Returns: The SVG document, or `nil` before the first compile.
    /// - Throws: A ``TypstError`` if the page doesn't exist.
    public func svg(page: Int, renderBleed: Bool = false) throws -> String? {
        try query(.init(kind: "svg", page: page, renderBleed: renderBleed))
    }

    /// Every page of the last laid-out document as a separate SVG image,
    /// or none before the first compile.
    /// - Parameter renderBleed: Whether the images include the pages' bleed area.
    /// - Returns: One SVG document per page, in page order.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the bridge rejects the query.
    public func svgPages(renderBleed: Bool = false) throws -> [String] {
        try query(.init(kind: "svg", renderBleed: renderBleed)) ?? []
    }

    /// All pages of the last laid-out document below each other in one SVG
    /// image, or `nil` before the first compile.
    /// - Parameters:
    ///   - gap: Points between two pages, at least 0.
    ///   - renderBleed: Whether the image includes the pages' bleed area.
    /// - Returns: The SVG document, or `nil` before the first compile.
    /// - Throws: ``TypstError/Code/invalidRequest`` if the gap is negative.
    public func mergedSVG(gap: Double = 0, renderBleed: Bool = false) throws -> String? {
        try query(.init(kind: "svg", merged: true, gap: gap, renderBleed: renderBleed))
    }

    private func query<T: Decodable>(_ request: QueryRequest) throws -> T? {
        try perform(request)
    }

    private func perform<T: Decodable>(_ request: some Encodable) throws -> T? {
        let json = try TypstCompiler.encode(request)
        let handle = json.withUnsafeBytes { json in
            swift_typst_session_query(self.handle, json.bindMemory(to: UInt8.self).baseAddress, json.count)
        }
        let (reply, _) = try TypstCompiler.metadata(handle, as: QueryReply<T>.self)
        guard reply.status == "ok" else { throw TypstError(.invalidRequest, message: reply.message) }
        return reply.result
    }
}

extension TypstSession {
    /// One change to a session's files or packages, for ``TypstSession/apply(_:)``.
    public struct Update: Sendable {
        private enum Change: Sendable {
            case source(String, path: String)
            case file(TypstFile, path: String)
            case removeFile(path: String)
            case package(TypstPackage)
            case removePackage(TypstPackageSpec)
        }
        private let change: Change

        /// Replaces a source file's text, or adds the source.
        /// - Parameters:
        ///   - text: The new UTF-8 source text.
        ///   - path: The project-relative path of the source.
        /// - Returns: The update.
        public static func setSource(_ text: String, at path: String) -> Self { .init(change: .source(text, path: path)) }

        /// Adds or replaces a file, such as an image.
        /// - Parameters:
        ///   - file: The file's contents.
        ///   - path: The project-relative path of the file.
        /// - Returns: The update.
        public static func setFile(_ file: TypstFile, at path: String) -> Self { .init(change: .file(file, path: path)) }

        /// Removes a file other than the entry point.
        /// - Parameter path: The project-relative path of the file.
        /// - Returns: The update.
        public static func removeFile(at path: String) -> Self { .init(change: .removeFile(path: path)) }

        /// Adds a package, or replaces all files of a package with the same spec.
        /// - Parameter package: The package and its files.
        /// - Returns: The update.
        public static func setPackage(_ package: TypstPackage) -> Self { .init(change: .package(package)) }

        /// Removes all files of a loaded package.
        /// - Parameter spec: The package to remove.
        /// - Returns: The update.
        public static func removePackage(_ spec: TypstPackageSpec) -> Self { .init(change: .removePackage(spec)) }

        fileprivate func request(_ blob: inout Data) -> UpdateRequest {
            switch change {
            case .source(let text, let path):
                return UpdateRequest(kind: "setSource", path: path, text: text)
            case .file(let file, let path):
                let data = file.data
                defer { blob.append(data) }
                return UpdateRequest(kind: "setFile", path: path, offset: blob.count, length: data.count)
            case .removeFile(let path):
                return UpdateRequest(kind: "removeFile", path: path)
            case .package(let package):
                var files: [PackageFileRange] = []
                for (path, file) in package.files.sorted(by: { $0.key < $1.key }) {
                    let data = file.data
                    files.append(.init(path: path, offset: blob.count, length: data.count))
                    blob.append(data)
                }
                var request = UpdateRequest(kind: "setPackage")
                request.spec = package.name
                request.files = files
                return request
            case .removePackage(let spec):
                var request = UpdateRequest(kind: "removePackage")
                request.spec = spec.description
                return request
            }
        }
    }
}

/// A document exported as HTML by ``TypstSession/html(pretty:)``.
public struct TypstHTMLDocument: Sendable, Equatable {
    /// The page, starting with `<!DOCTYPE html>`.
    public let html: String
    /// Warnings of the HTML compile, such as elements HTML export ignores.
    public let warnings: [TypstDiagnostic]
    /// Packages the document imports that were not supplied; empty when the
    /// export succeeded with every package.
    public let missingPackages: [TypstPackageSpec]
}

private struct HTMLReply: Decodable {
    let html: String?
    let diagnostics: [TypstDiagnostic]
    let missingPackages: [TypstPackageSpec]
}

/// Which character a cursor between two characters refers to.
public enum TypstCursorSide: String, Sendable, Codable {
    /// The character before the cursor, as for a caret after a word.
    case before
    /// The character after the cursor, as for a mouse over a glyph.
    case after
}

/// Completions offered at a cursor.
public struct TypstCompletions: Sendable, Equatable, Decodable {
    /// The UTF-8 offset where the text to replace starts; it ends at the cursor.
    public let from: Int
    /// The candidates, in the engine's order.
    public let completions: [TypstCompletion]
    /// The cursor the completions were asked for.
    public internal(set) var cursor: Int = 0

    /// The UTF-8 range a chosen completion replaces, from ``from`` to the cursor.
    public var replacementRange: Range<Int> { from..<max(from, cursor) }

    private enum CodingKeys: String, CodingKey { case from, completions }
}

/// One completion candidate.
public struct TypstCompletion: Sendable, Equatable, Decodable {
    /// What a completion inserts.
    public enum Kind: String, Sendable, Decodable {
        /// A syntactic construct, such as a keyword or a snippet.
        case syntax
        /// A function.
        case function
        /// A type.
        case type
        /// A named argument of a function.
        case parameter
        /// A constant or variable.
        case constant
        /// A file path.
        case path
        /// A package import.
        case package
        /// A label or bibliography key.
        case label
        /// A font family name.
        case font
        /// A symbol, such as `arrow.r`.
        case symbol
    }
    /// The kind of item.
    public let kind: Kind
    /// The text shown in the list.
    public let label: String
    /// The text to insert, possibly with snippet placeholders such as
    /// `${body}`; `nil` inserts ``label``.
    public let apply: String?
    /// A short description, at most one sentence.
    public let detail: String?
    /// The character for ``Kind/symbol`` completions.
    public let symbol: String?
}

/// The deprecated name of ``TypstHover``.
@available(*, deprecated, renamed: "TypstHover")
public typealias TypstTooltip = TypstHover

/// The hover text for an item, as ``TypstSession/hover(in:at:side:)`` reports it.
public enum TypstHover: Sendable, Equatable, Decodable {
    /// Plain text, such as documentation.
    case text(String)
    /// A Typst value or signature, shown as code.
    case code(String)

    private enum CodingKeys: String, CodingKey { case kind, value }

    /// Decodes a hover text from the bridge's JSON representation.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let value = try container.decode(String.self, forKey: .value)
        self = try container.decode(String.self, forKey: .kind) == "code" ? .code(value) : .text(value)
    }
}

/// Where an item is defined.
public enum TypstDefinition: Sendable, Equatable, Decodable {
    /// A UTF-8 range in a project or package file.
    case source(TypstSourceRange)
    /// A whole file, such as an imported module.
    case file(path: String)
    /// A built-in item of the standard library, such as `strong`.
    case standardLibrary(name: String)

    private enum CodingKeys: String, CodingKey { case kind, path, start, end, name }

    /// Decodes a definition from the bridge's JSON representation.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "span": self = .source(try TypstSourceRange(from: decoder))
        case "file": self = .file(path: try container.decode(String.self, forKey: .path))
        default: self = .standardLibrary(name: try container.decode(String.self, forKey: .name))
        }
    }
}

/// A point in the laid-out document.
public struct TypstDocumentPosition: Sendable, Hashable, Decodable {
    /// The one-based page number.
    public let page: Int
    /// Points from the page's left edge.
    public let x: Double
    /// Points from the page's top edge.
    public let y: Double

    /// Creates a position.
    /// - Parameters:
    ///   - page: The one-based page number.
    ///   - x: Points from the page's left edge.
    ///   - y: Points from the page's top edge.
    public init(page: Int, x: Double, y: Double) {
        self.page = page
        self.x = x
        self.y = y
    }
}

/// The destination of a click in the document.
public enum TypstJump: Sendable, Equatable, Decodable {
    /// A UTF-8 offset in a source file.
    case source(path: String, offset: Int)
    /// An external link.
    case url(String)
    /// Another place in the document, such as a heading an outline entry links to.
    case position(TypstDocumentPosition)

    private enum CodingKeys: String, CodingKey { case kind, path, offset, url }

    /// Decodes a jump from the bridge's JSON representation.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "file": self = .source(path: try container.decode(String.self, forKey: .path), offset: try container.decode(Int.self, forKey: .offset))
        case "url": self = .url(try container.decode(String.self, forKey: .url))
        default: self = .position(try TypstDocumentPosition(from: decoder))
        }
    }
}

/// A highlighted UTF-8 range, classified by Typst's parser.
public struct TypstSemanticToken: Sendable, Equatable, Decodable {
    /// The start offset.
    public let start: Int
    /// The end offset.
    public let end: Int
    /// The class, using the names of Typst's HTML highlighter without the
    /// `typ-` prefix: `comment`, `punct`, `escape`, `strong`, `emph`, `link`,
    /// `raw`, `label`, `ref`, `heading`, `marker`, `term`, `math-delim`,
    /// `math-op`, `key`, `op`, `num`, `str`, `func`, `pol` or `error`.
    public let tag: String

    /// The token's UTF-8 range, `start..<end`.
    public var range: Range<Int> { start..<end }
}

/// A markup heading of a source, as ``TypstSession/outline(in:)`` reports it.
/// Offsets are UTF-8 offsets into the source.
public struct TypstHeading: Sendable, Equatable, Decodable {
    /// The level: 1 for `=`, 2 for `==` and so on.
    public let level: Int
    /// The heading's text without markup, with whitespace collapsed.
    public let title: String
    /// Where the heading starts, at its marker.
    public let start: Int
    /// Where the heading ends, after its text or its label.
    public let end: Int
    /// Where the heading's text starts, after the marker.
    public let titleStart: Int
    /// Where the heading's text ends, before the label.
    public let titleEnd: Int
    /// The label right after the heading (`= Intro <intro>`), without the
    /// angle brackets.
    public let label: String?

    /// The heading's UTF-8 range, `start..<end`.
    public var range: Range<Int> { start..<end }
    /// The UTF-8 range of the heading's text, `titleStart..<titleEnd`.
    public var titleRange: Range<Int> { titleStart..<titleEnd }
}

/// A label of a laid-out document or a bibliography key, as
/// ``TypstSession/labels()`` reports it.
public struct TypstLabel: Sendable, Equatable, Hashable, Decodable {
    /// The label without angle brackets, as `@name` refers to it.
    public let name: String
    /// What the label is attached to, as plain text: a figure's caption,
    /// a heading's text and so on.
    public let detail: String?
    /// Whether this is a bibliography key rather than a label in the document.
    public let bibliography: Bool

    /// Creates a label description.
    /// - Parameters:
    ///   - name: The label or bibliography key, without angle brackets.
    ///   - detail: A short description, such as the labelled element's text.
    ///   - bibliography: Whether this is a bibliography key.
    public init(name: String, detail: String? = nil, bibliography: Bool = false) {
        self.name = name
        self.detail = detail
        self.bibliography = bibliography
    }
}

private struct UpdateRequest: Encodable {
    let kind: String
    var path: String?
    var text: String?
    var offset: Int?
    var length: Int?
    var unixSeconds: Int64?
    var localOffsetSeconds: Int?
    var spec: String?
    var files: [PackageFileRange]?
    var entries: [PackageIndexEntryRequest]?

    init(kind: String, path: String? = nil, text: String? = nil, offset: Int? = nil, length: Int? = nil) {
        self.kind = kind
        self.path = path
        self.text = text
        self.offset = offset
        self.length = length
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encodeIfPresent(path, forKey: .path)
        try container.encodeIfPresent(text, forKey: .text)
        try container.encodeIfPresent(offset, forKey: .offset)
        try container.encodeIfPresent(length, forKey: .length)
        try container.encodeIfPresent(spec, forKey: .spec)
        try container.encodeIfPresent(files, forKey: .files)
        try container.encodeIfPresent(entries, forKey: .entries)
        if kind == "setClock" {
            // `null` means no clock, so it must be encoded explicitly.
            try container.encode(unixSeconds, forKey: .unixSeconds)
            try container.encode(localOffsetSeconds ?? 0, forKey: .localOffsetSeconds)
        }
    }

    private enum CodingKeys: String, CodingKey { case kind, path, text, offset, length, unixSeconds, localOffsetSeconds, spec, files, entries }
}

private struct PackageFileRange: Encodable { let path: String; let offset: Int; let length: Int }
private struct PackageIndexEntryRequest: Encodable { let spec: String; let description: String? }

private struct UpdateReply: Decodable {
    struct Edit: Decodable { let path: String; let start: Int; let end: Int }
    let status: String
    let message: String?
    let edits: [Edit]

    private enum CodingKeys: String, CodingKey { case status, message, edits }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decode(String.self, forKey: .status)
        message = try container.decodeIfPresent(String.self, forKey: .message)
        edits = try container.decodeIfPresent([Edit].self, forKey: .edits) ?? []
    }
}

private struct CompileRequest: Encodable {
    struct Clock: Encodable {
        let unixSeconds: Int64?
        let localOffsetSeconds: Int

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(unixSeconds, forKey: .unixSeconds)
            try container.encode(localOffsetSeconds, forKey: .localOffsetSeconds)
        }

        private enum CodingKeys: String, CodingKey { case unixSeconds, localOffsetSeconds }
    }
    let pdf: PDFRequest
    let export: Bool
    let cacheRetention: Int?
    let labels: [String]
    let clock: Clock
}

private struct FixQueryRequest: Encodable {
    var kind = "fixes"
    let path: String
    let start: Int
    let end: Int
    let message: String
    let hints: [String]
}

private struct QueryRequest: Encodable {
    let kind: String
    var path: String?
    var offset: Int?
    var explicit: Bool?
    var side: TypstCursorSide?
    var page: Int?
    var x: Double?
    var y: Double?
    var pretty: Bool?
    var merged: Bool?
    var gap: Double?
    var renderBleed: Bool?

    init(kind: String, path: String? = nil, offset: Int? = nil, explicit: Bool? = nil, side: TypstCursorSide? = nil,
         page: Int? = nil, x: Double? = nil, y: Double? = nil,
         merged: Bool? = nil, gap: Double? = nil, renderBleed: Bool? = nil) {
        self.merged = merged
        self.gap = gap
        self.renderBleed = renderBleed
        self.kind = kind
        self.path = path
        self.offset = offset
        self.explicit = explicit
        self.side = side
        self.page = page
        self.x = x
        self.y = y
    }
}

private struct QueryReply<T: Decodable>: Decodable {
    let status: String
    let message: String?
    let result: T?
}
