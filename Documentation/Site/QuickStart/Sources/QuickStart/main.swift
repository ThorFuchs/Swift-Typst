import Foundation
import SwiftTypst

let source = """
#set page(width: 120mm, height: 74mm, margin: 12mm)
#set text(size: 12pt)

= Hello from Swift

Typst sets this page *inside* your process.
The golden ratio is

$ phi = (1 + sqrt(5)) / 2 = 1 + 1 / (1 + 1 / (1 + dots.c)) $
"""

let result = try TypstCompiler().compile(source)
try result.pdf.write(to: URL(fileURLWithPath: "hello.pdf"))
print("Typst \(TypstCompiler.engineVersion)")
print("hello.pdf: \(result.pageCount) page, \(result.warnings.count) warnings")
