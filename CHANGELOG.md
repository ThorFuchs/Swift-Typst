# Changelog

All notable changes to Swift-Typst. Versions refer to the Swift package; the
prebuilt bridge is published under a matching `bridge-v…` release tag.

## 1.8.1 (bridge `bridge-v1.8.1`)

The Swift API, the C API and Typst 0.15.1 are unchanged. The bridge changes, so
both assets are new.

### Fixed

- Deeply nested documents, values and SVG images no longer end the app. Typst
  ran on the stack of the calling thread, which has only 512 KiB in Swift
  concurrency and GCD threads on Apple platforms. An overflow there ends the
  process and can't be caught. Every call that runs Typst now gets a 64 MiB
  stack on the same thread; only the used part takes memory. WASI is unchanged:
  its host sets the stack size.

### Documentation

- [ProjectsAndResources](Sources/SwiftTypst/SwiftTypst.docc/ProjectsAndResources.md)
  lists the entries an app's privacy manifest needs for Swift-Typst.
- The [documentation website](https://thorfuchs.github.io/Swift-Typst/) has a
  landing page that shows what the package does, with code that ran and the
  results it gave, and documents `SwiftTypstUniverse` as well. It is built from
  the newest version instead of `main`. Addresses of the `SwiftTypst` reference
  are unchanged. See [DOCS-SITE.md](Documentation/DOCS-SITE.md).

## 1.8.0 (bridge `bridge-v1.7.0`, unchanged)

Steps H1 and H2 of the [API review before 2.0](Documentation/API-REVIEW-2.0.md):
tooling, and the new names and types beside the old ones. Everything is
additive and source-compatible; old names are deprecated and stay until 2.0.
Swift only: the bridge, its C API, `Rust/Cargo.lock` and Typst 0.15.1 are
unchanged, so 1.8.0 uses the `bridge-v1.7.0` assets and has no bridge release
of its own.

### Added (API)

- `TypstSourceMap` converts the UTF-8 offsets of every Swift-Typst result to
  UTF-16 offsets (text views, `NSRange`) and to LSP line/column positions and
  back (G1).
- `TypstSession.apply(_:)` with `TypstSession.Update` applies several file and
  package changes at once; if one is invalid, none is applied (G3).
- `TypstProject.inputs`: `sys.inputs` belong to the project now (D1). The new
  `TypstSession.init(_:clock:limits:)` takes only what a session uses.
- Ranges as values (C1, A4): `TypstSemanticToken.range`, `TypstHeading.range`
  and `titleRange`, `TypstCompletions.replacementRange` (with `cursor`),
  `TypstFix.Edit.range`, `TypstSourceRange.offsets`.
- `TypstLabelPosition.position` (C6).
- Public initializers for `TypstSourceRange`, `TypstDiagnostic`,
  `TypstDiagnostic.Note` and `TypstDocumentPosition`; `Hashable` for these and
  for `TypstDiagnostic.Severity` (C4).

### Deprecated

| Old (1.7) | New (1.8) |
|---|---|
| `TypstCompiler.compilePDF(_:options:)` (both), `TypstPDFResult` | `compile(_:options:)`, `TypstCompileResult` (B1) |
| `TypstSession.tooltip(in:at:side:)`, `TypstTooltip` | `hover(in:at:side:)`, `TypstHover` (A2) |
| `TypstSession.documentPositions(in:at:)` | `previewPositions(in:at:)` (A1) |
| `TypstFontSet(data:)` | `TypstFontSet(fonts:)` (A3) |
| `TypstSession.init(_:options:)` | `TypstSession.init(_:clock:limits:)` with `TypstProject.inputs` (D1) |
| `TypstCompileOptions(inputs:…)` | `TypstProject(…, inputs:)`; `TypstCompileOptions(clock:…)` (D1) |

`TypstSession.init(_:options:)` now needs its `options:` argument;
`TypstSession(project)` calls the new initializer. Inputs from
`TypstProject.inputs` and `TypstCompileOptions.inputs` are merged; a key with
two different values throws `invalidRequest`.

### Changed

- `CTypstBridge` is imported `internal` (G8): its C functions can't leak into
  client code.

### Added (tooling)

- Public API baseline: `Tools/API/api.py` records the public API of
  `SwiftTypst` (566 lines with 1.8.0) and `SwiftTypstUniverse` (127 lines) per platform
  in `Documentation/API`. CI fails on any difference and on public
  declarations without documentation of their parameters, result or errors.
- `Scripts/doc-examples.py` compiles every Swift example of the README, the
  DocC catalogs and the documentation comments against the public API; CI
  runs it on Linux. `Tests/test_api_tools.py` covers both tools.
- README section "Versioning and API stability": what major, minor and patch
  versions may change, what the promise does not cover, and that
  `SwiftTypstUniverse` stays experimental until 2.0.

### Documentation

- 77 documentation comments now name their parameters, results and errors.
- Two DocC examples that did not compile are self-contained now
  (`RepeatedCompilation`, `Packages`).
- `TypstUniverse.vendoredPackage(_:in:limits:)` is documented as public by
  accident; it becomes internal in 2.0.

## 1.7.0 (bridge `bridge-v1.7.0`)

Adds one-click fixes for diagnostics and HTML export to sessions. Existing
APIs are unchanged and source-compatible. The bridge answers the new session
queries `fixes` and `html`, so both bridge assets change; the C API is
unchanged.

### Added

- `TypstSession.fixes(for:)` and `TypstFix`: one-click fixes for a
  diagnostic, as edits with a title, a stable kind and at most one preferred
  fix. Covers misspelled variables, functions and named arguments (closest
  name in scope or parameter), unknown font families (closest installed
  family), references to missing labels (closest label of the last layout),
  numbers without a unit, expressions that need `context`, unknown names in
  math (`#`, `std.`, separate letters, quotes), stray `#` in code, `#` in
  markup that starts code, and `!`, `&&`, `||`, `~=`. Bridge: new session
  query `fixes`; the C API is unchanged.
- HTML export: `TypstSession.html(pretty:)` and `TypstHTMLDocument`, through
  Typst 0.15.1's experimental HTML export (`typst-html`, already in the
  lockfile through `typst`, now a direct dependency). Equations become
  MathML, and the `html` module is available for this export only, so paged
  compiles are unchanged. Compile errors throw `TypstError` with the
  diagnostics; the upstream "experimental" warning is left out.
  Bridge: new session query `html`; the C API is unchanged.

