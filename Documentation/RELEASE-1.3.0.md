# Releasing 1.3.0 and `bridge-v1.3.0`

1.3.0 adds editing sessions with language services (`TypstSession`, built on
upstream `typst-ide` 0.15.1). Existing Swift and C APIs are unchanged and
source-compatible; Typst stays at 0.15.1. The bridge exports five new C
functions (`swift_typst_session_*`), so both bridge assets change.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v1.3.0` and their SwiftPM checksums.

Prepared assets: CI run __RUN__ (commit `__COMMIT__`).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `__APPLE__` |
| `CTypstBridge-portable.zip` | `__PORTABLE__` |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

`Rust/Cargo.lock` gains one package, `typst-ide` 0.15.1 (Apache-2.0, same
upstream Typst commit and LICENSE/NOTICE as the other `typst` crates); the Rust
license inventory covers 299 packages. The release owner extended the krilla
risk decision to this lockfile for 1.3.0 on 13 December 2026; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md), which also records the
asset checksums above.

## Steps for the owner

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

1. Merge the release pull request (lesson from 1.1.0: merge before tagging).
2. Run

       Scripts/publish-release.sh 1.3.0 <CI run>

   It downloads the two assets from that CI run, checks them against the
   checksums in `Package.swift` on `main`, creates the release `bridge-v1.3.0`
   on the `main` commit with exactly these two files, creates and pushes the
   annotated tag `v1.3.0` on the same commit, downloads the public assets again
   to compare their checksums, and builds a clean consumer that depends on
   `exact: "1.3.0"`, which must download only `CTypstBridge-apple.zip`.
3. Optionally, verify on Linux: a package depending on `exact: "1.3.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.3.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
