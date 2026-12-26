import Foundation
import SwiftTypst

/// The directory that receives the recorded results.
struct Output {
    let directory: URL

    func write(_ data: Data, to name: String) throws {
        let url = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    func write(_ text: String, to name: String) throws { try write(Data(text.utf8), to: name) }

    func write(record value: some Encodable, to name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try write(encoder.encode(value) + Data("\n".utf8), to: name)
    }
}

struct ShowcaseFailure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Unwraps an answer that the site cannot do without.
func need<T>(_ value: T?, _ what: String) throws -> T {
    guard let value else { throw ShowcaseFailure("no \(what)") }
    return value
}

/// Fixed, so that two builds of the same checkout give the same files.
let buildClock = TypstClock.fixed(Date(timeIntervalSince1970: 1_798_243_200), localOffsetSeconds: 0)
let buildDate = Date(timeIntervalSince1970: 1_798_243_200)

func pdfOptions(_ standards: [TypstPDFStandard] = [], identifier: String) -> TypstCompileOptions {
    .init(clock: buildClock, pdf: .init(standards: standards, creationDate: buildDate, identifier: identifier))
}

func session(_ source: String, name: String = "main.typ") throws -> TypstSession {
    try TypstSession(TypstProject(main: name, files: [name: .text(source)]), clock: buildClock)
}
