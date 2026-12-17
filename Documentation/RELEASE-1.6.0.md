# Releasing 1.6.0 and `bridge-v1.6.0`

1.6.0 adds SVG export and the label list to `TypstSession`
(`svg(page:renderBleed:)`, `svgPages`, `mergedSVG`, `labels()`), and template
and package browser support to SwiftTypstUniverse (index metadata,
`project(fromTemplate:)`, `copy(_:into:)`, `resolve(_:vendored:…)`). Existing
Swift and C APIs are unchanged and source-compatible; Typst stays at 0.15.1.
The bridge answers the new session queries `svg` and `labels` and returns the
`[template]` section when unpacking, so both bridge assets change.

Lesson from 1.4.0: tag the commit whose bridge the assets were built from.
Merge only this release pull request between building the assets and running
`publish-release.sh`, or rebuild the assets on the merged commit first.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v1.6.0` and their SwiftPM checksums.

Prepared assets: CI run [49933432589](https://github.com/ThorFuchs/Swift-Typst/actions/runs/49933432589) (commit `2636cbceac4022102a565a6697ca45daf404880f`).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `32017a092e94ee3506b17fb494c568305e1dc6e725921d489f2ebddfc97c8bf3` |
| `CTypstBridge-portable.zip` | `a2142ac12dd276f0d8f9519134189e2ee36807317dbe0bfbcb79c9e48c1946f8` |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

`Rust/Cargo.lock` changed since 1.5.0 by one dependency edge on `typst-svg`
(`6b0ffaa81801afe2ffbdc70fa2284fb07edc42f843ce736027165a03ed007ef4`); no
package or version was added. The owner accepted the 1.6.0 lockfile extension
of the krilla risk decision on 16 December 2026; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md), which also records the
asset checksums above.

## Steps for the owner

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

1. Merge the release pull request (lesson from 1.1.0: merge before tagging).
   Merge nothing else in Swift-Typst until step 2 is done.
2. Run

       Scripts/publish-release.sh 1.6.0 49933432589

   It downloads the two assets from that CI run,
   checks them against the checksums in `Package.swift` on `main`, creates the
   release `bridge-v1.6.0` on the `main` commit with exactly these two files,
   creates and pushes the annotated tag `v1.6.0` on the same commit, downloads
   the public assets again to compare their checksums, and builds a clean
   consumer that depends on `exact: "1.6.0"`, which must download only
   `CTypstBridge-apple.zip`.
3. Optionally, verify on Linux: a package depending on `exact: "1.6.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.6.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
