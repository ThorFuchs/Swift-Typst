import Foundation
import SwiftTypst
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

struct ProbeFailure: Error, CustomStringConvertible {
    let description: String
}

func check(_ source: String, shouldFail: Bool) throws {
    do {
        let result = try TypstCompiler().compilePDF(source)
        if shouldFail || !result.pdf.starts(with: Data("%PDF-".utf8)) { throw ProbeFailure(description: "unexpected result") }
    } catch let error as TypstError {
        if !shouldFail || error.diagnostics.isEmpty { throw ProbeFailure(description: "unexpected error: \(error)") }
    }
}

/// The current resident set size of this process in bytes.
func residentBytes() -> Int {
    #if canImport(Darwin)
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let status = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    return status == KERN_SUCCESS ? Int(info.resident_size) : -1
    #else
    guard let statm = try? String(contentsOfFile: "/proc/self/statm", encoding: .utf8),
          let pages = statm.split(separator: " ").dropFirst().first.flatMap({ Int($0) }) else { return -1 }
    return pages * Int(sysconf(Int32(_SC_PAGESIZE)))
    #endif
}

func megabytes(_ bytes: Int) -> String { String(format: "%.1f MB", Double(bytes) / 1_048_576) }

/// A Markdown-like document of about `blocks` blocks, similar to what a
/// Markdown-to-Typst writer emits, with one edited block per revision.
func document(revision: Int, blocks: Int = 60) -> String {
    var lines = ["#set page(paper: \"a4\", margin: 2cm)", "#set text(lang: \"en\")"]
    var offset = 0
    for block in 0..<blocks {
        let edited = block == revision % blocks
        let text: String
        switch block % 6 {
        case 0: text = "= Section \(block / 6 + 1)\(edited ? " (revision \(revision))" : "")"
        case 1: text = "A formula $ sum_(i=1)^n i^\(block % 5 + 2) = n(n+1)/2 $ in block \(block)."
        case 2: text = "- First item \(block)\n- Second item with *strong* and _emphasis_\n- Third item"
        case 3: text = "```swift\nlet value\(block) = \(block) * 2\nprint(value\(block))\n```"
        case 4: text = "#table(columns: 3, [A], [B], [C], [\(block)], [\(block * 2)], [\(block * 3)])"
        default: text = String(repeating: "Body text in block \(block) with some words to wrap. ", count: 6)
        }
        let body = edited ? text + " Edited in revision \(revision)." : text
        lines.append("#metadata((id: \"b\(block)\", start: \(offset), end: \(offset + body.utf8.count))) <vm-src>")
        lines.append(body)
        lines.append("")
        offset += body.utf8.count + 1
    }
    return lines.joined(separator: "\n")
}

/// Compiles `count` distinct revisions and reports resident memory.
func revisions(count: Int, retention: Int?, report: Int) throws -> (first: Int, last: Int, peak: Int) {
    let compiler = TypstCompiler()
    let options = TypstCompileOptions(clock: .unavailable, cacheRetention: retention, labels: ["vm-src"])
    var samples: [Int] = []
    let start = Date()
    for revision in 0..<count {
        let result = try compiler.compile(document(revision: revision), options: options)
        guard result.pdf.starts(with: Data("%PDF-".utf8)), result.positions.count == 60 else {
            throw ProbeFailure(description: "revision \(revision) produced \(result.positions.count) positions")
        }
        if (revision + 1) % report == 0 {
            let rss = residentBytes()
            samples.append(rss)
            print("revision \(revision + 1): resident \(megabytes(rss))")
        }
    }
    let elapsed = Date().timeIntervalSince(start)
    print(String(format: "%d revisions, retention %@: %.1f ms per compile", count,
                 retention.map(String.init) ?? "unbounded", elapsed * 1000 / Double(count)))
    return (samples.first ?? 0, samples.last ?? 0, samples.max() ?? 0)
}

