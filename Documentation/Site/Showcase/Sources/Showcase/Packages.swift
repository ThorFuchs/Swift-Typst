import Foundation
import SwiftTypst

struct PackageRecord: Encodable { let missing: [String]; let pages: Int }
struct OutcomeRecord: Encodable { let case_, code, message: String }

func packages(to output: Output) throws {
    let source = """
    #import "@local/badge:1.0.0": badge
    #set page(width: 100mm, height: auto, margin: 8mm)
    #set text(size: 13pt)
    Build status #badge("passing") #h(4mm) Coverage #badge("94 %")
    """
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text(source)])
    let badgePackage: [String: TypstFile] = [
        "typst.toml": .text("""
        [package]
        name = "badge"
        version = "1.0.0"
        entrypoint = "lib.typ"
        """),
        "lib.typ": .text("""
        #let badge(body) = box(fill: rgb("#116c78"), inset: (x: 2.5mm, y: 1mm), outset: (y: 0.6mm), radius: 2mm,
          text(white, 11pt, body))
        """),
    ]
    var missing: [String] = []
    // snippet:packages
    let session = try TypstSession(project)
    do {
        _ = try session.compile()
    } catch let error as TypstError where !error.missingPackages.isEmpty {
        for spec in error.missingPackages {
            missing.append(spec.description)
            try session.setPackage(
                TypstPackage(spec: spec, files: badgePackage))
        }
    }
    let result = try session.compile()
    // end
    guard missing == ["@local/badge:1.0.0"] else { throw ShowcaseFailure("missing packages are \(missing)") }
    try output.write(need(session.svg(page: 1), "badge page"), to: "packages/badge.svg")
    try output.write(record: PackageRecord(missing: missing, pages: result.pageCount), to: "packages.json")
}

func reliability(to output: Output) throws {
    var outcomes: [OutcomeRecord] = []
    func record(_ name: String, _ body: () throws -> Void) throws {
        do { try body() } catch let error as TypstError {
            outcomes.append(.init(case_: name, code: error.code.rawValue,
                                  message: error.diagnostics.first?.message ?? error.message ?? ""))
            return
        }
        throw ShowcaseFailure("\(name): no error")
    }
    let compiler = TypstCompiler()
    try record("The document has an error") { _ = try compiler.compile("#let x = (") }
    try record("A newer edit cancelled the compile") {
        let token = TypstCancellationToken()
        token.cancel()
        _ = try compiler.compile("= Old revision", options: .init(cancellation: token))
    }
    try record("The files exceed your limit") {
        _ = try compiler.compile(String(repeating: "word ", count: 1000), options: .init(limits: .init(maximumResourceBytes: 1024)))
    }
    try record("PDF/UA, but a formula has no description") {
        _ = try compiler.compile("#set document(title: \"Falling\")\n$ t = sqrt((2 h) / g) $", options: .init(pdf: .init(standards: [.ua1])))
    }
    try output.write(record: outcomes, to: "outcomes.json")
}
