import Foundation
import Testing
@testable import SwiftTypst

// Tests for the 1.8.0 additions and for the deprecated 1.7 names they replace.

private func makeSession(_ text: String, inputs: [String: String] = [:]) throws -> TypstSession {
    try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(text)], inputs: inputs), clock: .unavailable)
}

// MARK: TypstSourceMap

@Test func sourceMapConvertsBetweenUTF8AndUTF16() {
    // "ä" is 2 UTF-8 bytes and 1 UTF-16 unit; "😀" is 4 bytes and 2 units.
    let map = TypstSourceMap("aä😀b")
    #expect(map.utf8Count == 8)
    #expect(map.utf16Count == 5)
    #expect(map.utf16Offset(utf8: 0) == 0)
    #expect(map.utf16Offset(utf8: 1) == 1)
    #expect(map.utf16Offset(utf8: 3) == 2)
    #expect(map.utf16Offset(utf8: 7) == 4)
    #expect(map.utf16Offset(utf8: 8) == 5)
    #expect(map.utf8Offset(utf16: 2) == 3)
    #expect(map.utf8Offset(utf16: 4) == 7)
    #expect(map.utf16Range(utf8: 1..<7) == 1..<4)
    #expect(map.utf8Range(utf16: 1..<4) == 1..<7)
    // Offsets inside a character snap to its start.
    #expect(map.utf16Offset(utf8: 2) == 1)
    #expect(map.utf8Offset(utf16: 3) == 3)
}

@Test func sourceMapConvertsLinePositions() {
    let map = TypstSourceMap("ab\r\nä\nx\ry")
    #expect(map.lineCount == 4)
    #expect(map.position(utf8: 0) == (line: 0, column: 0))
    #expect(map.position(utf8: 4) == (line: 1, column: 0))
    #expect(map.position(utf8: 6) == (line: 1, column: 1))
    #expect(map.position(utf8: 8) == (line: 2, column: 1))
    #expect(map.position(utf8: 9) == (line: 3, column: 0))
    #expect(map.utf8Offset(line: 1, column: 1) == 6)
    #expect(map.utf8Offset(line: 3, column: 0) == 9)
    #expect(TypstSourceMap("") == TypstSourceMap(""))
    #expect(TypstSourceMap("").lineCount == 1)
}

@Test func sourceMapMatchesSessionOffsets() throws {
    let text = "= Grüße\n#let 😀x = 1"
    let session = try makeSession(text)
    let map = TypstSourceMap(text)
    let heading = try #require(try session.outline().first)
    let utf16 = map.utf16Range(utf8: heading.titleRange)
    #expect((text as NSString).substring(with: NSRange(location: utf16.lowerBound, length: utf16.count)) == "Grüße")
    let token = try #require(try session.semanticTokens().first)
    #expect(token.range == token.start..<token.end)
}

// MARK: Batch updates

@Test func applyChangesSeveralFilesAtOnce() throws {
    let session = try makeSession(#"#include "intro.typ""#)
    try session.setSource("Old", at: "intro.typ")
    try session.apply([
        .removeFile(at: "intro.typ"),
        .setSource("= Introduction", at: "chapters/intro.typ"),
        .setSource(#"#include "chapters/intro.typ""#, at: "main.typ"),
        .setFile(.bytes(Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"5\" height=\"5\"></svg>".utf8)), at: "image.svg"),
    ])
    #expect(try session.outline(in: "chapters/intro.typ").map(\.title) == ["Introduction"])
    _ = try session.compile()
}

@Test func applyIsAllOrNothing() throws {
    let session = try makeSession("= Kept")
    #expect(throws: TypstError.self) {
        try session.apply([
            .setSource("= Changed", at: "main.typ"),
            .setSource("x", at: "../escape.typ"),
        ])
    }
    #expect(try session.outline().map(\.title) == ["Kept"])
    try session.apply([])
}

