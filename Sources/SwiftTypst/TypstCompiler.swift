internal import CTypstBridge
import Foundation

/// Compiles in-memory Typst projects to PDF using the embedded Typst engine.
///
/// Calls are synchronous and may take substantial time. Schedule work away
/// from the main actor when compiling from an interactive application.
public struct TypstCompiler: Sendable {
    /// The pinned upstream Typst release.
    public static let engineVersion = "0.15.1"

    /// Creates a compiler for independent synchronous compile calls.
    public init() {}

    /// Compiles a single UTF-8 source using bundled fonts.
    ///
    /// Deprecated: `compile(_:options:)` returns the same and the label positions.
    /// - Parameters:
    ///   - source: The Typst source text.
    ///   - options: Input, clock, PDF, and resource settings.
    /// - Returns: The exported PDF, page counts, and warnings.
    /// - Throws: A ``TypstError`` if compilation or export fails.
    @available(*, deprecated, renamed: "compile(_:options:)")
    public func compilePDF(
        _ source: String,
        options: TypstCompileOptions = .init()
    ) throws -> TypstPDFResult {
        let result = try compile(Self.project(source), options: options)
        return TypstPDFResult(
            pdf: result.pdf,
            pageCount: result.pageCount,
            documentPageCount: result.documentPageCount,
            warnings: result.warnings
        )
    }

    /// Compiles a snapshot with explicitly supplied files, packages, and fonts.
    ///
    /// Deprecated: `compile(_:options:)` returns the same and the label positions.
    /// - Parameters:
    ///   - project: The entry point and its in-memory resources.
    ///   - options: Input, clock, PDF, and resource settings.
    /// - Returns: The exported PDF, page counts, and warnings.
    /// - Throws: A ``TypstError`` if compilation or export fails.
    @available(*, deprecated, renamed: "compile(_:options:)")
    public func compilePDF(
        _ project: TypstProject,
        options: TypstCompileOptions = .init()
    ) throws -> TypstPDFResult {
        let result = try compile(project, options: options)
        return TypstPDFResult(
            pdf: result.pdf,
            pageCount: result.pageCount,
            documentPageCount: result.documentPageCount,
            warnings: result.warnings
        )
    }

    /// Compiles a single UTF-8 source and locates the requested labels.
    /// - Parameters:
    ///   - source: The Typst source text.
    ///   - options: Input, clock, PDF, resource, cache, label and cancellation settings.
    /// - Returns: The exported PDF, page counts, warnings, and label positions.
    /// - Throws: A ``TypstError`` if compilation or export fails or is cancelled.
    public func compile(
        _ source: String,
        options: TypstCompileOptions = .init()
    ) throws -> TypstCompileResult {
        try compile(Self.project(source), options: options)
    }

    /// Compiles a snapshot and locates the elements carrying
    /// ``TypstCompileOptions/labels``.
    ///
    /// ```swift
    /// // Per Markdown block: #metadata((id: "b1", start: 0, end: 42)) <vm-src>
    /// let result = try compiler.compile(project, options: .init(labels: ["vm-src"]))
    /// for position in result.positions {
    ///     let block = try position.decodeValue(as: SourceBlock.self)
    ///     print(block.id, position.page, position.x, position.y)
    /// }
    /// ```
    /// - Parameters:
    ///   - project: The entry point and its in-memory resources.
    ///   - options: Input, clock, PDF, resource, cache, label and cancellation settings.
    /// - Returns: The exported PDF, page counts, warnings, and label positions.
    /// - Throws: A ``TypstError`` if compilation or export fails or is cancelled.
    public func compile(
        _ project: TypstProject,
        options: TypstCompileOptions = .init()
    ) throws -> TypstCompileResult {
        let request = try Self.encodeRequest(project, options: options)
        var blob = request.blob
        // Rust requires non-null pointers even for empty buffers.
        let blobLength = blob.count
        if blob.isEmpty { blob.append(0) }
        let encoded = request.json
        let fontStorage = project.fontSet?.storage
        let token = options.cancellation
        let handle = withExtendedLifetime((fontStorage, token)) {
            encoded.withUnsafeBytes { requestBytes in
                blob.withUnsafeBytes { blobBytes in
                    swift_typst_compile_with(
                        requestBytes.bindMemory(to: UInt8.self).baseAddress, encoded.count,
                        blobBytes.bindMemory(to: UInt8.self).baseAddress, blobLength,
                        fontStorage?.handle, token?.handle
                    )
                }
            }
        }
        return try Self.compileResult(handle, limits: options.limits)
    }

