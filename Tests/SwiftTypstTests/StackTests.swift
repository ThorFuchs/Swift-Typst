// WASI has no threads, and its host sets the stack size.
#if !os(WASI)
import Foundation
import Testing
@testable import SwiftTypst

/// Runs `body` on a thread with the stack size of Swift concurrency and GCD
/// threads on Apple platforms. An overflow ends the test process.
private func onSmallStack<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { continuation in
        let thread = Thread { continuation.resume(with: Result(catching: body)) }
        thread.stackSize = 512 << 10
        thread.start()
    }
}

// Each source overflowed a 512 KiB stack up to 1.8.0.
private let nestedSVG = """
    #let s = "<svg xmlns='http://www.w3.org/2000/svg' width='9' height='9'>" + "<g>" * 900 + "</g>" * 900 + "</svg>"
    #image(bytes(s))
    """
private let nestedContent = "#let a = [x]\n#for _ in range(3000) { a = [#a y] }\n#a"

@Test(arguments: [nestedSVG, nestedContent])
func compilerHandlesDeepNestingOnASmallStack(source: String) async throws {
    let pages = try await onSmallStack { try TypstCompiler().compile(source).pageCount }
    #expect(pages >= 1)
}

@Test(arguments: [nestedSVG, nestedContent])
func sessionHandlesDeepNestingOnASmallStack(source: String) async throws {
    let pages = try await onSmallStack {
        let session = try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(source)]), clock: .unavailable)
        _ = try session.semanticTokens()
        return try session.compile().pageCount
    }
    #expect(pages >= 1)
}
#endif
