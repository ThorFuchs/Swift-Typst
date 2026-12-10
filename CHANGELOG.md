# Changelog

All notable changes to Swift-Typst. Versions refer to the Swift package; the
prebuilt bridge is published under a matching `bridge-v…` release tag.

## 1.1.0 — unreleased (bridge `bridge-v1.1.0`)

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
  consecutive compiles with the same inputs.
- Release profile: fat LTO and a single codegen unit (`panic = "unwind"` is
  kept for the FFI boundary). See PRODUCTION-STATUS for measured sizes.
- Distribution: the bridge is split into `CTypstBridge-apple.zip` (macOS
  arm64/x86_64, iOS device and simulator arm64) and `CTypstBridge-portable.zip`
  (Linux glibc and musl arm64/x86_64, WASI). `Package.swift` selects the Apple
  asset on macOS hosts, so Xcode and Xcode Cloud no longer download the
  406 MB all-platform archive. Building for Linux or WASI on a Mac requires a
  locally built bridge.
- Tooling: `Scripts/make-release-assets.py` builds both assets with
  `SHA256SUMS`; `Scripts/configure-binary-target.py` configures both
  declarations (`--release-tag`, `--apple-…`/`--portable-…`, `--local`);
  `Scripts/report-sizes.sh` records archive and linked Release binary sizes.

## 1.0.0 (bridge `bridge-v1.0.0`)

Initial release: synchronous in-memory Typst 0.15.1 to PDF compiler for
macOS, iOS, Linux and WASI with structured diagnostics, packages, fonts, PDF
standards, page selection and byte limits.
