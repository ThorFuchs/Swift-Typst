// Runs the demonstrations of the documentation site and records their results.
//
//   swift run Showcase EXAMPLES QUICKSTART OUT
//
// EXAMPLES is Examples/Documents of the documented checkout, QUICKSTART the
// directory of the quick start's main.swift. The code between `// snippet:NAME`
// and `// end` lines in this package is shown on the site as it ran here.
import Foundation
import SwiftTypst

let arguments = CommandLine.arguments
guard arguments.count == 4 else {
    print("usage: Showcase EXAMPLES QUICKSTART OUT")
    exit(2)
}
let output = Output(directory: URL(fileURLWithPath: arguments[3]))
try gallery(from: URL(fileURLWithPath: arguments[1]), to: output)
try quickStartPage(of: URL(fileURLWithPath: arguments[2]), to: output)
try documentsFromData(to: output)
try formats(to: output)
try editor(to: output)
try packages(to: output)
try fonts(to: output)
try reliability(to: output)
