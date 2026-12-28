# Projects and resources

Supply an in-memory document, its supporting files, and optional packages.

## Build a project

A ``TypstProject`` maps relative virtual paths to ``TypstFile`` values. The
`main` path identifies the entry point; imports and assets resolve against
this in-memory project.

```swift
import SwiftTypst

let project = TypstProject(main: "main.typ", files: [
    "main.typ": .text("#import \"chapter.typ\": title\n= #title"),
    "chapter.typ": .text("#let title = [Hello from Swift]"),
], inputs: ["customer": "Rhoe"])
let result = try TypstCompiler().compile(project)
```

Use `.bytes` for binary assets. The project's `inputs` are visible to
Typst as `sys.inputs`. The compiler doesn't read arbitrary host files or fetch
remote packages: provide all needed resources in the project.

## Include fonts and packages

Create a ``TypstFontSet`` from the bytes of additional OpenType or TrueType
fonts and pass it as `fonts:`; the set is parsed once and can be reused for
every compile. ``TypstProject/fonts`` also accepts raw font data, which is
processed on each compile. Supplied fonts are searched before the bundled
fonts. Set
``TypstProject/useBundledFonts`` to `false` to use only supplied fonts.
The bundled selection includes Libertinus Serif, STIX Two Text and Math, and
DejaVu Sans Mono. Font choices affect layout, glyph coverage, and PDF text
extraction.

Use a ``TypstPackage`` with its complete identity and files to provide a
package. The compiler doesn't fetch packages itself, but it reports the ones a
document imports and lacks; see <doc:Packages>. See the repository's example gallery for complete document sources.

## Configure PDF output

``TypstPDFOptions`` selects PDF standards, tagging, creation metadata, the
`Creator` entry, a stable document identifier, and optional page ranges. Page numbers are one-based. With Typst 0.15.1, page
selection requires `tagged: false`:

```swift
let options = TypstCompileOptions(
    pdf: .init(tagged: false, pages: [.page(2)])
)
```

``TypstCompileResult/pageCount`` counts exported pages;
``TypstCompileResult/documentPageCount`` counts the full document before selection.

## Declare the privacy manifest of an app

Swift-Typst collects no data and links statically, so its code becomes part of
your app or framework and has no manifest of its own. The Rust standard library
in the bridge refers to `stat` and `fstat`, which Apple counts as required
reason API. Add this category to the `PrivacyInfo.xcprivacy` of the app and of
each app extension that links Swift-Typst, with the reasons that apply to how
you use it:

| Category | Typical reason |
| --- | --- |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | `C617.1` for files in the app's own containers, `3B52.1` for files the user opened |

The compiler reads only the bytes you give it. `SwiftTypstUniverse` reads and
writes its package cache in the folder you choose and downloads packages from
`packages.typst.org` without identifiers.
