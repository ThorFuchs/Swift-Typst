import Foundation
import Testing
import SwiftTypst

// The example catalogue lives in the repository, so these tests read it from
// disk. WASI test runners cannot reach the checkout, so they are skipped there.
#if !os(WASI)
private struct Catalog: Decodable {
    struct Example: Decodable {
        let file: String
        let tier: String
        let title: String
        let summary: String
        let features: [String]
        let darkSafe: Bool
    }

    struct ExampleType: Decodable {
        let id: String
        let title: String
        let symbol: String
        let summary: String
        let examples: [Example]
    }

    let schemaVersion: Int
    let engine: String
    let tiers: [String]
    let types: [ExampleType]
}

private let catalogRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Examples/Catalog", isDirectory: true)

private func loadCatalog() throws -> Catalog {
    let data = try Data(contentsOf: catalogRoot.appendingPathComponent("catalog.json"))
    return try JSONDecoder().decode(Catalog.self, from: data)
}

@Test func catalogManifestIsComplete() throws {
    let catalog = try loadCatalog()
    #expect(catalog.schemaVersion == 1)
    #expect(catalog.engine == "typst")
    #expect(catalog.tiers == ["simple", "advanced", "showcase"])
    #expect(Set(catalog.types.map(\.id)).count == catalog.types.count, "type ids must be unique")

    var listed = Set<String>()
    for entry in catalog.types {
        #expect(!entry.title.isEmpty && !entry.symbol.isEmpty && !entry.summary.isEmpty, "\(entry.id)")
        #expect(entry.examples.map(\.tier) == catalog.tiers, "\(entry.id) needs one example per tier, in order")
        for example in entry.examples {
            let name = example.file.split(separator: "/").last.map(String.init) ?? ""
            #expect(example.file.hasPrefix(entry.id + "/"), "\(example.file) is outside \(entry.id)/")
            #expect(name.hasPrefix(example.tier + "-") && name.hasSuffix(".typ"), "\(example.file)")
            #expect((2...6).contains(example.features.count), "\(example.file) features")
            #expect(!example.title.isEmpty && !example.summary.isEmpty, "\(example.file)")
            #expect(FileManager.default.fileExists(atPath: catalogRoot.appendingPathComponent(example.file).path),
                    "\(example.file) is missing")
            let isNew = listed.insert(example.file).inserted
            #expect(isNew, "\(example.file) is listed twice")
        }
    }

    // Every source file in a type folder must appear in the manifest.
    var onDisk = Set<String>()
    for folder in try FileManager.default.contentsOfDirectory(atPath: catalogRoot.path) {
        // Plain files such as catalog.json cannot be listed and are skipped.
        let path = catalogRoot.appendingPathComponent(folder).path
        let files = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        for file in files where file.hasSuffix(".typ") {
            onDisk.insert(folder + "/" + file)
        }
    }
    #expect(onDisk == listed, "unlisted: \(onDisk.subtracting(listed).sorted())")
}

@Test func catalogExamplesCompileWithoutWarnings() throws {
    let catalog = try loadCatalog()
    let compiler = TypstCompiler()
    for example in catalog.types.flatMap(\.examples) {
        let source = try String(contentsOf: catalogRoot.appendingPathComponent(example.file), encoding: .utf8)
        do {
            let result = try compiler.compilePDF(source)
            #expect(result.pdf.starts(with: Data("%PDF-".utf8)), "\(example.file)")
            #expect((1...2).contains(result.pageCount), "\(example.file) has \(result.pageCount) pages")
            #expect(result.warnings.isEmpty, "\(example.file): \(result.warnings.map(\.message))")
        } catch let error as TypstError {
            Issue.record("\(example.file) failed: \(error.diagnostics.map(\.message))")
        }
    }
}
#endif
