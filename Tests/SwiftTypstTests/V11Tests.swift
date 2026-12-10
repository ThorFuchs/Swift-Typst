import Foundation
import Testing
@testable import SwiftTypst

#if !os(WASI)
private func bundledFont(_ name: String) throws -> Data {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: root.appendingPathComponent("Rust/fonts/\(name)"))
}

@Test func fontSetIsReusableAndComparesByContent() throws {
    let data = try bundledFont("STIXTwoText-Regular.otf")
    let fonts = try TypstFontSet(data: [data])
    #expect(fonts.faceCount == 1)
    #expect(fonts.byteCount == data.count)
    #expect(fonts.digest.count == 32)
    #expect(try TypstFontSet(data: [data]) == fonts)
    #expect(try TypstFontSet(data: []) != fonts)
    let source = "#set text(font: \"STIX Two Text\")\nHello"
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text(source)],
                               fonts: fonts, useBundledFonts: false)
    #expect(project.fonts.isEmpty)
    let compiler = TypstCompiler()
    for _ in 0..<3 {
        let result = try compiler.compilePDF(project)
        #expect(result.warnings.isEmpty)
        #expect(result.pdf.range(of: Data("STIXTwoText".utf8)) != nil)
    }
    let without = TypstProject(main: "main.typ", files: ["main.typ": .text(source)], useBundledFonts: false)
    #expect(try !compiler.compilePDF(without).warnings.isEmpty)
}

@Test func fontSetCountsTowardResourceLimit() throws {
    let fonts = try TypstFontSet(data: [try bundledFont("STIXTwoText-Regular.otf")])
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text("Hi")], fonts: fonts)
    do {
        _ = try TypstCompiler().compilePDF(project, options: .init(limits: .init(maximumResourceBytes: 1_000)))
        Issue.record("Font set bytes were not counted")
    } catch let error as TypstError {
        #expect(error.code == .resourceLimitExceeded)
    }
}

@Test func inlineFontsAndFontSetCanBeCombined() throws {
    var project = TypstProject(main: "main.typ", files: ["main.typ": .text("""
    #set text(font: "STIX Two Text")
    #show math.equation: set text(font: "STIX Two Math")
    Text $x^2$
    """)], fonts: [try bundledFont("STIXTwoText-Regular.otf")], useBundledFonts: false)
    project.fontSet = try TypstFontSet(data: [try bundledFont("STIXTwoMath-Regular.otf")])
    let result = try TypstCompiler().compilePDF(project)
    #expect(result.pdf.range(of: Data("STIXTwoText".utf8)) != nil)
    #expect(result.pdf.range(of: Data("STIXTwoMath".utf8)) != nil)
}
#endif

@Test func fontSetRejectsUnreadableFile() throws {
    do {
        _ = try TypstFontSet(data: [Data([0, 1, 2])])
        Issue.record("Invalid font bytes were accepted")
    } catch let error as TypstError {
        #expect(error.code == .invalidRequest)
        #expect(error.message?.contains("index 0") == true)
    }
}

private struct SourceBlock: Decodable, Equatable {
    let id: String
    let start: Int
    let end: Int
}

@Test func reportsLabelPositionsAndMetadata() throws {
    let source = """
    #set page(width: 200pt, height: 200pt, margin: 20pt)
    #metadata((id: "b1", start: 0, end: 7)) <vm-src>
    First block
    #pagebreak()
    = Heading <intro>
    #metadata((id: "b2", start: 8, end: 20)) <vm-src>
    Second
    """
    let result = try TypstCompiler().compile(source, options: .init(labels: ["vm-src", "intro", "absent"]))
    #expect(result.pdf.starts(with: Data("%PDF-".utf8)))
    #expect(result.pageCount == 2)
    #expect(result.positions.map(\.label) == ["vm-src", "vm-src", "intro"])
    #expect(result.positions.map(\.page) == [1, 2, 2])
    #expect(try result.positions[0].decodeValue(as: SourceBlock.self) == SourceBlock(id: "b1", start: 0, end: 7))
    #expect(result.positions[1].value?["id"]?.stringValue == "b2")
    #expect(result.positions[1].value?["end"]?.intValue == 20)
    #expect(result.positions[2].value == nil)
    #expect(throws: TypstError.self) { try result.positions[2].decodeValue(as: SourceBlock.self) }
    for position in result.positions {
        #expect((19...200).contains(position.x))
        #expect((19...200).contains(position.y))
    }
    let plain = try TypstCompiler().compile(source)
    #expect(plain.positions.isEmpty)
}