## 1.6.0 — 18 December 2026 (bridge `bridge-v1.6.0`)

Adds SVG export and a label list to sessions, and template and package
browser support to SwiftTypstUniverse. Existing APIs are unchanged and
source-compatible. The bridge answers the new session queries `svg` and
`labels` and returns the `[template]` section when unpacking, so both bridge
assets change; the C API is unchanged.

### Added

- SVG export from a session's last layout: `TypstSession.svg(page:renderBleed:)`,
  `svgPages(renderBleed:)` and `mergedSVG(gap:renderBleed:)`, via `typst-svg`
  0.15.1. The crate was already in the lockfile through `typst-html`; it is now
  a direct dependency of the bridge, so the set of Rust packages is unchanged.
- `TypstSession.labels()` and `TypstLabel`: the labels of the last layout with
  their detail text, then the bibliography keys, from `typst-ide`'s
  `analyze_labels`. Needs a bridge with the `labels` and `svg` queries
  (the next `bridge-v…` release).
- `TypstPackageArchive.Unpacked.template` and `TypstPackageArchive.Template`:
  the `[template]` section of a template package's `typst.toml`, and
  `Manifest.keywords`, `categories` and `disciplines`. Bridge: the unpack
  reply also carries `template`; the C API is unchanged. With an older
  bridge `template` is `nil`.
- SwiftTypstUniverse: `TypstUniversePackageInfo` carries authors, keywords,
  categories, disciplines, repository, homepage, compiler, `template` and
  `updated` from the index, plus `matches(_:)` for search.
  `TypstUniverse.latestPackages(refresh:)`, `templates(refresh:)`,
  `versions(of:)` and `thumbnailURL(for:small:)` for package browsers.
- `TypstUniverse.project(fromTemplate:)` and `TypstTemplateProject`: the
  files of a new project made from a template, as `typst init` makes them.
  The template section is kept in the cache record, so this works offline.
- `TypstUniverse.copy(_:into:)` embeds a package in a folder with the CLI
  layout; `resolve(_:vendored:maximumRounds:progress:)` searches such folders
  first. `TypstPackageCache.package(_:limits:)`, `downloadedPackages()` and
  `packages(in:)` read and list packages.
- `TypstUniverseError.notATemplate(_:)`.

## 1.5.0 — 16 December 2026 (bridge `bridge-v1.5.0`)

Adds heading outlines. Existing APIs are unchanged and source-compatible.

### Fixed

- The `v1.4.0` tag already contains `TypstSession.outline(in:)`, but the
  `bridge-v1.4.0` assets were built before it and answer the `outline` query
  with an error. With 1.5.0 the bridge supports it.