    /// Validates options and lays a project out as bridge request JSON plus
    /// one contiguous byte blob.
    static func encodeRequest(_ project: TypstProject, options: TypstCompileOptions) throws -> (json: Data, blob: Data, inputs: [String: String]) {
        guard (options.limits.maximumResourceBytes ?? 0) >= 0,
              (options.limits.maximumPDFBytes ?? 0) >= 0 else {
            throw TypstError(.invalidRequest, message: "Resource limits must be nonnegative")
        }
        guard (options.cacheRetention ?? 0) >= 0 else {
            throw TypstError(.invalidRequest, message: "Cache retention must be nonnegative")
        }
        if options.pdf.identifier?.isEmpty == true {
            throw TypstError(.invalidRequest, message: "PDF identifier must not be empty")
        }
        let inputs = try project.inputs.merging(options.inputs) { projectValue, optionValue in
            guard projectValue == optionValue else {
                throw TypstError(.invalidRequest, message: "TypstProject.inputs and TypstCompileOptions.inputs give one key different values")
            }
            return projectValue
        }
        var blob = Data()
        var resourceBytes = 0
        func checkResourceSize(_ size: Int) throws {
            let (total, overflow) = resourceBytes.addingReportingOverflow(size)
            guard !overflow, options.limits.maximumResourceBytes.map({ total <= $0 }) ?? true else {
                throw TypstError(.resourceLimitExceeded, message: "File and font bytes exceed the configured limit")
            }
            resourceBytes = total
        }
        var files: [FileEntry] = []
        for (path, file) in project.files.sorted(by: { $0.key < $1.key }) {
            let data = file.data
            try checkResourceSize(data.count)
            files.append(.init(path: path, package: nil, offset: blob.count, length: data.count))
            blob.append(data)
        }
        for package in project.packages {
            for (path, file) in package.files.sorted(by: { $0.key < $1.key }) {
                let data = file.data
                try checkResourceSize(data.count)
                files.append(.init(path: path, package: package.name, offset: blob.count, length: data.count))
                blob.append(data)
            }
        }
        var fonts: [BufferRange] = []
        for data in project.fonts {
            try checkResourceSize(data.count)
            fonts.append(.init(offset: blob.count, length: data.count))
            blob.append(data)
        }
        // A font set is passed by handle; its bytes are not copied per call.
        if let fontSet = project.fontSet { try checkResourceSize(fontSet.byteCount) }
        let (clock, offset) = try Self.clock(options.clock)
        let request = Request(
            main: project.main,
            files: files,
            fonts: fonts,
            bundledFonts: project.useBundledFonts,
            inputs: inputs,
            clockUnixSeconds: clock,
            localOffsetSeconds: offset,
            pdf: try Self.pdf(options.pdf),
            cacheRetention: options.cacheRetention,
            labels: options.labels
        )
        return (try Self.encode(request), blob, inputs)
    }

    static func pdf(_ options: TypstPDFOptions) throws -> PDFRequest {
        PDFRequest(
            standards: options.standards.map(\.rawValue),
            tagged: options.tagged,
            pageRanges: options.pages,
            creationTimestamp: try options.creationDate.map(Self.seconds),
            creatorMode: options.creator.mode,
            creator: options.creator.name,
            ident: options.identifier
        )
    }

