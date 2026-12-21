# Repeated compilation in editors

Recompile edited documents quickly with bounded memory, locate source blocks
in the layout, and stop work that is no longer needed.

## Overview

An editor or live preview compiles a new revision of the same document after
each edit. Swift-Typst keeps state that does not change between revisions:

- The bundled fonts and their font book are parsed once per process.
- A ``TypstFontSet`` parses caller-supplied fonts once. Its bytes are not copied
  into every compile request.
- Typst's memoization cache reuses unchanged intermediate results, so an edit
  recompiles much faster than the first compile. After every compile, entries
  that were not used during the last ``TypstCompileOptions/cacheRetention``
  compiles (default 10) are evicted. Memory therefore stays bounded however
  many distinct revisions are compiled.

## Share fonts across compiles

Create the font set once, for example when the document opens, and use it for
every revision:

```swift
let fonts = try TypstFontSet(fonts: [interRegular, interBold, jetBrainsMono])

func render(_ source: String) throws -> TypstCompileResult {
    let project = TypstProject(main: "main.typ", files: ["main.typ": .text(source)], fonts: fonts)
    return try TypstCompiler().compile(project)
}
```

Font sets are `Sendable` values and compare equal when they hold the same files
in the same order. ``TypstProject/fonts`` still accepts raw `Data`; such files
are copied and parsed on each compile, as in version 1.0.

## Bound the memoization cache

The cache is process-wide and shared by every ``TypstCompiler``. A higher
``TypstCompileOptions/cacheRetention`` keeps more history (useful when users
switch between several documents); `0` frees everything after each compile;
`nil` disables eviction as in version 1.0.

## Locate source blocks

Emit a labelled `metadata` element next to each block in the generated Typst
source, then request that label:

```typst
#metadata((id: "b12", start: 340, end: 512)) <vm-src>
A paragraph produced from the Markdown block at bytes 340..<512.
```

```swift
struct SourceBlock: Decodable { let id: String; let start: Int; let end: Int }

let source = """
#metadata((id: "b12", start: 340, end: 512)) <vm-src>
A paragraph produced from the Markdown block at bytes 340..<512.
"""
let project = TypstProject(main: "main.typ", files: ["main.typ": .text(source)])
var index: [(block: SourceBlock, page: Int, x: Double, y: Double)] = []
let result = try TypstCompiler().compile(project, options: .init(labels: ["vm-src"]))
for position in result.positions {
    let block = try position.decodeValue(as: SourceBlock.self)
    // position.page is one-based; x and y are points from the top-left corner.
    index.append((block, position.page, position.x, position.y))
}
```

Any labelled element can be located, such as headings (`= Intro <intro>`).
``TypstLabelPosition/value`` is `nil` for elements other than `metadata`.

## Cancel outdated compiles

Pass a ``TypstCancellationToken`` and cancel it when a newer revision arrives.
The compiler checks the token before layout, between layout and PDF export,
and after export; a cancelled compile throws ``TypstError`` with
``TypstError/Code/cancelled``. Layout itself cannot be interrupted, so the call
returns when the current phase ends.

```swift
let token = TypstCancellationToken()
let result = try await withTaskCancellationHandler {
    try compiler.compile(project, options: .init(cancellation: token))
} onCancel: {
    token.cancel()
}
```

## Deterministic PDFs

Set ``TypstPDFOptions/creationDate``, a stable ``TypstPDFOptions/identifier``
and, if desired, a ``TypstPDFOptions/creator``. With the same source, fonts and
options, the exported bytes are then identical between compiles.