### Added

- `TypstSession.outline(in:)` and `TypstHeading`: the markup headings of a
  source (`= Title`) in order, with level, plain-text title, UTF-8 ranges of
  the heading and its text, and the label that follows it. Comes from the
  parser alone, so it works before the first compile and in sources with
  errors. Headings created by code (`#heading[...]`) are not listed. Bridge:
  new session query `outline`; the C API is unchanged.

## 1.4.0 — 16 December 2026 (bridge `bridge-v1.4.0`)

Reports and accepts packages, as the base for the separate
`SwiftTypstUniverse` product. The core still does no network or file access.
Existing APIs are unchanged and source-compatible.

### Added

- Missing packages: when a document imports a package that wasn't supplied,
  `TypstError.missingPackages` (and `TypstCompileResult.missingPackages`)
  lists it as a `TypstPackageSpec`. The engine reports "package not found"
  instead of "file not found" for these imports.
- `TypstSession.setPackage(_:)`, `removePackage(_:)` and
  `setPackageIndex(_:)` (package list for `#import "@` completions).
- `TypstPackageArchive.unpack(_:expecting:limits:)`: unpacks a Universe
  `.tar.gz` in memory with its own tar reader. Rejects links, devices, unsafe
  paths, oversized archives and mismatched manifests, checks the minimum
  compiler version and returns the manifest and the archive's SHA-256.
- `TypstPackageSpec`, `TypstPackageVersion`, `TypstPackageIndexEntry`.
- C API: `swift_typst_package_unpack`; session updates `setPackage`,
  `removePackage` and `setPackageIndex`.

- `SwiftTypstUniverse`, a second, experimental library product that provides
  Typst Universe packages to sessions. `TypstUniverse.resolve(_:)` compiles,
  provides every missing package (also packages imported by packages) and
  compiles again. Packages are cached in the Typst CLI's layout, downloads are
  limited to 32 MiB and checked by `TypstPackageArchive`, and
  `TypstPackageLock` records each archive's SHA-256 so a changed archive is
  rejected later. Policies: `.online`, `.cacheOnly`,
  `.preferCache(maximumIndexAge:)`. The package index is cached with its
  `ETag` and feeds `setPackageIndex(_:)`. Downloads use `URLSession`
  (`FoundationNetworking` on Linux); on WASI the caller passes a transport.
- Weekly workflow `universe-live.yml` resolves real packages from
  packages.typst.org; ordinary test runs never use the network.

### Dependencies

- The bridge now names `flate2`, `toml` and `ecow` directly. All three were
  already in `Cargo.lock` through Typst, so no new crate or license is added.

## 1.3.0 — 14 December 2026 (bridge `bridge-v1.3.0`)

Adds editing sessions with language services. Existing APIs are unchanged and
source-compatible.

### Added

- `TypstSession`: a long-lived project for editors. `setSource(_:at:)`
  reparses only the changed part of a file, `setFile`, `removeFile` and
  `setClock` update the project, and `compile(options:export:)` compiles the
  current state; with `export: false` only layout runs.
