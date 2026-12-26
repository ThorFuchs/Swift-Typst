# Contributing to Swift-Typst

Thank you for helping. Bug reports, documentation fixes and focused pull
requests are welcome. For larger changes, such as a new public API or a new
platform, please open an issue first so the design can be agreed on. All
participation is subject to the [Code of Conduct](CODE_OF_CONDUCT.md).

## Repository layout

| Path | Content |
| --- | --- |
| `Sources/SwiftTypst` | Swift API and DocC catalog |
| `Sources/CTypstBridge/include` | C header of the Rust bridge |
| `Rust/` | Rust bridge around Typst 0.15.1 (pinned `Cargo.lock`, bundled fonts) |
| `Tests/` | Swift tests, consumer, stress probe, iOS project, Python tooling tests |
| `Scripts/` | Build, packaging, license and release tooling |
| `Notices/` | Third-party licenses, notices and corresponding source |
| `Documentation/` | Status, measurements and release records ([index](Documentation/README.md)) |

## Toolchain

- Swift 6.4.2 (Xcode 27.2 on macOS)
- Rust 1.94.1 with the targets you build (`rustup target add …`)
- Python 3 for the tooling

## Build and test

```sh
python3 Scripts/configure-binary-target.py --local   # use a locally built bridge
sh Scripts/build-artifact.sh aarch64-apple-darwin    # or another Rust target
cargo test --manifest-path Rust/Cargo.toml --locked
swift test
swift run --package-path Tests/Consumer Consumer
swift run --package-path Tests/Stress -c release Stress
python3 -m unittest discover -s Tests -p 'test_*.py'
```

`SWIFT_TYPST_PROFILE=debug sh Scripts/build-artifact.sh …` builds faster for
local experiments. `--local` edits `Package.swift`; restore it from Git before
committing. Never commit a manifest that points to a local artifact.

The CI workflow builds and tests all nine platform variants, merges them into
the Apple and portable release assets and tests both as SwiftPM dependencies.
A pull request must be green before it is merged.

## Changes

- Keep the Swift API source-compatible within a major version. Document every
  public symbol with DocC comments; `bash Scripts/build-docc.sh` (macOS or Linux)
  fails on warnings.
- The documentation website shows results that example programs produce while
  it is built. Preview it with `bash Scripts/Docs/site.sh`, see
  [Documentation/DOCS-SITE.md](Documentation/DOCS-SITE.md).
- Add tests for every change: Rust unit tests in `Rust/src`, Swift tests in
  `Tests/SwiftTypstTests`.
- Update `CHANGELOG.md` under the unreleased section and, where behaviour or
  measurements change, `README.md`, the DocC articles and
  `Documentation/PRODUCTION-STATUS.md`.
- Do not add Rust dependencies or fonts without discussing it first: every
  addition needs license evidence (`Scripts/collect-license-evidence.py
  --check`) and is part of the release owner's license review.
- Write code, commits and documentation in English. Keep commits small and
  focused, with an imperative subject line.

## Releases

Releases are made by the repository owner. The procedure and its checks are
described in `Artifacts/README.md` and the latest release guide in
`Documentation/`.

By contributing, you agree that your contribution is licensed under the
[Apache License 2.0](LICENSE).
