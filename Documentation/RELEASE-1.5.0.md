# Releasing 1.5.0 and `bridge-v1.5.0`

1.5.0 adds heading outlines (`TypstSession.outline(in:)`, `TypstHeading`).
Existing Swift and C APIs are unchanged and source-compatible; Typst stays at
0.15.1. The bridge answers a new session query, `outline`, so both bridge
assets change. The `v1.4.0` tag already contains the Swift API, but its bridge
assets were built before the query existed; 1.5.0 closes that gap.

Lesson from 1.4.0: tag the commit whose bridge the assets were built from.
Merge only this release pull request between building the assets and running
`publish-release.sh`, or rebuild the assets on the merged commit first.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v1.5.0` and their SwiftPM checksums.

Prepared assets: CI run [49747109280](https://github.com/ThorFuchs/Swift-Typst/actions/runs/49747109280) (commit `f100566f1c4e5c59a0f362853b042ab77aa10181`).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `d14fe73a0447e78790ac88f30b427003a65004e4f026f8a8be6cd27451f78e1f` |
| `CTypstBridge-portable.zip` | `43cdf9fc175af49956e3e0fa9a2f849afaa0595d78ea73991aa0a9863d3e65fe` |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

`Rust/Cargo.lock` is unchanged since 1.4.0
(`bf127e22b59f5cc34e55087df44c08df2ee5fc9c58e83ce140d608339e1952f0`), so the
Rust license inventory and the 1.4.0 lockfile extension of the krilla risk
decision apply unchanged; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md), which also records the
asset checksums above.

## Steps for the owner

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

1. Merge the release pull request (lesson from 1.1.0: merge before tagging).
2. Run

       Scripts/publish-release.sh 1.5.0 49747109280

   It downloads the two assets from that CI run,
   checks them against the checksums in `Package.swift` on `main`, creates the
   release `bridge-v1.5.0` on the `main` commit with exactly these two files,
   creates and pushes the annotated tag `v1.5.0` on the same commit, downloads
   the public assets again to compare their checksums, and builds a clean
   consumer that depends on `exact: "1.5.0"`, which must download only
   `CTypstBridge-apple.zip`.
3. Optionally, verify on Linux: a package depending on `exact: "1.5.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.5.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