@Test func rejectsInvalidLabel() throws {
    do {
        _ = try TypstCompiler().compile("Hi", options: .init(labels: ["not a label"]))
        Issue.record("Invalid label was accepted")
    } catch let error as TypstError {
        #expect(error.code == .invalidRequest)
    }
}

@Test func decodesJSONValues() throws {
    let json = Data(#"{"a": [true, 1, 1.5, "s", null, {"b": false}]}"#.utf8)
    let value = try JSONDecoder().decode(TypstJSON.self, from: json)
    #expect(value == .object(["a": .array([.bool(true), .number(1), .number(1.5), .string("s"), .null,
                                            .object(["b": .bool(false)])])]))
    #expect(try JSONDecoder().decode(TypstJSON.self, from: JSONEncoder().encode(value)) == value)
}

@Test func cancelledTokenStopsCompilation() throws {
    let token = TypstCancellationToken()
    #expect(!token.isCancelled)
    token.cancel()
    token.cancel()
    #expect(token.isCancelled)
    do {
        _ = try TypstCompiler().compile("Hello", options: .init(cancellation: token))
        Issue.record("Cancelled compile returned a result")
    } catch let error as TypstError {
        #expect(error.code == .cancelled)
    }
    let fresh = TypstCancellationToken()
    #expect(try TypstCompiler().compile("Hello", options: .init(cancellation: fresh)).pageCount == 1)
    #expect(fresh != token)
}

@Test func cancellationFromAnotherTask() async throws {
    let token = TypstCancellationToken()
    let source = (0..<200).map { "= Section \($0)\n" + String(repeating: "Lorem ipsum dolor sit amet. ", count: 40) }
        .joined(separator: "\n")
    let task = Task.detached {
        try TypstCompiler().compile(source, options: .init(cacheRetention: 0, cancellation: token))
    }
    token.cancel()
    do {
        _ = try await task.value
        // The compile may finish its last phase first; that is allowed.
    } catch let error as TypstError {
        #expect(error.code == .cancelled)
    }
}

@Test func validatesCacheRetention() throws {
    let compiler = TypstCompiler()
    for retention in [nil, 0, 1, 10] as [Int?] {
        #expect(try compiler.compilePDF("Retention \(String(describing: retention))",
                                        options: .init(cacheRetention: retention)).pageCount == 1)
    }
    #expect(TypstCompileOptions().cacheRetention == 10)
    do {
        _ = try compiler.compilePDF("Hi", options: .init(cacheRetention: -1))
        Issue.record("Negative retention was accepted")
    } catch let error as TypstError {
        #expect(error.code == .invalidRequest)
    }
}

@Test func overridesPDFCreatorAndIdentifier() throws {
    let compiler = TypstCompiler()
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    let automatic = try compiler.compilePDF("Hi", options: .init(pdf: .init(creationDate: date)))
    #expect(automatic.pdf.range(of: Data("Typst 0.15.1".utf8)) != nil)
    let custom = TypstCompileOptions(pdf: .init(creationDate: date, creator: .custom("View Markdown"), identifier: "doc-1"))
    let first = try compiler.compilePDF("Hi", options: custom).pdf
    #expect(first.range(of: Data("View Markdown".utf8)) != nil)
    #expect(first.range(of: Data("Typst 0.15.1".utf8)) == nil)
    #expect(try compiler.compilePDF("Hi", options: custom).pdf == first)
    let omitted = try compiler.compilePDF("Hi", options: .init(pdf: .init(creationDate: date, creator: .omitted)))
    #expect(omitted.pdf.range(of: Data("Typst 0.15.1".utf8)) == nil)
    do {
        _ = try compiler.compilePDF("Hi", options: .init(pdf: .init(identifier: "")))
        Issue.record("Empty identifier was accepted")
    } catch let error as TypstError {
        #expect(error.code == .invalidRequest)
    }
}

@Test func manyDistinctRevisionsWithBoundedCache() throws {
    let compiler = TypstCompiler()
    for revision in 0..<40 {
        let source = "= Revision \(revision)\n" + String(repeating: "Paragraph \(revision). ", count: revision + 1)
        let result = try compiler.compile(source, options: .init(cacheRetention: 2))
        #expect(result.pageCount >= 1)
    }
}
