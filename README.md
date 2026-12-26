<!-- swift-banner:start -->
<h1 align="center" id="swift-typst">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Documentation/Identity/compact/dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="Documentation/Identity/compact/light.svg">
    <img alt="Swift Typst" src="Documentation/Identity/compact/light.png" width="100%">
  </picture>
</h1>
<!-- swift-banner:end -->

[![Package tag: v1.8.0](https://img.shields.io/badge/package-v1.8.0-blue)](https://github.com/ThorFuchs/Swift-Typst/tree/v1.8.0)
[![CI](https://github.com/ThorFuchs/Swift-Typst/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/Swift-Typst/actions/workflows/ci.yml)
[![Swift 6.4.2](https://img.shields.io/badge/Swift-6.4.2-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![Documentation](https://img.shields.io/badge/documentation-website-116C78)](https://thorfuchs.github.io/Swift-Typst/)
[![Typst 0.15.1](https://img.shields.io/badge/Typst-0.15.1-239DAD)](https://typst.app/)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

**[Documentation website →](https://thorfuchs.github.io/Swift-Typst/)** Examples
with their real output, guides and the API reference, always for the newest
version.

Swift 6.4.2 interface to the embedded Typst 0.15.1 compiler. It compiles
in-memory projects to PDF and, since 1.1, supports live previews with bounded
memory, reusable fonts, label positions and cooperative cancellation; since
1.6 a session also exports SVG and since 1.7 HTML. 1.8 adds the API names
that stay in 2.0 next to the deprecated ones. Calls
are synchronous and do not invoke a subprocess. Changes are listed in the
[changelog](CHANGELOG.md).

> **Platform scope:** version 1.8.0 supports the platform variants and WASI host
> described below. Browser hosting, remaining license uncertainty and validation
> limits are documented in
> [Documentation/PRODUCTION-STATUS.md](Documentation/PRODUCTION-STATUS.md).

## Example gallery

Six one-page documents, rendered to PDF with `TypstCompiler` and the bundled
fonts. Select a preview to explore its Typst source.

| Editorial | Mathematics |
| :---: | :---: |
| [![Editorial page about noticing the everyday](Examples/Images/01-editorial.png)](Examples/Documents/01-editorial.typ) | [![Mathematical notes on derivatives and integrals](Examples/Images/02-mathematics.png)](Examples/Documents/02-mathematics.typ) |
| **Research report** | **Invoice** |
| [![Research report with metrics and a table](Examples/Images/03-report.png)](Examples/Documents/03-report.typ) | [![Studio invoice with itemized services](Examples/Images/04-invoice.png)](Examples/Documents/04-invoice.typ) |
| **Résumé** | **Letter** |
| [![Two-column design résumé](Examples/Images/05-resume.png)](Examples/Documents/05-resume.typ) | [![A letter from a fictional studio](Examples/Images/06-letter.png)](Examples/Documents/06-letter.typ) |

See the [gallery guide](Examples/README.md) to render the PDFs and regenerate
the previews. Names, contact details and data in the examples are fictional.

## Installation

Add the package to a SwiftPM manifest. The SwiftPM version is the
[v1.8.0 tag](https://github.com/ThorFuchs/Swift-Typst/tree/v1.8.0). 1.8.0
changes only Swift code and uses the binary bridge assets of the
[bridge-v1.7.0 release](https://github.com/ThorFuchs/Swift-Typst/releases/tag/bridge-v1.7.0):

<!-- doc-examples: skip -->
```swift
.package(url: "https://github.com/ThorFuchs/Swift-Typst.git", from: "1.8.0")
```

Use the `SwiftTypst` product from the `Swift-Typst` package. The release
manifest selects a checksum-pinned prebuilt bridge; a supported consumer does
not need Rust or manual linker flags. The bridge ships as two release assets:
on macOS hosts (Xcode, Xcode Cloud, SwiftPM on a Mac) SwiftPM downloads only
`CTypstBridge-apple.zip` with the macOS arm64/x86_64 and iOS device/simulator
variants; other hosts download `CTypstBridge-portable.zip` with the Linux glibc
and musl (arm64/x86_64) and WASI variants. Building for Linux or WASI from a Mac
therefore needs a locally built bridge.

To load [Typst Universe](https://typst.app/universe) packages (`#import "@preview/…"`),
also add the experimental `SwiftTypstUniverse` product. It downloads, checks and
caches the packages a document imports and hands them to a `TypstSession`; the
`SwiftTypst` product itself never accesses the network. See the
[package guide](https://thorfuchs.github.io/Swift-Typst/documentation/swifttypst/packages).

## Compile a document

```swift
import Foundation
import SwiftTypst

let result = try TypstCompiler().compile("= Hello, Typst!")
try result.pdf.write(to: URL(fileURLWithPath: "hello.pdf"))
print("\(result.pageCount) pages; \(result.warnings.count) warnings")
```

Projects may include files, assets and explicit packages without touching the
filesystem or network:

```swift
let project = TypstProject(main: "main.typ", files: [
    "main.typ": .text("#import \"chapter.typ\": title\n= #title"),
    "chapter.typ": .text("#let title = [Hello from Swift]"),
], inputs: ["customer": "Rhoe"])
let result = try TypstCompiler().compile(project)
```

Additional fonts, in-memory Typst packages, fixed/unavailable clocks, PDF
standards, page ranges, PDF creator/identifier metadata and byte limits are
available through the public value types. `TypstError` contains a stable wrapper error code and structured Typst
diagnostics. Source ranges are zero-based, half-open UTF-8 byte offsets;
package paths include their package identity. Warnings accompany successful
PDFs. Page selection in Typst 0.15.1 requires `tagged: false`.

The compiler runs synchronously. In interactive apps schedule it away from the
main actor; independent calls can be made concurrently. The byte limits cover
the sum of supplied file/font bytes and the returned PDF respectively. The
output limit is checked *after* export, and neither limit bounds peak memory or
execution time. Preemptive cancellation, hard resource isolation, network
fetching, system font discovery and a general-purpose sandbox are not provided. Supply all
needed files, packages and fonts explicitly. The pinned bundled set contains
Libertinus Serif, STIX Two text and math, and DejaVu Sans Mono; its license
notices are included in the generated artifact. STIX Two Math is the default
for equations when bundled fonts are enabled. A document's explicit math font
rule takes precedence. New Computer Modern is not bundled: selecting it may
produce a missing-font warning unless the caller supplies the required faces as
a `TypstFontSet` or through `TypstProject.fonts`. Font selection affects layout, Unicode coverage and PDF
text extraction; see [the font investigation](Documentation/FONT-INVESTIGATION.md).
The krilla/resvg provenance and historical font distribution questions remain
documented in [Notices/README.md](Notices/README.md). The release owner's
decision on the remaining krilla risk, scoped to the exact 1.0.0, 1.1.0, 1.2.0, 1.3.0, 1.4.0, 1.5.0, 1.6.0 and 1.7.0
assets (1.8.0 reuses the 1.7.0 assets), is recorded in [RELEASE-RISK-DECISION.md](Documentation/RELEASE-RISK-DECISION.md).

## Editors and live previews

Apps that recompile on every edit should reuse a font set, keep the default
bounded memoization cache, and can locate source blocks in the layout:

```swift
let fonts = try TypstFontSet(fonts: [interRegular, interBold])   // parsed once
let project = TypstProject(main: "main.typ", files: ["main.typ": .text(source)], fonts: fonts)
let token = TypstCancellationToken()                            // token.cancel() from elsewhere
let result = try TypstCompiler().compile(project, options: .init(
    pdf: .init(creationDate: fixedDate, creator: .custom("My App"), identifier: documentID),
    cacheRetention: 10,          // memoized results kept for 10 compiles (default)
    labels: ["vm-src"],          // locate every `<vm-src>` element
    cancellation: token
))
for position in result.positions {   // page, x/y in pt from the top left, metadata value
    print(position.page, position.x, position.y, position.value ?? .null)
}
```

- **Bundled fonts** are parsed once per process; a `TypstFontSet` is parsed once
  and passed by handle instead of being copied into every request.
- **Memory:** after each compile, memoized results unused for `cacheRetention`
  compiles are evicted (default 10, as in the Typst CLI; `nil` disables
  eviction). See the measurements in
  [PRODUCTION-STATUS](Documentation/PRODUCTION-STATUS.md).
- **Cancellation** is cooperative: the token is checked before layout, between
  layout and PDF export, and after export. Layout itself is not interruptible.
- **Determinism:** with a fixed `creationDate` and `identifier`, identical input
  produces identical PDF bytes.

The DocC article *Repeated compilation in editors* has the details.

### Editing sessions and language services

A `TypstSession` keeps one project alive between edits. The same engine that
compiles the preview answers editor queries, so an IDE needs no separate
language server:

```swift
let session = try TypstSession(project)
try session.setSource(text, at: "main.typ")             // incremental reparse
let preview = try session.compile(options: .init(cancellation: token))
let items = try session.completions(at: cursor)         // UTF-8 byte offsets
let hover = try session.hover(at: cursor)               // .code("42"), .text(…)
let target = try session.definition(at: cursor)         // source range or std item
let jump = try session.jump(page: 1, x: 72, y: 120)     // preview click → source
let tokens = try session.semanticTokens()               // parser highlighting
let headings = try session.outline()                    // = Title, level, range
```

See the DocC article *Editing sessions and language services*.

## Local build

Install Swift 6.4.2, Rust 1.94.1 and the desired Rust target. For example, on
Apple Silicon macOS:

```sh
rustup target add aarch64-apple-darwin
python3 Scripts/configure-binary-target.py --local
sh Scripts/build-artifact.sh aarch64-apple-darwin
swift test
swift run --package-path Tests/Consumer Consumer
```

This changes the checked-out manifest to use an ignored local artifact. Restore
`Package.swift` from Git to return to the published binary target. See
[Artifacts/README.md](Artifacts/README.md) for target mappings, provenance,
ZIP packaging and release prerequisites.

## Versioning and API stability

Swift-Typst follows [Semantic Versioning](https://semver.org) since 1.0.0. The
promise covers the public Swift API of `SwiftTypst` and `SwiftTypstUniverse`,
as recorded line by line in [Documentation/API](Documentation/API/README.md)
for Linux and macOS. CI compares the API with these lists and fails on any
difference, and every Swift example in this README and in the DocC
documentation compiles in CI against the public API.

- **Major versions** remove or change public API, or add cases to public
  enums such as `TypstCompletion.Kind`, `TypstPDFStandard`, `TypstJump` or
  `TypstUniverseError`. Exhaustive `switch` statements over them keep
  compiling within a major version.
- **Minor versions** add API. This includes new `TypstError.Code` and
  `TypstFix.Kind` values, which are structs for that reason: give `switch`
  statements over them a `default` case. Updating the pinned Typst version is
  at least a minor version, because output, diagnostics and the accepted
  syntax can change. A new bridge asset alone is a minor or patch version.
- **Patch versions** fix bugs. A security fix can be a patch version even if
  it changes output for affected inputs.
- **Deprecations:** API that is replaced first stays, marked deprecated with
  its replacement, until the next major version.

Not covered: the C functions and JSON of the bridge (internal to the package),
the exact bytes of PDF, SVG and HTML output, the text of diagnostics, and the
scripts in `Scripts/` and `Tools/`. HTML export follows Typst's experimental
HTML support, so its output may change with a Typst update.
`SwiftTypstUniverse` is listed in the API baseline but stays experimental
until 2.0: its API may still change in a minor version, and the changelog
names every such change. The planned changes for 2.0 are in the
[API review](Documentation/API-REVIEW-2.0.md).

## Documentation and project files

- [Documentation website](https://thorfuchs.github.io/Swift-Typst/): examples,
  guides and the [API reference](https://thorfuchs.github.io/Swift-Typst/documentation/swifttypst/)
  of the newest version. How it is built and previewed:
  [Documentation/DOCS-SITE.md](Documentation/DOCS-SITE.md).
- [CHANGELOG.md](CHANGELOG.md): changes per release.
- [Documentation/](Documentation/README.md): current status, measurements and
  release guides, plus the historical design, font and license research.
- [CONTRIBUTING.md](CONTRIBUTING.md): build, test and pull request workflow.
- [SECURITY.md](SECURITY.md): supported versions and how to report a
  vulnerability privately.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md): Contributor Covenant 2.1.

## License

The Swift-Typst source is licensed under [Apache-2.0](LICENSE). Bundled fonts
and transitive components have their own licenses; their notices, the Rust
license inventory and the corresponding krilla source ship inside every bridge
asset and are listed in [Notices/README.md](Notices/README.md).

## Related projects

Independent public libraries in the Swift document and publishing ecosystem. The links describe related capabilities, not mandatory package dependencies.

| Project | Focus |
| --- | --- |
| [Swift-GFM](https://github.com/ThorFuchs/Swift-GFM) | GFM parsing, typed Markdown ASTs, source positions and rendering. |
| [Swift-MD](https://github.com/ThorFuchs/Swift-MD) | Markdown-to-HTML compilation and document export adapters. |
| [Swift-MD-Adapters](https://github.com/ThorFuchs/Swift-MD-Adapters) | Generated SwiftPM distribution of SwiftMD adapters. |
| [Swift-HTML](https://github.com/ThorFuchs/Swift-HTML) | HTML parsing, querying and DOM transformation. |
| [Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) | Source-code tokenization, HTML and native text highlighting. |
| [Swift-KaTeX](https://github.com/ThorFuchs/Swift-KaTeX) | TeX formula rendering and SwiftUI vector PDF artwork. |
| [Swift-Mermaid](https://github.com/ThorFuchs/Swift-Mermaid) | Mermaid diagram rendering and SwiftUI vector PDF/SVG artwork. |
| [Swift-Math-Engine](https://github.com/ThorFuchs/Swift-Math-Engine) | Native mathematical notation, layout and export engine (in development). |
| [SwiftUI-SpeechWaveform](https://github.com/ThorFuchs/SwiftUI-SpeechWaveform) | Native SwiftUI waveform for read-aloud and audio playback. |
