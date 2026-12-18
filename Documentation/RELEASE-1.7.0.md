# Releasing 1.7.0 and `bridge-v1.7.0`

1.7.0 adds one-click fixes for diagnostics (`TypstSession.fixes(for:)`,
`TypstFix`) and HTML export (`TypstSession.html(pretty:)`,
`TypstHTMLDocument`) to `TypstSession`. Existing Swift and C APIs are
unchanged and source-compatible; Typst stays at 0.15.1. The bridge answers
the new session queries `fixes` and `html`, so both bridge assets change.

Lesson from 1.4.0: tag the commit whose bridge the assets were built from.
Merge only this release pull request between building the assets and running
`publish-release.sh`, or rebuild the assets on the merged commit first.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets once the lockfile extension below is
accepted; `Package.swift` on the branch then gets their URLs under
`bridge-v1.7.0` and their SwiftPM checksums.

Prepared assets: pending, built by CI on this branch.

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | pending |
| `CTypstBridge-portable.zip` | pending |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

`Rust/Cargo.lock` changed since 1.6.0 by one dependency edge on `typst-html`
(`aff39c6d619116458b95798535d3336cae0043d48b0051c8c4e18436d7992d70`); no
package or version was added. The `fixes` query needs no new dependency. The
owner accepted the 1.7.0 lockfile extension of the krilla risk decision on
18 December 2026; see [RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md),
which also records the asset checksums.

## Steps for the owner

1. Done on 18 December 2026: the owner accepted the 1.7.0 lockfile extension.
2. The next commit on the branch points `Package.swift` at those assets and
   records the run id and checksums here and in the risk decision.

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

3. Merge the release pull request (lesson from 1.1.0: merge before tagging).
   Merge nothing else in Swift-Typst until step 4 is done.
4. Run

       Scripts/publish-release.sh 1.7.0 <CI run id>

   It downloads the two assets from that CI run,
   checks them against the checksums in `Package.swift` on `main`, creates the
   release `bridge-v1.7.0` on the `main` commit with exactly these two files,
   creates and pushes the annotated tag `v1.7.0` on the same commit, downloads
   the public assets again to compare their checksums, and builds a clean
   consumer that depends on `exact: "1.7.0"`, which must download only
   `CTypstBridge-apple.zip`.
5. Optionally, verify on Linux: a package depending on `exact: "1.7.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.7.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
