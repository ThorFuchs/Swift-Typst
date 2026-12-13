import Foundation
import SwiftTypst
func document(revision: Int, blocks: Int) -> String {
    var lines = ["#set page(paper: \"a4\", margin: 2cm)"]
    for block in 0..<blocks {
        let edited = block == revision % blocks
        let text: String
        switch block % 6 {
        case 0: text = "= Section \(block / 6 + 1)"
        case 1: text = "A formula $ sum_(i=1)^n i^\(block % 5 + 2) = n(n+1)/2 $ in block \(block)."
        case 2: text = "- First item \(block)\n- Second item with *strong* and _emphasis_"
        case 3: text = "```swift\nlet value\(block) = \(block) * 2\n```"
        case 4: text = "#table(columns: 3, [A], [B], [C], [\(block)], [\(block * 2)], [\(block * 3)])"
        default: text = String(repeating: "Body text in block \(block) with some words to wrap. ", count: 6)
        }
        lines.append(edited ? text + " Edited in revision \(revision)." : text)
        lines.append("")
    }
    return lines.joined(separator: "\n")
}
let compiler = TypstCompiler()
let options = TypstCompileOptions(clock: .unavailable)
var t = Date()
for i in 0..<100 { _ = try compiler.compilePDF("= Hello \(i)\nShort document.", options: options) }
let small = Date().timeIntervalSince(t) * 10
t = Date()
for r in 0..<100 { _ = try compiler.compilePDF(document(revision: r, blocks: 60), options: options) }
let edits = Date().timeIntervalSince(t) * 10
print(String(format: "small distinct docs %.2f ms/compile; 60-block edits %.2f ms/compile", small, edits))