/// Times a cold compile, then edits of the same document with a warm cache.
func benchmark(blocks: Int) throws {
    let compiler = TypstCompiler()
    let options = TypstCompileOptions(clock: .unavailable, labels: ["vm-src"])
    var start = Date()
    _ = try compiler.compile(document(revision: 0, blocks: blocks), options: options)
    let cold = Date().timeIntervalSince(start)
    start = Date()
    for revision in 1...50 { _ = try compiler.compile(document(revision: revision, blocks: blocks), options: options) }
    let warm = Date().timeIntervalSince(start) / 50
    start = Date()
    for revision in 51...70 {
        _ = try compiler.compile(document(revision: revision, blocks: blocks), options: .init(clock: .unavailable, cacheRetention: 0))
    }
    let uncached = Date().timeIntervalSince(start) / 20
    print(String(format: "benchmark (\(blocks) blocks): cold %.1f ms, edit %.1f ms, edit without cache %.1f ms", cold * 1000, warm * 1000, uncached * 1000))
}

/// Compares supplied fonts as raw data with a reused TypstFontSet.
/// Usage: Stress fonts <font files...>
func fontBenchmark(paths: [String]) throws {
    let data = try paths.map { try Data(contentsOf: URL(fileURLWithPath: $0)) }
    let compiler = TypstCompiler()
    let source = "#set text(font: \"STIX Two Text\")\n= Fonts\nHello $x^2$"
    let options = TypstCompileOptions(clock: .unavailable)
    func time(_ project: TypstProject) throws -> Double {
        _ = try compiler.compile(project, options: options)
        let start = Date()
        for _ in 0..<50 { _ = try compiler.compile(project, options: options) }
        return Date().timeIntervalSince(start) * 1000 / 50
    }
    let files: [String: TypstFile] = ["main.typ": .text(source)]
    let raw = try time(TypstProject(main: "main.typ", files: files, fonts: data))
    let start = Date()
    let set = try TypstFontSet(data: data)
    let creation = Date().timeIntervalSince(start) * 1000
    let shared = try time(TypstProject(main: "main.typ", files: files, fonts: set))
    print(String(format: "fonts (%d files, %.1f MB): [Data] %.2f ms per compile; TypstFontSet %.2f ms per compile (created once in %.1f ms)",
                 data.count, Double(set.byteCount) / 1_048_576, raw, shared, creation))
}

@main struct Stress {
    static func main() async throws {
        let arguments = CommandLine.arguments.dropFirst()
        switch arguments.first {
        case "revisions":
            // Usage: Stress revisions <count> <retention|unbounded>
            let count = arguments.dropFirst().first.flatMap { Int($0) } ?? 500
            let retention = arguments.dropFirst(2).first.flatMap { Int($0) }
            _ = try revisions(count: count, retention: retention, report: max(1, count / 10))
            return
        case "fonts":
            try fontBenchmark(paths: Array(arguments.dropFirst()))
            return
        case "benchmark":
            // Usage: Stress benchmark [blocks]
            try benchmark(blocks: arguments.dropFirst().first.flatMap { Int($0) } ?? 60)
            return
        default:
            break
        }
        let valid = "= Test\nA formula $ integral_0^1 x^2 dif x = 1 / 3 $ and text."
        let invalid = ["#let x = (", "#import \"missing.typ\"", "#assert(false)", "#image(\"absent.svg\")"]
        for i in 0..<400 {
            try check(i.isMultiple(of: 2) ? valid : invalid[i % invalid.count], shouldFail: !i.isMultiple(of: 2))
        }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<8 {
                group.addTask {
                    for j in 0..<30 {
                        let fail = (i + j).isMultiple(of: 2)
                        try check(fail ? invalid[(i + j) % invalid.count] : valid, shouldFail: fail)
                    }
                }
            }
            try await group.waitForAll()
        }
        print("Passed 400 sequential and 240 concurrent PDF/diagnostic checks")

        // Distinct revisions with the default retention must not keep growing:
        // the last sample may exceed the sample after the first 100 revisions
        // by at most 64 MB (allocator noise and fragmentation).
        let bounded = try revisions(count: 600, retention: 10, report: 100)
        guard bounded.last - bounded.first < 64 * 1_048_576 else {
            throw ProbeFailure(description: "resident memory grew from \(megabytes(bounded.first)) to \(megabytes(bounded.last))")
        }
        print("Passed 600 distinct revisions; resident memory \(megabytes(bounded.first)) → \(megabytes(bounded.last)), peak \(megabytes(bounded.peak))")
    }
}
