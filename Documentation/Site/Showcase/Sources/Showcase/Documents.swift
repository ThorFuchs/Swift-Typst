import Foundation
import SwiftTypst

/// Each document of the example gallery as PDF, and as SVG for the page.
func gallery(from directory: URL, to output: Output) throws {
    let files = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".typ") }.sorted()
    for file in files {
        let name = String(file.dropLast(4))
        let source = try String(contentsOf: directory.appendingPathComponent(file), encoding: .utf8)
        let document = try session(source, name: file)
        let result = try document.compile(options: pdfOptions(identifier: name))
        guard result.pageCount == 1, result.warnings.isEmpty else { throw ShowcaseFailure("\(file) has warnings or pages") }
        try output.write(result.pdf, to: "gallery/\(name).pdf")
        try output.write(need(document.svg(page: 1), "page of \(file)"), to: "gallery/\(name).svg")
    }
}

/// The page of the quick start as SVG. The program itself writes the PDF.
func quickStartPage(of directory: URL, to output: Output) throws {
    let program = try String(contentsOf: directory.appendingPathComponent("main.swift"), encoding: .utf8)
    let parts = program.components(separatedBy: "\"\"\"\n")
    guard parts.count == 3 else { throw ShowcaseFailure("no source in the quick start") }
    let document = try session(parts[1])
    _ = try document.compile(export: false)
    try output.write(need(document.svg(page: 1), "quick start page"), to: "quickstart/hello.svg")
}

private let ticketTemplate = """
#let trip = json("trip.json")
#set page(width: 150mm, height: auto, margin: 10mm)
#set text(font: "Libertinus Serif", size: 11pt)

#grid(columns: (1fr, auto), align: (left, right),
  text(20pt, weight: "bold")[#trip.from → #trip.to],
  text(9pt, font: "DejaVu Sans Mono")[#sys.inputs.reference],
)
#for passenger in trip.passengers [#passenger #h(1fr) Seat #trip.seats.at(passenger) \\ ]
#v(2mm)
#table(columns: (1fr, auto, auto), column-gutter: 6mm, stroke: none, inset: (x: 0mm, y: 2mm),
  table.hline(), table.header[*Train*][*Departs*][*Arrives*], table.hline(stroke: 0.5pt),
  ..trip.legs.map(leg => (leg.train, leg.departs, leg.arrives)).flatten(),
  table.hline(),
)
"""

func documentsFromData(to output: Output) throws {
    // snippet:data
    struct Trip: Encodable {
        struct Leg: Encodable { let train, departs, arrives: String }
        let from, to: String
        let passengers: [String]
        let seats: [String: String]
        let legs: [Leg]
    }

    let trip = Trip(
        from: "Hamburg", to: "Zürich",
        passengers: ["Ada Example", "Bo Sample"],
        seats: ["Ada Example": "61", "Bo Sample": "62"],
        legs: [.init(train: "ICE 77", departs: "10:24", arrives: "15:46"),
               .init(train: "IC 569", departs: "15:59", arrives: "17:23")])

    let project = TypstProject(
        main: "ticket.typ",
        files: ["ticket.typ": .text(ticketTemplate),
                "trip.json": .bytes(try JSONEncoder().encode(trip))],
        inputs: ["reference": "RT-2048"])
    let ticket = try TypstCompiler().compile(project)
    // end
    guard ticket.pageCount == 1, ticket.warnings.isEmpty else { throw ShowcaseFailure("ticket") }
    let page = try TypstSession(project)
    let result = try page.compile(options: pdfOptions(identifier: "ticket"))
    try output.write(result.pdf, to: "data/ticket.pdf")
    try output.write(need(page.svg(page: 1), "ticket page"), to: "data/ticket.svg")
    try output.write(ticketTemplate, to: "data/ticket.typ")
}

func fonts(to output: Output) throws {
    let source = """
    #set page(width: 170mm, height: auto, margin: 8mm)
    #set text(size: 17pt)
    #let row(name, body) = (text(9pt, font: "DejaVu Sans Mono", fill: rgb("#53646b"), name), body)
    #grid(columns: (44mm, 1fr), row-gutter: 7mm, align: horizon,
      ..row("Libertinus Serif", text(font: "Libertinus Serif")[Quick _brown_ *foxes* 0123]),
      ..row("STIX Two Text", text(font: "STIX Two Text")[Quick _brown_ *foxes* 0123]),
      ..row("STIX Two Math", $integral_0^oo e^(-x^2) dif x = sqrt(pi) / 2$),
      ..row("DejaVu Sans Mono", text(font: "DejaVu Sans Mono", size: 14pt)[let x = 0123]),
    )
    """
    let document = try session(source)
    guard try document.compile(export: false).warnings.isEmpty else { throw ShowcaseFailure("a bundled font is missing") }
    try output.write(need(document.svg(page: 1), "font page"), to: "fonts/specimen.svg")
}
