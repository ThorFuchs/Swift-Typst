# Releasing 2.0.0 and `bridge-v2.0.0`

2.0.0 raises the platform floor to macOS 15 and iOS 18, shared by every
package in the engine portfolio, and rebuilds the Apple bridge for it. This is
a breaking change for apps that support macOS 14 or iOS 17, hence the major
version. The Swift API and Typst 0.15.1 are unchanged.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v2.0.0` and their SwiftPM checksums.

Prepared assets: CI run _to be filled in_ (commit _to be filled in_).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | _to be filled in_ |
| `CTypstBridge-portable.zip` | _to be filled in_ |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

The release owner extended the krilla risk decision to the 2.0.0 assets on
13 December 2026; see [RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md).

## Steps for the owner

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

1. Merge the release pull request (lesson from 1.1.0: merge before tagging).
2. Run

       Scripts/publish-release.sh 2.0.0 <CI run>

   It downloads the two assets from that CI run, checks them against the
   checksums in `Package.swift` on `main`, creates the release `bridge-v2.0.0`
   on the `main` commit with exactly these two files, creates and pushes the
   annotated tag `v2.0.0` on the same commit, downloads the public assets again
   to compare their checksums, and builds a clean consumer that depends on
   `exact: "2.0.0"`, which must download only `CTypstBridge-apple.zip`.
3. Optionally, verify on Linux: a package depending on `exact: "2.0.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v2.0.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
