# Releasing 1.2.0 and `bridge-v1.2.0`

1.2.0 changes only the Apple bridge archives: they are prelinked to export only
the `swift_typst_*` C functions, so an app can link Swift-Typst together with
other Rust-based packages such as Swift-VectorKit and Swift-GraphViz. The Swift
API and Typst 0.15.1 are unchanged.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v1.2.0` and their SwiftPM checksums.

Prepared assets: CI run _to be filled in_ (commit _to be filled in_).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | _to be filled in_ |
| `CTypstBridge-portable.zip` | _to be filled in_ |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Before publishing

The krilla risk decision must be extended to 1.2.0 by the owner; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md). Record the decision date
there and remove "pending" from the heading before step 2 below.

## Steps for the owner

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

1. Merge the release pull request (lesson from 1.1.0: merge before tagging).
2. Run

       Scripts/publish-release.sh 1.2.0 <CI run>

   It downloads the two assets from that CI run, checks them against the
   checksums in `Package.swift` on `main`, creates the release `bridge-v1.2.0`
   on the `main` commit with exactly these two files, creates and pushes the
   annotated tag `v1.2.0` on the same commit, downloads the public assets again
   to compare their checksums, and builds a clean consumer that depends on
   `exact: "1.2.0"`, which must download only `CTypstBridge-apple.zip`.
3. Optionally, verify on Linux: a package depending on `exact: "1.2.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.2.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
