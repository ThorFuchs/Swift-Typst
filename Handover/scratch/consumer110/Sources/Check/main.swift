import SwiftTypst
let r = try TypstCompiler().compile("#metadata((id: \"b1\")) <vm-src>\n= Hello 1.1.0", options: .init(labels: ["vm-src"]))
let fonts = try TypstFontSet(data: [])
print("pages \(r.pageCount), positions \(r.positions.count), id \(r.positions[0].value?["id"]?.stringValue ?? "-"), fontset faces \(fonts.faceCount)")
