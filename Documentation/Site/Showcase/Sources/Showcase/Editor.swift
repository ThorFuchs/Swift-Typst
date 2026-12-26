import Foundation
import SwiftTypst

let report = """
#set page(width: 130mm, height: 92mm, margin: 10mm)
#set heading(numbering: "1.")
#let growth(from, to) = calc.round((to - from) / from * 100)
#let total = 480 + 522 + 566 + 612

= Café report
We had #total visits this spring, up by #growth(480, 612)%,
as @visits shows.

== By month
#figure(
  table(columns: 4, [Mar], [Apr], [May], [Jun],
    [480], [522], [566], [612]),
  caption: [Visits per month],
) <visits>
"""

struct Token: Encodable { let start, end: Int; let tag: String }
struct Mark: Encodable { let start, end: Int; let kind: String }
struct Fact: Encodable { let name, value: String }
struct Pin: Encodable { let number: Int; let label: String; let x, y: Double }
/// One panel of the editor section: a source, what is marked in it and the engine's answer.
struct Panel: Encodable {
    let id, source: String
    let tokens: [Token]
    let marks: [Mark]
    var facts: [Fact] = []
    var completions: [[String: String]] = []
    var pins: [Pin] = []
}

/// The UTF-8 offset of `needle` in `text`.
func offset(of needle: String, in text: String) throws -> Int {
    let range = try need(text.range(of: needle), "“\(needle)” in the source")
    return text.utf8.distance(from: text.startIndex, to: range.lowerBound)
}

private func tokens(_ session: TypstSession) throws -> [Token] {
    try session.semanticTokens().map { Token(start: $0.start, end: $0.end, tag: $0.tag) }
}

private func slice(_ text: String, _ range: Range<Int>) -> String {
    String(decoding: Array(text.utf8)[range], as: UTF8.self)
}

