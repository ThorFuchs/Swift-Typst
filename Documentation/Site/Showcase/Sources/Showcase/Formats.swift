import Foundation
import SwiftTypst

private let article = """
#set document(title: "Falling, measured", author: "Ada Example")
#set text(lang: "en")
#set page(width: 120mm, height: 100mm, margin: 11mm)

#title()

= The experiment

A ball dropped from the height _h_ lands after

#math.equation(block: true, alt: "t equals the square root of 2 h over g",
  $ t = sqrt((2 h) / g) $)

#table(columns: 3,
  table.header[*Height*][*Computed*][*Measured*],
  [1 m], [0.45 s], [0.46 s],
  [2 m], [0.64 s], [0.64 s],
)
"""

struct StandardRecord: Encodable { let name, label, file: String; let bytes: Int }
struct FormatRecord: Encodable {
    let svgBytes, htmlBytes: Int
    let html: String
    let standards: [StandardRecord]
    let identical: Bool
}

func formats(to output: Output) throws {
    try output.write(article, to: "formats/article.typ")
    let project = TypstProject(main: "article.typ", files: ["article.typ": .text(article)])

    // snippet:formats
    let session = try TypstSession(project)
    let pdf = try session.compile().pdf   // laid out once
    let svg = try session.svg(page: 1)    // same layout
    let html = try session.html(pretty: true).html
    // end
    try output.write(pdf, to: "formats/article.pdf")
    try output.write(need(svg, "article page"), to: "formats/article.svg")
    try output.write(html, to: "formats/article.html")

    let wanted: [(TypstPDFStandard, String)] = [
        (.a2b, "PDF/A-2b"), (.a3a, "PDF/A-3a"), (.a4, "PDF/A-4"), (.ua1, "PDF/UA-1"), (.pdf20, "PDF 2.0"),
    ]
    var standards: [StandardRecord] = []
    for (standard, label) in wanted {
        let file = "formats/article-\(standard.rawValue).pdf"
        let result = try TypstCompiler().compile(project, options: pdfOptions([standard], identifier: "article"))
        try output.write(result.pdf, to: file)
        standards.append(.init(name: "\(standard)", label: label, file: file, bytes: result.pdf.count))
    }

    let fixedDate = buildDate
    // snippet:deterministic
    let options = TypstCompileOptions(
        clock: .fixed(fixedDate, localOffsetSeconds: 0),
        pdf: .init(standards: [.a2b], creationDate: fixedDate, identifier: "article"))
    let first = try TypstCompiler().compile(project, options: options)
    let second = try TypstCompiler().compile(project, options: options)
    let identical = first.pdf == second.pdf
    // end
    try output.write(record: FormatRecord(svgBytes: svg?.utf8.count ?? 0, htmlBytes: html.utf8.count, html: html,
                                          standards: standards, identical: identical), to: "formats.json")
}
