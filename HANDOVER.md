# Handover: Swift-Typst (and TypstDocs language services)

State as of 13 December 2026. Branch `handover/swift-typst` in this repo equals
`claude/session-api` (PR #6). Nothing here is merged to `main` by this handover.

Owner: ThorFuchs. The owner writes German; commits, code and docs are in English.
The owner tags and publishes releases; an agent never tags or releases.

## 1. Goal and context

Swift-Typst embeds Typst 0.15.1 (Rust 1.94.1 staticlib bridge, Swift 6.4.2
wrapper) for the owner's apps: "Markdocs" (formerly View Markdown) and the new
Typst editor "TypstDocs".

Work done in this line, in order:

| Item | Content | Status |
|---|---|---|
| T-1 | Release profile: fat LTO, `codegen-units = 1`, staticlib-only crate; split assets `CTypstBridge-apple.zip` / `CTypstBridge-portable.zip` | released 1.1.0 |
| T-2 | `comemo::evict` after each compile, `TypstCompileOptions.cacheRetention` (default 10) | released 1.1.0 |
| T-3 | `TypstFontSet` (fonts parsed once, passed by handle), shared bundled fonts | released 1.1.0 |
| P1 | Label positions (`labels`, `TypstLabelPosition`), `TypstCancellationToken` | released 1.1.0 |
| P2 | PDF `creator` / `identifier` overrides | released 1.1.0 |
| 1.2.0 | Prelinked Apple archive (only `swift_typst_*` exported), done by another session | released, tags `v1.2.0`/`bridge-v1.2.0` on `26229c0` |
| Hygiene | CONTRIBUTING, SECURITY, CoC, issue forms, PR template (PR #3) | merged |
| **Session API** | `TypstSession` + typst-ide language services (PR #6) | **open, ready for review** |

Why the session API: TypstDocs (private repo `ThorFuchs/TypstDocs`), a native
macOS/iPadOS 27 Typst IDE (editor left, live PDF preview right), needs
completion, hover, go-to-definition and click-to-source. The owner decided
against tinymist (second engine, Typst fork, ~700 crates) and for our own
services on typst-ide, so one engine serves preview and language features
("Ja, mach den Eigenbau, starte mit der Sitzungs-API").

## 2. Done (PR #6, branch `claude/session-api`, commits `cca5a4e`, `2dcdd5f`)

- `Rust/src/session.rs` (new): `Session { Mutex<State{world, revision, document, document_revision}> }`.
  - `update(json, blob)`: atomic batch of `setSource` (incremental `Source::replace`), `setFile`, `removeFile`, `setClock`.
  - `compile(options, token)`: clones the world (cheap, all `Arc`), compiles outside the lock, keeps the newest `PagedDocument`; options: `pdf`, `export` (false = layout only), `cacheRetention`, `labels`, `clock`.
  - `query(json)`: `complete`, `tooltip`, `definition`, `jumpFromClick`, `jumpFromCursor`, `semanticTokens` via `typst_ide` and `typst::syntax::highlight`. Offsets are UTF-8 bytes. Completion kind flattened (`symbol` separate field).
  - 6 Rust tests.
- `Rust/src/lib.rs`: `run()` now calls `compile_world(world, pdf, labels, export, token) -> (CompileResult, Option<PagedDocument>)`; C functions `swift_typst_session_{create,update,compile,query,free}`.
- `Rust/src/world.rs`: `MemoryWorld` is `Clone`; mutators `project_file`, `project_source`, `set_source`, `set_file`, `remove_file`, `set_clock`; `impl typst_ide::IdeWorld`.
- `Rust/Cargo.toml` / `Cargo.lock`: `typst-ide = "=0.15.1"` (only new crate).
- `Sources/CTypstBridge/include/typst_bridge.h`: session declarations.
- `Sources/SwiftTypst/TypstSession.swift` (new): `TypstSession` and result types `TypstCompletions`, `TypstCompletion`, `TypstTooltip`, `TypstDefinition`, `TypstJump`, `TypstDocumentPosition`, `TypstSemanticToken`, `TypstCursorSide`. Inputs are fixed per session; `compile` throws if different non-empty inputs are passed.
- `Sources/SwiftTypst/TypstCompiler.swift`: request encoding / result decoding factored into internal statics (`encodeRequest`, `pdf`, `encode`, `metadata`, `compileResult`, `clock`, `seconds`). Public API unchanged.
- `Tests/SwiftTypstTests/SessionTests.swift`: 5 tests.
- DocC: `SwiftTypst.docc/EditingSessions.md`, topics in `SwiftTypst.md`; README section "Editing sessions and language services"; CHANGELOG "Unreleased (1.3.0)".
- License: `Notices/Rust/inventory.json` regenerated (299 packages; typst-ide uses the same upstream Typst LICENSE/NOTICE).
- Risk decision: `Scripts/public_release_check.py` gained `accepted_lockfiles()` (scoped `lockfile_extensions`; only `"accepted"` with a date counts). `Documentation/RELEASE-RISK-DECISION.{json,md}`: extension for the new lockfile, **accepted by the owner on 13 Dec 2026** (explicitly asked in chat). Test `test_lockfile_extensions_need_an_accepted_decision`.

## 3. Open / next steps

1. **PR #6:** CI was still running at handover (Linux/WASI/musl in progress,
   macOS/iOS/DocC queued). Check `gh api repos/ThorFuchs/Swift-Typst/commits/2dcdd5f/check-runs`.
   DocC was not built locally; watch the "Build DocC reference" job for warnings.
   The old session deleted its CI check-in reminder and unsubscribed from PR #6
   and Swift-Highlight PR #22; nothing watches them now. First step for the new
   session: check CI on `2dcdd5f` and subscribe to both PRs if they should be watched.
   **CI result on `2dcdd5f` (checked 13 Dec, 21:05 UTC):** Linux gnu/musl (x86_64, arm64)
   and WASI green. **"Build DocC reference" failed:** DocC treats missing parameter docs
   as errors ("Parameter 'path' is missing documentation", "Parameter 'offset' …"), so the
   new `TypstSession` methods (`setSource`, `setFile`, `completions`, `tooltip`,
   `definition`, `jump`, `documentPositions`, `semanticTokens`, …) need `- Parameters:`
   blocks. macOS, iOS and the asset/combine jobs were cancelled (not failed); re-run
   after the DocC fix. Scratch material from the old container is archived in
   `Handover/scratch/` (this branch only).
2. **Release 1.3.0 (owner):** new bridge assets with session symbols, bump
   `Package.swift` URLs/checksums, release notes, extend risk-decision doc with asset checksums.
   The current `bridge-v1.2.0` binary does NOT contain `swift_typst_session_*`.
3. **TypstDocs** (`/home/user/typstdocs`, branch `claude/app-skeleton` → `handover/swift-typst`):
   - Replace the tinymist `ProcessLanguageServer` with an in-process server backed by `TypstSession`
     (Swift `TypstLanguageServer` mapping LSP ↔ session; preview uses the same session instead of `TypstCompiler`).
   - Rewrite `Documentation/ARCHITECTURE.md` (still describes tinymist).
   - Depend on Swift-Typst 1.3.0 (or `branch:` while unreleased; needs a local bridge on Linux).
   - Verify on a Mac: SwiftUI 27 document API compiles, autosave/undo works (autosave only triggers when undo actions are registered).
4. **Swift-LSP** (no changes yet): server-side JSON-RPC dispatcher, client-side completion/hover/definition requests.
5. **Swift-Highlight:** completion popup and hover UI in `CodeEditor`; PR #22 (Typst grammar) is green and mergeable.
6. Unanswered owner question: doc gaps on `main` (CHANGELOG 1.2.0 still "unreleased", SECURITY.md lists 1.1.x, Documentation index lacks RELEASE-1.2.0.md, PRODUCTION-STATUS lacks 1.2.0 and says 298 packages).

## 4. Known issues and decisions

- **typst-ide instead of tinymist:** one engine, +1 crate, no fork. tinymist was proven in-process in a spike (byte-pipe transport) but rejected.
- **Snapshots instead of holding the lock while compiling:** queries/updates stay responsive while typing; a stale compile never replaces a newer layout (`document_revision`).
- **UTF-8 byte offsets** at the API boundary (as `TypstDiagnostic`); editors convert (TypstDocs has `SourceOffsets.swift`).
- **Semantic tokens:** leaves inherit the innermost tagged ancestor, adjacent equal tags merge, spaces skipped; tag names = Typst HTML classes without `typ-`.
- **Risk decision is bound to the exact `Cargo.lock`.** Any further dependency change needs a new `lockfile_extensions` entry and the owner's explicit acceptance.
- **TypstDocs CI is blocked by GitHub billing** (private repo: "recent account payments have failed or your spending limit needs to be increased"); its SwiftUI code is uncompiled. Owner action.
- `Package.swift` must point to published assets in commits; use `--local` only temporarily.

## 5. Build and test

Prerequisites: Rust 1.94.1 (`rust-toolchain`), Swift 6.4.2 (Linux: `/opt/swift/swift-6.4.2-RELEASE-ubuntu24.04/usr/bin`), Python 3.

```sh
# Rust
cd Rust && cargo test --locked && cd ..

# Swift against a locally built bridge (Linux x86_64 shown)
cp Package.swift /tmp/Package.swift.orig
python3 Scripts/configure-binary-target.py --local
SWIFT_TYPST_PROFILE=debug sh Scripts/build-artifact.sh x86_64-unknown-linux-gnu
swift test
cp /tmp/Package.swift.orig Package.swift   # never commit the --local manifest

# Python tooling and release gate
python3 -m unittest discover -s Tests -p 'test_*.py' -v

# License evidence (after any dependency change)
(cd Rust && cargo metadata --locked --format-version 1) | python3 Scripts/collect-license-evidence.py --check
# regenerate: rm -rf Notices/Rust && (cd Rust && cargo metadata --locked --format-version 1) | python3 Scripts/collect-license-evidence.py
```

Results at handover (Linux x86_64): Rust 17/17, Swift 38/38, Python 6/6 files OK.

## 6. Other repositories

| Repo | Branch | State |
|---|---|---|
| `ThorFuchs/Swift-Highlight` | `handover/swift-typst` (= `claude/typst-grammar`, PR #22) | Typst grammar (`Sources/HighlightKit/Languages/Typst.swift`, registered in `LanguageCatalog`, 7 tests in `TypstTests.swift`, README/CHANGELOG). 382 tests green, PR CI green. |
| `ThorFuchs/TypstDocs` (private) | `handover/swift-typst` (= `claude/app-skeleton`) | App skeleton: `Package.swift` (macOS/iOS 27; Swift-Typst ≥1.2.0, Swift-Highlight branch `claude/typst-grammar`, Swift-LSP rev `3d37b3d`), `TypstDocsKit` (`PreviewCompiler`, `SourceOffsets`, `LanguageService` (tinymist, to be replaced), UI: `DocumentModel`, `PDFPreview`, `TypstDocumentView`, `TypstDocument` on the SwiftUI 27 `Document`/`DocumentReader`/`DocumentWriter` API), `App/TypstDocsApp.swift`, `project.yml` (XcodeGen), CI workflow. 5 Linux tests green; Apple parts uncompiled. |
| `ThorFuchs/Swift-LSP` | none | Read only, no changes. TypstDocs pins revision `3d37b3d`. |