    static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        do {
            return try encoder.encode(value)
        } catch {
            throw TypstError(.bridgeError, message: "Failed to encode the bridge request: \(error)")
        }
    }

    /// Reads, frees and decodes a bridge result's JSON metadata.
    static func metadata<T: Decodable>(_ handle: OpaquePointer?, as type: T.Type) throws -> (T, Data) {
        guard let handle else { throw TypstError(.bridgeError, message: "Failed to create a bridge result") }
        defer { swift_typst_result_free(handle) }
        guard let metadataPointer = swift_typst_metadata_data(handle) else {
            throw TypstError(.bridgeError, message: "Bridge returned invalid metadata")
        }
        let metadataBytes = Data(bytes: metadataPointer, count: swift_typst_metadata_length(handle))
        let pdf = swift_typst_pdf_data(handle).map { Data(bytes: $0, count: swift_typst_pdf_length(handle)) } ?? Data()
        do {
            return (try JSONDecoder().decode(T.self, from: metadataBytes), pdf)
        } catch {
            throw TypstError(.bridgeError, message: "Failed to decode bridge metadata: \(error)")
        }
    }

    /// Converts a compile result handle, which this call frees.
    static func compileResult(_ handle: OpaquePointer?, limits: TypstResourceLimits) throws -> TypstCompileResult {
        if let handle, let maximum = limits.maximumPDFBytes, swift_typst_pdf_length(handle) > maximum {
            swift_typst_result_free(handle)
            throw TypstError(.resourceLimitExceeded, message: "PDF exceeds the configured limit")
        }
        let (metadata, pdf) = try Self.metadata(handle, as: Metadata.self)
        guard metadata.status == "ok" else {
            throw TypstError(
                .init(rawValue: metadata.status), message: metadata.message,
                diagnostics: metadata.diagnostics, missingPackages: metadata.missingPackages ?? []
            )
        }
        return TypstCompileResult(
            pdf: pdf,
            pageCount: metadata.pageCount,
            documentPageCount: metadata.documentPageCount,
            warnings: metadata.diagnostics,
            positions: metadata.positions ?? [],
            missingPackages: metadata.missingPackages ?? []
        )
    }

    private static func project(_ source: String) -> TypstProject {
        TypstProject(main: "main.typ", files: ["main.typ": .text(source)])
    }

    static func seconds(_ date: Date) throws -> Int64 {
        let value = date.timeIntervalSince1970.rounded(.down)
        guard value.isFinite, value >= Double(Int64.min), value < Double(Int64.max) else {
            throw TypstError(.invalidRequest, message: "Date is outside the supported timestamp range")
        }
        return Int64(value)
    }

    static func clock(_ clock: TypstClock) throws -> (Int64?, Int) {
        switch clock {
        case .system:
            let now = Date()
            return (try seconds(now), TimeZone.current.secondsFromGMT(for: now))
        case .fixed(let date, let offset):
            guard (-86_399...86_399).contains(offset) else {
                throw TypstError(.invalidRequest, message: "Local UTC offset must be less than 24 hours")
            }
            return (try seconds(date), offset)
        case .unavailable:
            return (nil, 0)
        }
    }
}

struct BufferRange: Encodable {
    let offset: Int
    let length: Int
}

struct FileEntry: Encodable {
    let path: String
    let package: String?
    let offset: Int
    let length: Int
}

struct PDFRequest: Encodable {
    let standards: [String]
    let tagged: Bool
    let pageRanges: [TypstPageRange]?
    let creationTimestamp: Int64?
    let creatorMode: String
    let creator: String?
    let ident: String?
}

private struct Request: Encodable {
    let main: String
    let files: [FileEntry]
    let fonts: [BufferRange]
    let bundledFonts: Bool
    let inputs: [String: String]
    let clockUnixSeconds: Int64?
    let localOffsetSeconds: Int
    let pdf: PDFRequest
    let cacheRetention: Int?
    let labels: [String]
}

private struct Metadata: Decodable {
    let status: String
    let message: String?
    let diagnostics: [TypstDiagnostic]
    let pageCount: Int
    let documentPageCount: Int
    let positions: [TypstLabelPosition]?
    let missingPackages: [TypstPackageSpec]?
}

private extension TypstPDFCreator {
    var mode: String {
        switch self {
        case .automatic: "auto"
        case .omitted: "none"
        case .custom: "custom"
        }
    }

    var name: String? {
        if case .custom(let name) = self { return name }
        return nil
    }
}
