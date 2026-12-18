import Foundation
import Testing
@testable import SwiftTypst

private func session(_ text: String, inputs: [String: String] = [:]) throws -> TypstSession {
    try TypstSession(TypstProject(main: "main.typ", files: ["main.typ": .text(text)]),
                     options: .init(inputs: inputs, clock: .unavailable))
}

@Test func sessionCompilesIncrementalEdits() throws {
    let session = try session("Hello")
    let first = try session.compile()
    #expect(first.pdf.starts(with: Data("%PDF".utf8)))
    let changed = try session.setSource("Hello, world", at: "main.typ")
    #expect(changed.lowerBound <= 5 && changed.upperBound == 12)
    let layout = try session.compile(export: false)
    #expect(layout.pdf.isEmpty)
    #expect(layout.documentPageCount == 1)
    try session.setSource("#undefined", at: "main.typ")
    let error = #expect(throws: TypstError.self) { try session.compile() }
    #expect(error?.code == .compilationFailed)
    #expect(error?.diagnostics.first?.range == TypstSourceRange(path: "main.typ", start: 1, end: 10))
}

@Test func sessionRejectsInvalidRequests() throws {
    #expect(throws: TypstError.self) { try TypstSession(TypstProject(main: "missing.typ", files: [:])) }
    let session = try session("Hello", inputs: ["mode": "draft"])
    #expect(throws: TypstError.self) { try session.removeFile(at: "main.typ") }
    #expect(throws: TypstError.self) { try session.setSource("x", at: "../escape.typ") }
    #expect(throws: TypstError.self) { try session.completions(at: 999) }
    #expect(throws: TypstError.self) { try session.compile(options: .init(inputs: ["mode": "final"])) }
    _ = try session.compile(options: .init(inputs: ["mode": "draft"]))
}

@Test func sessionServesLanguageQueries() throws {
    let text = "#let greeting = [Hi]\n#gree"
    let session = try session(text)
    let completions = try #require(try session.completions(at: text.utf8.count))
    #expect(completions.from == text.utf8.count - 4)
    let greeting = try #require(completions.completions.first { $0.label == "greeting" })
    #expect(greeting.kind == .constant || greeting.kind == .function)

    let source = "#let answer = 40 + 2\n#answer"
    try session.setSource(source, at: "main.typ")
    let offset = source.utf8.count - 3
    #expect(try session.tooltip(at: offset) == .code("42"))
    #expect(try session.definition(at: offset) == .source(TypstSourceRange(path: "main.typ", start: 5, end: 11)))
    try session.setSource("#strong[x]", at: "main.typ")
    #expect(try session.definition(at: 3) == .standardLibrary(name: "strong"))

    let tokens = try session.semanticTokens()
    #expect(tokens.contains(TypstSemanticToken(start: 0, end: 7, tag: "func")))
}

@Test func sessionMapsBetweenSourceAndLayout() throws {
    let text = "= Title\n\nSome body text."
    let session = try session(text)
    #expect(try session.documentPositions(at: 12).isEmpty)
    #expect(try session.jump(page: 1, x: 100, y: 100) == nil)
    _ = try session.compile(export: false)
    let position = try #require(try session.documentPositions(at: 12).first)
    #expect(position.page == 1)
    let jump = try #require(try session.jump(page: 1, x: position.x + 1, y: position.y - 2))
    guard case .source(let path, let offset) = jump else { Issue.record("unexpected \(jump)"); return }
    #expect(path == "main.typ")
    #expect((9..<text.utf8.count).contains(offset))
}

@Test func sessionAddsFilesAndHonoursCancellation() throws {
    let session = try session("#include \"chapter.typ\"")
    #expect(throws: TypstError.self) { try session.compile() }
    try session.setFile(.text("Chapter"), at: "chapter.typ")
    _ = try session.compile()
    let token = TypstCancellationToken()
    token.cancel()
    let error = #expect(throws: TypstError.self) { try session.compile(options: .init(cancellation: token)) }
    #expect(error?.code == .cancelled)
    try session.setClock(.fixed(Date(timeIntervalSince1970: 0), localOffsetSeconds: 0))
}

@Test func sessionListsHeadingsForAnOutline() throws {
    let text = "= Einführung <intro>\nText\n== *Details* \\#1\n#heading[Code]"
    let session = try session(text)
    let headings = try session.outline()
    #expect(headings.map(\.level) == [1, 2])
    #expect(headings.map(\.title) == ["Einführung", "Details #1"])
    #expect(headings[0].label == "intro")
    #expect(headings[1].label == nil)
    let utf8 = Array(text.utf8)
    #expect(String(decoding: utf8[headings[0].titleStart..<headings[0].titleEnd], as: UTF8.self) == "Einführung")
    #expect(String(decoding: utf8[headings[0].start..<headings[0].end], as: UTF8.self) == "= Einführung <intro>")

    // Before any compile and with errors, from the parser alone.
    try session.setSource("#let = \n= Broken\n== Still here", at: "main.typ")
    #expect(try session.outline().map(\.title) == ["Broken", "Still here"])
}

