# Releasing 1.2.0 and `bridge-v1.2.0`

1.2.0 changes only the Apple bridge archives: they are prelinked to export only
the `swift_typst_*` C functions, so an app can link Swift-Typst together with
other Rust-based packages such as Swift-VectorKit and Swift-GraphViz. The Swift
API and Typst 0.15.1 are unchanged.

**Released 12 December 2026:** tags `v1.2.0` and `bridge-v1.2.0` on `26229c0`; the public assets match the checksums below. The rest of this guide records how the release was prepared.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v1.2.0` and their SwiftPM checksums.

Prepared assets: CI run [49011541974](https://github.com/ThorFuchs/Swift-Typst/actions/runs/49011541974) (commit `720c281b88baa5ec610dd80760e59743c6825ec5`).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `1c3195e9cd0e8d07636d0139764005d16c8029895cb4d466ba5076947b3f2a24` |
| `CTypstBridge-portable.zip` | `0cb3bdb4104de0e6ea69eb0b32c003b585a22593e0437135ca8f4ed80cc3ccc1` |

The portable asset is byte-identical to the one in `bridge-v1.1.0`; only the
Apple asset changed. Later runs rebuild the assets; their checksums can
differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

The release owner extended the krilla risk decision to the 1.2.0 assets on
12 December 2026; see [RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md).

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