func editor(to output: Output) throws {
    var panels: [Panel] = []
    let project = TypstProject(main: "report.typ", files: ["report.typ": .text(report)])
    let session = try TypstSession(project, clock: buildClock)
    guard try session.compile(export: false).warnings.isEmpty else { throw ShowcaseFailure("report") }
    try output.write(need(session.svg(page: 1), "report page"), to: "editor/report.svg")
    let call = try offset(of: "growth(480", in: report)

    // Completion, while the word is being typed.
    do {
        let typed = report.replacingOccurrences(of: "#growth(480, 612)%", with: "#gr")
        let cursor = try offset(of: "#gr,", in: typed) + 3
        try session.setSource(typed, at: "report.typ")
        // snippet:completions
        let answer = try session.completions(at: cursor)
        // end
        let found = try need(answer, "completions")
        let own = found.completions.filter { $0.label.hasPrefix("gr") }
        guard own.contains(where: { $0.label == "growth" }) else { throw ShowcaseFailure("growth is not offered") }
        panels.append(Panel(
            id: "completions", source: typed, tokens: try tokens(session),
            marks: [Mark(start: found.replacementRange.lowerBound, end: found.replacementRange.upperBound, kind: "cursor")],
            facts: [Fact(name: "Candidates", value: "\(found.completions.count), of which \(own.count) start with “gr”"),
                    Fact(name: "Replaces", value: "bytes \(found.replacementRange)")],
            completions: own.map { ["kind": $0.kind.rawValue, "label": $0.label, "detail": $0.detail ?? "", "apply": $0.apply ?? $0.label] }))
        try session.setSource(report, at: "report.typ")
        _ = try session.compile(export: false)
    }

    // Hover over a value, and the definition of the function beside it.
    do {
        let value = try offset(of: "#total", in: report) + 1
        // snippet:hover
        let hover = try session.hover(at: value + 2)
        let definition = try session.definition(at: call + 2)
        // end
        guard case .code("2180") = try need(hover, "hover") else { throw ShowcaseFailure("hover is \(String(describing: hover))") }
        guard case .source(let range) = try need(definition, "definition") else { throw ShowcaseFailure("definition is not in the source") }
        let round = try offset(of: "calc.round", in: report) + 7
        guard case .text(let explanation) = try need(session.hover(at: round), "hover of calc.round") else { throw ShowcaseFailure("no text for calc.round") }
        let position = TypstSourceMap(report).position(utf8: range.start)
        panels.append(Panel(
            id: "hover", source: report, tokens: try tokens(session),
            marks: [Mark(start: value, end: value + 5, kind: "cursor"), Mark(start: call, end: call + 6, kind: "cursor"),
                    Mark(start: range.start, end: range.end, kind: "target")],
            facts: [Fact(name: "Hover on total", value: "2180"),
                    Fact(name: "Hover on calc.round", value: explanation),
                    Fact(name: "Definition of growth", value: "\(range.path), line \(position.line + 1), column \(position.column + 1)")]))
    }

    // An error and its fix.
    do {
        let broken = report.replacingOccurrences(of: "#growth(480", with: "#grwoth(480")
        try session.setSource(broken, at: "report.typ")
        var recorded: (TypstDiagnostic, TypstFix)?
        func offer(_ fix: TypstFix, for diagnostic: TypstDiagnostic) { recorded = (diagnostic, fix) }
        // snippet:fixes
        do {
            _ = try session.compile()
        } catch let error as TypstError {
            for diagnostic in error.diagnostics {
                for fix in try session.fixes(for: diagnostic) where fix.isPreferred {
                    offer(fix, for: diagnostic)       // its title and edits
                }
            }
        }
        // end
        let (diagnostic, fix) = try need(recorded, "fix")
        let range = try need(diagnostic.range, "range of the error")
        let edit = try need(fix.edits.first, "edit")
        let map = TypstSourceMap(broken)
        let position = map.position(utf8: range.start)
        let repaired = slice(broken, 0..<edit.start) + edit.text + slice(broken, edit.end..<broken.utf8.count)
        guard repaired == report else { throw ShowcaseFailure("the fix does not restore the source") }
        panels.append(Panel(
            id: "fixes", source: broken, tokens: try tokens(session),
            marks: [Mark(start: range.start, end: range.end, kind: "error")],
            facts: [Fact(name: "Error", value: diagnostic.message),
                    Fact(name: "Where", value: "line \(position.line + 1), column \(position.column + 1) (bytes \(range.offsets))"),
                    Fact(name: "Fix", value: fix.title),
                    Fact(name: "Edit", value: "\(slice(broken, edit.start..<edit.end)) → \(edit.text)")]))
        try session.setSource(repaired, at: "report.typ")
        _ = try session.compile(export: false)
    }

    // Outline and labels.
    do {
        // snippet:outline
        let headings = try session.outline()
        let labels = try session.labels()
        // end
        panels.append(Panel(
            id: "outline", source: report, tokens: try tokens(session),
            marks: headings.map { Mark(start: $0.titleStart, end: $0.titleEnd, kind: "target") },
            facts: headings.map { Fact(name: "Heading, level \($0.level)", value: $0.title) }
                + labels.map { Fact(name: "Label @\($0.name)", value: $0.detail ?? "") }))
    }

    // Preview to source and back.
    do {
        var pins: [Pin] = [], marks: [Mark] = [], facts: [Fact] = []
        for (number, target) in ["Café report", "visits this", "By month", "Visits per month"].enumerated() {
            let cursor = try offset(of: target, in: report) + 1
            // snippet:sync
            // Cursor → preview, in points from the top left corner
            let point = try session.previewPositions(at: cursor)[0]
            // Click in the preview → source
            let source = try session.jump(page: point.page, x: point.x + 1, y: point.y - 2)
            // end
            guard case .source(_, let jumped) = try need(source, "jump back to “\(target)”") else { throw ShowcaseFailure("jump") }
            let start = cursor - 1
            guard abs(jumped - start) <= target.utf8.count else { throw ShowcaseFailure("“\(target)” jumps to \(jumped), not \(start)") }
            pins.append(Pin(number: number + 1, label: target, x: point.x, y: point.y))
            marks.append(Mark(start: start, end: start + target.utf8.count, kind: "pin"))
            facts.append(Fact(name: "\(number + 1) · \(target)", value: String(format: "page %d, x %.1f pt, y %.1f pt", point.page, point.x, point.y)))
        }
        panels.append(Panel(id: "sync", source: report, tokens: try tokens(session), marks: marks, facts: facts, pins: pins))
    }
    try output.write(record: panels, to: "editor.json")
}