- Language services on the same session, with no second engine:
  `completions(in:at:explicit:)`, `tooltip(in:at:side:)`,
  `definition(in:at:side:)`, `jump(page:x:y:)` (click in the preview to
  source), `documentPositions(in:at:)` (source to preview) and
  `semanticTokens(in:)` (highlighting from Typst's parser). Offsets are UTF-8
  byte offsets.
- Updates and queries don't wait for a running compile; a compile works on a
  snapshot of the sources, and queries use the layout of the last successful
  compile.
- C API: `swift_typst_session_create`, `_update`, `_compile`, `_query` and
  `_free`.

### Dependencies

- Adds `typst-ide` 0.15.1 (Apache-2.0, from the same upstream Typst release
  as the other `typst` crates). It is the only new crate in `Cargo.lock`; the
  Rust license inventory now covers 299 packages. The release owner extended
  the krilla risk decision to the new lockfile on 13 December 2026
  (`Documentation/RELEASE-RISK-DECISION.md`).

## 1.2.0 — 12 December 2026 (bridge `bridge-v1.2.0`)

The Swift API and the Typst compiler are unchanged from 1.1.0; only the
prebuilt bridge archives change. Use 1.2.0 to link Swift-Typst into an app
together with other Rust-based packages.

### Changed

- Apple bridge archives are prelinked to export only the `swift_typst_*`
  C functions (`Scripts/prelink-apple.sh`). The Rust standard library and all
  dependencies become private symbols, so an app can link Swift-Typst together
  with other Rust-based packages such as Swift-VectorKit; before, the link
  failed with duplicate symbols like `_rust_eh_personality`. The build fails if
  the exported symbols differ from the header. Linux and WASI archives are
  unchanged.
- The prelinking falls back to linking the extracted archive members when a
  linker skips part of the archive, as the default Xcode of the macOS 26 Intel
  runner image did.

## 1.1.0 — 11 December 2026 (bridge `bridge-v1.1.0`)

The Swift API is source-compatible with 1.0.0. Existing calls compile and
behave as before, except that the memoization cache is now bounded by default
(see *Changed*).

### Added

- `TypstFontSet(data:)`: font files parsed once, `Sendable`, comparable by
  content (`digest`, `faceCount`, `byteCount`). Pass it as
  `TypstProject(main:files:packages:fonts:useBundledFonts:)` or set
  `TypstProject.fontSet`. Its bytes are no longer copied into every compile
  request; identical font files are shared process-wide by SHA-256 while in use.
- `TypstCompiler.compile(_:options:) -> TypstCompileResult` with `pdf`,
  `pageCount`, `documentPageCount`, `warnings` and `positions`.
  `TypstCompileOptions.labels` selects labels to locate; each
  `TypstLabelPosition` has `label`, one-based `page`, `x`/`y` in points from the
  top-left page corner and, for `#metadata(…) <label>`, the metadata `value` as
  `TypstJSON` (`decodeValue(as:)` decodes it into a `Decodable` type).
- `TypstCancellationToken` and `TypstCompileOptions.cancellation`: cooperative
  cancellation, checked before layout, between layout and PDF export, and after
  export. Layout is not interruptible. Cancelled calls throw
  `TypstError.Code.cancelled`.
- `TypstCompileOptions.cacheRetention` (default `10`).
- `TypstPDFOptions.creator` (`TypstPDFCreator`: `.automatic`, `.omitted`,
  `.custom(String)`) and `TypstPDFOptions.identifier` for the PDF document ID.
- C bridge: `swift_typst_compile_with`, `swift_typst_font_set_*` and
  `swift_typst_cancellation_*`. `swift_typst_compile` remains available.
- DocC article *Repeated compilation in editors*.
- `Tests/Stress`: 600 distinct revisions with a resident-memory check, plus
  `benchmark` and `revisions` modes. Rust unit tests now run in CI.

### Changed

- Memory: after each compile, Typst's process-wide memoization cache evicts
  entries unused for `cacheRetention` compiles, as `typst-cli` does. Resident
  memory no longer grows with the number of distinct revisions. Set
  `cacheRetention: nil` for the unbounded 1.0 behaviour.
- Performance: the bundled fonts and their font book are parsed once per
  process instead of on every call; the standard library is reused for
  consecutive compiles with the same inputs. Small documents compile in about
  0.6 ms instead of 2.5 ms, edits of a 60-block document in 4.6 ms instead of
  7.0 ms (Linux x86_64). 1,000 distinct revisions stay at 65 MB resident
  instead of growing to 920 MB.
- Release profile: fat LTO, a single codegen unit and a staticlib-only crate
  (`panic = "unwind"` is kept for the FFI boundary). macOS arm64 bridge archive
  132.5 → 53.4 MB, linked Release consumer 49.1 → 40.3 MB, iOS Release app
  binary 48.2 → 39.8 MB at unchanged speed. See PRODUCTION-STATUS.
- Distribution: the bridge is split into `CTypstBridge-apple.zip` (macOS
  arm64/x86_64, iOS device and simulator arm64) and `CTypstBridge-portable.zip`
  (Linux glibc and musl arm64/x86_64, WASI). `Package.swift` selects the Apple
  asset on macOS hosts, so Xcode and Xcode Cloud download 79 MiB instead of the
  406 MB all-platform archive. Building for Linux or WASI on a Mac requires a
  locally built bridge.
- Tooling: `Scripts/make-release-assets.py` builds both assets with
  `SHA256SUMS`; `Scripts/configure-binary-target.py` configures both
  declarations (`--release-tag`, `--apple-…`/`--portable-…`, `--local`);
  `Scripts/report-sizes.sh` records archive and linked Release binary sizes.

## 1.0.0 — 19 November 2026 (bridge `bridge-v1.0.0`)

Initial release: synchronous in-memory Typst 0.15.1 to PDF compiler for
macOS, iOS, Linux and WASI with structured diagnostics, packages, fonts, PDF
standards, page selection and byte limits.
