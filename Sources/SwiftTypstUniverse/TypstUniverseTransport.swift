import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An HTTP response as the Universe client needs it.
public struct TypstHTTPResponse: Sendable {
    /// The HTTP status code.
    public var status: Int
    /// The body.
    public var data: Data
    /// The `ETag` header, if any.
    public var etag: String?

    /// Creates a response.
    /// - Parameters:
    ///   - status: The HTTP status code.
    ///   - data: The body.
    ///   - etag: The `ETag` header, if any.
    public init(status: Int, data: Data, etag: String? = nil) {
        self.status = status
        self.data = data
        self.etag = etag
    }
}

/// Performs HTTP GET requests for ``TypstUniverse``.
///
/// The default is ``URLSessionTransport``. Tests and platforms without
/// `URLSession` (WASI) provide their own.
public protocol TypstUniverseTransport: Sendable {
    /// Fetches a URL.
    /// - Parameters:
    ///   - url: The URL to fetch.
    ///   - ifNoneMatch: An `ETag` to send as `If-None-Match`, so the server
    ///     can answer 304 Not Modified.
    ///   - maximumBytes: The largest body to accept. Throw
    ///     ``TypstUniverseError/tooLarge(_:)`` for a larger one.
    /// - Returns: The response for any HTTP status.
    /// - Throws: For transport failures such as a missing network or a timeout.
    func get(_ url: URL, ifNoneMatch: String?, maximumBytes: Int) async throws -> TypstHTTPResponse
}

#if !os(WASI)
/// A ``TypstUniverseTransport`` backed by `URLSession`. On Linux this uses
/// `FoundationNetworking`.
public struct URLSessionTransport: TypstUniverseTransport {
    private let session: URLSession
    private let timeout: TimeInterval

    /// Creates a transport.
    /// - Parameters:
    ///   - session: The session to use; the shared one by default.
    ///   - timeout: The request timeout in seconds.
    public init(session: URLSession = .shared, timeout: TimeInterval = 15) {
        self.session = session
        self.timeout = timeout
    }

    /// Fetches a URL with `GET`.
    /// - Parameters:
    ///   - url: The URL to fetch.
    ///   - ifNoneMatch: An `ETag` to send as `If-None-Match`.
    ///   - maximumBytes: The largest body to accept.
    /// - Returns: The response for any HTTP status.
    /// - Throws: `URLSession`'s error for transport failures,
    ///   ``TypstUniverseError/network(_:)`` for a response that isn't HTTP,
    ///   ``TypstUniverseError/tooLarge(_:)`` for a larger body.
    public func get(_ url: URL, ifNoneMatch: String?, maximumBytes: Int) async throws -> TypstHTTPResponse {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        if let ifNoneMatch { request.setValue(ifNoneMatch, forHTTPHeaderField: "If-None-Match") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TypstUniverseError.network("Response is not HTTP")
        }
        if http.expectedContentLength > Int64(maximumBytes) || data.count > maximumBytes {
            throw TypstUniverseError.tooLarge("Response from \(url.absoluteString) exceeds \(maximumBytes) bytes")
        }
        return TypstHTTPResponse(status: http.statusCode, data: data, etag: http.value(forHTTPHeaderField: "ETag"))
    }
}
#endif

/// Why a package could not be provided.
public enum TypstUniverseError: Error, Sendable, Equatable, CustomStringConvertible {
    /// The registry has no such package.
    case notFound(TypstPackageSpec)
    /// The package exists, but not in this version.
    case versionNotFound(TypstPackageSpec, latest: TypstPackageVersion)
    /// The package is not cached and the policy or the network rules out a download.
    case offline(TypstPackageSpec)
    /// A transport failure or an unexpected HTTP status.
    case network(String)
    /// A download or archive exceeds its limit.
    case tooLarge(String)
    /// The archive or its manifest was rejected.
    case invalidArchive(TypstPackageArchive.Error)
    /// The archive differs from the one recorded in the lock.
    case checksumMismatch(TypstPackageSpec, expected: String, actual: String)
    /// The package needs a newer Typst than this engine.
    case incompatibleCompiler(TypstPackageSpec, String)
    /// The namespace can't be fetched; only `@preview` comes from Universe.
    case unsupportedNamespace(TypstPackageSpec)
    /// The package cache could not be read or written.
    case cache(String)
    /// The package has no `[template]` section, or its template files are missing.
    case notATemplate(TypstPackageSpec)

    /// A readable summary.
    public var description: String {
        switch self {
        case .notFound(let spec): "Package \(spec) was not found"
        case .versionNotFound(let spec, let latest): "Package \(spec) was not found; the newest version is \(latest)"
        case .offline(let spec): "Package \(spec) is not cached and can't be downloaded now"
        case .network(let message): "Network error: \(message)"
        case .tooLarge(let message): message
        case .invalidArchive(let error): "Invalid package archive: \(error.message)"
        case .checksumMismatch(let spec, let expected, let actual): "Package \(spec) changed: expected SHA-256 \(expected), got \(actual)"
        case .incompatibleCompiler(_, let message): message
        case .unsupportedNamespace(let spec): "Packages in @\(spec.namespace) can't be downloaded"
        case .cache(let message): "Package cache error: \(message)"
        case .notATemplate(let spec): "Package \(spec) is not a template"
        }
    }
}
