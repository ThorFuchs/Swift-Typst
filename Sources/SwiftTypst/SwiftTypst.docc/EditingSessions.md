# Editing sessions and language services

Keep a project alive between edits and answer editor queries from the same engine.

## Overview

``TypstCompiler`` compiles independent snapshots. An editor instead changes one
file a keystroke at a time and asks questions about it between compiles. A
``TypstSession`` holds the project, reparses only the changed part of a source
and keeps the last laid-out document, so completions, hovers and jumps between
the source and the preview come from the same engine that renders the preview.

```swift
let session = try TypstSession(
    TypstProject(main: "main.typ", files: ["main.typ": .text(text)], fonts: fonts),
    options: .init(inputs: ["theme": "dark"])
)

// On every edit:
try session.setSource(newText, at: "main.typ")

// Debounced, off the main actor; cancel the previous token first:
let result = try session.compile(options: .init(cancellation: token))
```

### Offsets

All offsets are UTF-8 byte offsets into the named source, as in
``TypstDiagnostic``. Convert them to `String.Index` or UTF-16 offsets for your
text view. An offset inside a multi-byte character is rejected.

### Compiling

``TypstSession/compile(options:export:)`` accepts the same options as
``TypstCompiler``, except that `sys.inputs` are fixed when the session is
created. Pass `export: false` when you only need diagnostics, positions and an
up-to-date layout for queries.

A compile works on a snapshot of the sources taken when it starts. Updates and
queries made meanwhile don't wait for it. A compile that started before a newer
one finished doesn't replace the newer layout.

### Queries

- ``TypstSession/completions(in:at:explicit:)`` returns candidates and the
  offset where the text to replace starts. ``TypstCompletion/apply`` can contain
  snippet placeholders such as `${body}`.
- ``TypstSession/tooltip(in:at:side:)`` describes the item under the cursor,
  including computed values such as `42` for `#answer`.
- ``TypstSession/definition(in:at:side:)`` finds a binding in a project or
  package file, an imported file, or a standard library item.
- ``TypstSession/jump(page:x:y:)`` maps a click in the preview to a source
  offset, a link or another position in the document.
- ``TypstSession/documentPositions(in:at:)`` maps a cursor to where its text
  appears in the preview.
- ``TypstSession/semanticTokens(in:)`` classifies the source with Typst's own
  parser, using the class names of Typst's HTML highlighter.
- ``TypstSession/outline(in:)`` lists the source's markup headings
  (`= Title`) with their level, plain-text title, ranges and label, for an
  outline sidebar or an LSP `textDocument/documentSymbol` answer. Like the
  semantic tokens, it needs only the parser, so it works before the first
  compile and while the source has errors. Headings created by code
  (`#heading[...]`, show rules) are not listed.
- ``TypstSession/fixes(for:)`` turns a diagnostic into one-click fixes
  (``TypstFix``), for a quick-fix menu or an LSP `textDocument/codeAction`
  answer. Typst's own hints only describe a fix; the session computes the
  edits: the closest name in scope for a misspelled variable, function or
  named argument, the closest installed font family, the closest label of the
  last layout, a unit for a bare number, `context` for an expression that
  needs it, `#`, `std.`, spaces or quotes for unknown names in math, and
  Typst's operators for `!`, `&&`, `||` and `~=`. At most one fix is
  ``TypstFix/isPreferred``, for a shortcut that applies it directly. When the
  text at the diagnostic has changed since the compile, there are no fixes.
- ``TypstSession/labels()`` lists the labels of the last layout with what
  they are attached to (a figure's caption, a heading's text), followed by
  the bibliography keys, as `@` reference completions offer them.

### SVG export

The last layout can also be exported as SVG, without compiling again:
``TypstSession/svg(page:renderBleed:)`` returns one page,
``TypstSession/svgPages(renderBleed:)`` every page as a separate image and
``TypstSession/mergedSVG(gap:renderBleed:)`` all pages below each other in one
image. They return `nil` (or no pages) before the first compile; compile with
`export: false` when only SVG is needed.

### HTML export

``TypstSession/html(pretty:)`` compiles the current sources for Typst's HTML
target and returns the page as a ``TypstHTMLDocument``. Typst marks HTML
export as experimental: it is incomplete and may change with any release.
Equations become MathML, and documents can use the `html` module
(`#html.elem("aside")[...]`), which is enabled for this export only, so the
paged layout and the PDF are unaffected. Errors throw ``TypstError`` with the
diagnostics, as a compile does.

Completions, hovers and definitions work on the current sources even before
the first compile. Label completions, label hovers and the jump queries need a
layout and use the last successful compile.