@Test func sessionExportsHTML() throws {
    let session = try session("#set document(title: [Bericht])\n= Einleitung\nMit *fett* und $x^2$.")
    let page = try session.html()
    #expect(page.html.hasPrefix("<!DOCTYPE html>"))
    #expect(page.html.contains("<title>Bericht</title>"))
    #expect(page.html.contains("<strong>fett</strong>"))
    #expect(page.html.contains("<math"))
    #expect(page.warnings.isEmpty)
    #expect(page.missingPackages.isEmpty)
    #expect(try session.html(pretty: true).html.contains("\n  <head>"))

    // The html module exists for this export only; the PDF doesn't see it.
    try session.setSource("#html.elem(\"aside\")[Hinweis]", at: "main.typ")
    #expect(try session.html().html.contains("<aside>Hinweis</aside>"))
    #expect(throws: TypstError.self) { try session.compile() }

    try session.setSource("#undefined", at: "main.typ")
    let error = #expect(throws: TypstError.self) { try session.html() }
    #expect(error?.code == .compilationFailed)
    #expect(error?.diagnostics.first?.range == TypstSourceRange(path: "main.typ", start: 1, end: 10))
}

@Test func sessionOffersFixesForDiagnostics() throws {
    let text = "Größe: #bxo[Hi]"
    let session = try session(text)
    let error = #expect(throws: TypstError.self) { try session.compile() }
    let diagnostic = try #require(error?.diagnostics.first)
    let fixes = try session.fixes(for: diagnostic)
    let fix = try #require(fixes.first { $0.isPreferred })
    #expect(fix.kind == .spelling)
    #expect(fix.title == "Change to `box`")
    #expect(fixes.filter(\.isPreferred).count == 1)
    var utf8 = Array(text.utf8)
    for edit in fix.edits.reversed() { utf8.replaceSubrange(edit.start..<edit.end, with: Array(edit.text.utf8)) }
    #expect(String(decoding: utf8, as: UTF8.self) == "Größe: #box[Hi]")

    // Once the text at the diagnostic changes, the old diagnostic has no fix.
    try session.setSource("Größe: #box[Hi]", at: "main.typ")
    #expect(try session.fixes(for: diagnostic).isEmpty)
}

@Test func sessionFixesWarningsAndHints() throws {
    let session = try session("#set text(font: \"Libertinus Serf\")\n#text(size: 12)[x]")
    let error = #expect(throws: TypstError.self) { try session.compile() }
    let diagnostics = try #require(error?.diagnostics)
    let unit = try #require(diagnostics.first { $0.message.hasPrefix("expected") })
    #expect(try session.fixes(for: unit).first(where: \.isPreferred)?.edits.first?.text == "12pt")

    try session.setSource("#set text(font: \"Libertinus Serf\")\nHi", at: "main.typ")
    let warning = try #require(try session.compile().warnings.first)
    let font = try #require(try session.fixes(for: warning).first)
    #expect(font.kind == TypstFix.Kind.font)
    #expect(font.edits.first?.text == "Libertinus Serif")
}

@Test func sessionListsLabelsOfTheLastLayout() throws {
    let session = try session("= Intro <intro>\n#figure([x], caption: [A *bold* cat]) <cat>\nSee @cat.")
    #expect(try session.labels().isEmpty)
    _ = try session.compile(export: false)
    #expect(try session.labels() == [
        TypstLabel(name: "intro", detail: "Intro"),
        TypstLabel(name: "cat", detail: "A bold cat"),
    ])
}

@Test func sessionExportsSVG() throws {
    let session = try session("#set page(width: 4cm, height: 3cm)\nOne#pagebreak()Two")
    #expect(try session.svg(page: 1) == nil)
    #expect(try session.svgPages().isEmpty)
    _ = try session.compile(export: false)
    let pages = try session.svgPages()
    #expect(pages.count == 2)
    #expect(pages.allSatisfy { $0.hasPrefix("<svg") })
    #expect(try session.svg(page: 2) == pages[1])
    let merged = try #require(try session.mergedSVG(gap: 10))
    #expect(merged.contains("viewBox=\"0 0 113.385826772 180.078740157\""))
    #expect(throws: TypstError.self) { try session.svg(page: 3) }
    #expect(throws: TypstError.self) { try session.mergedSVG(gap: -1) }
}
