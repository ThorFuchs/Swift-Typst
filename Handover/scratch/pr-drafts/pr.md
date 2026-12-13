## Summary

Adds `TypstSession`, an editing session for IDEs such as TypstDocs. Instead of running tinymist as a second engine, the same world that compiles the preview also answers editor queries through the official `typst-ide` crate.

- **Session:** `setSource` reparses incrementally (`Source::replace`). `setFile`, `removeFile` and `setClock` update the project, and `compile(options:export:)` compiles. With `export: false`, only layout runs. A compile works on a snapshot, so updates and queries never wait for it. A stale compile never replaces a newer layout.
- **Language services:** `completions`, `tooltip`, `definition` (span, file or standard library), `jump(page:x:y:)` (preview click to source), `documentPositions` (source to preview) and `semanticTokens` (highlighting from Typst's parser, using the `typ-*` class names). All offsets are UTF-8 bytes.
- **Rust and C:** `session.rs`; `compile_world()` is now shared with the one-shot path, which behaves as before. New `MemoryWorld` mutators and an `IdeWorld` impl. New entry points `swift_typst_session_{create,update,compile,query,free}` in the header.
- **Swift:** request encoding and result decoding are factored out of `TypstCompiler` for reuse. The existing API is unchanged.

### Lockfile and risk decision

`typst-ide` 0.15.1 is Apache-2.0, comes from the same upstream Typst commit as the other `typst` crates, and is the only new package (inventory regenerated: 299 packages). `RELEASE-RISK-DECISION` pins the exact `Cargo.lock`, so the gate now supports scoped `lockfile_extensions`. The owner accepted the new lockfile on 13 December 2026; it is recorded in the JSON and the `.md`.

## Checklist

- [x] Tests added or updated (Rust and/or Swift): 6 Rust tests in `session.rs`, 5 Swift tests in `SessionTests.swift`, and a gate test for lockfile extensions
- [x] `cargo test`, `swift test` and the Python tooling tests pass locally: Rust 17/17 and Swift 38/38 on Linux x86_64. Python tooling tests pass
- [ ] Public API documented; DocC builds without warnings: doc comments and the new article `EditingSessions` are added, but DocC was not built locally
- [x] `CHANGELOG.md` updated (Unreleased 1.3.0)
- [x] README, DocC articles and `Documentation/` updated where behaviour or measurements change
- [x] No new Rust dependency or font, or license evidence added and discussed: `typst-ide` was added, with evidence and the owner's accepted risk decision
- [x] `Package.swift` still points to the published bridge assets (not `--local`). A release needs new bridge assets with the session symbols

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_018L75UrsYZpNqV52kznsbPm