@Test func applyAddsAndRemovesPackages() throws {
    let package = TypstPackage(name: "@local/hi:1.0.0", files: [
        "typst.toml": .text("[package]\nname = \"hi\"\nversion = \"1.0.0\"\nentrypoint = \"lib.typ\""),
        "lib.typ": .text("#let hi = [Hi]"),
    ])
    let session = try makeSession(#"#import "@local/hi:1.0.0": hi"# + "\n#hi")
    try session.apply([.setPackage(package)])
    _ = try session.compile()
    try session.apply([.removePackage(try TypstPackageSpec("@local/hi:1.0.0"))])
    #expect(throws: TypstError.self) { try session.compile() }
}

// MARK: Inputs in the project

@Test func projectInputsReachTypst() throws {
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text(#"#assert.eq(sys.inputs.mode, "draft")"#)],
                               inputs: ["mode": "draft"])
    _ = try TypstCompiler().compile(project, options: .init(clock: .unavailable))
    let session = try TypstSession(project, clock: .unavailable)
    #expect(session.inputs == ["mode": "draft"])
    _ = try session.compile()
}

@available(*, deprecated)
@Test func projectAndOptionInputsMerge() throws {
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text(#"""
    #assert.eq(sys.inputs.mode, "draft")
    #assert.eq(sys.inputs.customer, "Rhoe")
    """#)], inputs: ["mode": "draft"])
    _ = try TypstCompiler().compile(project, options: .init(inputs: ["customer": "Rhoe", "mode": "draft"]))
    let error = #expect(throws: TypstError.self) {
        try TypstCompiler().compile(project, options: .init(inputs: ["mode": "final"]))
    }
    #expect(error?.code == .invalidRequest)
    let session = try TypstSession(project, options: .init(inputs: ["customer": "Rhoe"]))
    #expect(session.inputs == ["mode": "draft", "customer": "Rhoe"])
}

// MARK: Value types

@Test func rangesAndPositionsAreExposedAsValues() throws {
    let range = TypstSourceRange(path: "main.typ", start: 2, end: 5)
    #expect(range.offsets == 2..<5)
    #expect(Set([range, range]).count == 1)
    let edit = TypstFix.Edit(path: "main.typ", start: 2, end: 5, text: "x")
    #expect(edit.range == range)

    let diagnostic = TypstDiagnostic(severity: .warning, message: "Check", range: range,
                                     hints: [TypstDiagnostic.Note(message: "Hint")])
    #expect(diagnostic.range == range)
    #expect(diagnostic.path == "main.typ" && diagnostic.start == 2 && diagnostic.end == 5)
    #expect(diagnostic.hints.first?.range == nil)
    #expect(Set([diagnostic]).contains(diagnostic))
    #expect(TypstDiagnostic(severity: .error, message: "No range").range == nil)

    let result = try TypstCompiler().compile("#metadata(1) <m>", options: .init(labels: ["m"]))
    let position = try #require(result.positions.first)
    #expect(position.position == TypstDocumentPosition(page: position.page, x: position.x, y: position.y))
}

@Test func hoverAndPreviewPositionsUseTheNewNames() throws {
    let text = "#let answer = 42\n#answer"
    let session = try makeSession(text)
    _ = try session.compile()
    let hover: TypstHover? = try session.hover(at: text.utf8.count - 2)
    #expect(hover == .code("42"))
}

// MARK: Deprecated 1.7 names keep working

@available(*, deprecated)
@Test func deprecatedNamesForwardToTheNewOnes() throws {
    let compiler = TypstCompiler()
    let old: TypstPDFResult = try compiler.compilePDF("= Old")
    let new = try compiler.compile("= Old")
    #expect(old.pageCount == new.pageCount)
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text("= Old")])
    #expect(try compiler.compilePDF(project).pageCount == 1)

    let text = "#let answer = 42\n#answer"
    let session = try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(text)]),
                                   options: .init(clock: .unavailable))
    _ = try session.compile()
    let tooltip: TypstTooltip? = try session.tooltip(at: text.utf8.count - 2)
    #expect(tooltip == (try session.hover(at: text.utf8.count - 2)))
    #expect(try session.documentPositions(at: 20) == (try session.previewPositions(at: 20)))
    #expect(try TypstFontSet(data: []) == (try TypstFontSet(fonts: [])))
}
