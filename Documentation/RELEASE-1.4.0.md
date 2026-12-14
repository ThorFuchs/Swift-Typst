# Releasing 1.4.0 and `bridge-v1.4.0`

1.4.0 adds package support: the core reports missing packages, unpacks
Universe archives in memory and accepts packages in sessions, and the new,
experimental `SwiftTypstUniverse` product downloads, checks and caches Typst
Universe packages. Existing Swift and C APIs are unchanged and
source-compatible; Typst stays at 0.15.1. The bridge exports one new C function
(`swift_typst_package_unpack`) and accepts three new session updates, so both
bridge assets change.

The release branch prepares everything except the GitHub release itself. CI on
the branch builds the two bridge assets; `Package.swift` on the branch contains
their URLs under `bridge-v1.4.0` and their SwiftPM checksums.

Prepared assets: CI run [49222250428](https://github.com/ThorFuchs/Swift-Typst/actions/runs/49222250428) (commit `5d61e1bb6b1369054703a3794e34f356cab83422`).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `4acddab024d0a2f7f69dd238cef1648ce181aac3d6e196d108ebb416f672b576` |
| `CTypstBridge-portable.zip` | `5f6bd7c53e0132b08dd9aeebda79ee1df7f4fdfc04cd09af98fe0bf62fb20918` |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

`Rust/Cargo.lock` gains no package. The bridge now depends directly on
`flate2` 1.1.11, `toml` 0.8.23 and `ecow` 0.2.6, which were already in the
1.3.0 lockfile; the Rust license inventory still covers 299 packages. The
release owner extended the krilla risk decision to this lockfile for 1.4.0 on
13 December 2026; see [RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md),
which also records the asset checksums above.

## Network scope

Only `SwiftTypstUniverse` uses the network, and only through
`TypstUniverseTransport` (`URLSession` by default, a caller-provided transport
on WASI). Ordinary test runs use a mock transport. The weekly workflow
`universe-live.yml` resolves real packages from packages.typst.org on macOS and
Linux; run it once by hand (workflow dispatch) on `main` after the merge.

## Steps for the owner

With the GitHub CLI on a Mac, in an up-to-date checkout of `main`:

1. Merge the release pull request (lesson from 1.1.0: merge before tagging).
2. Run

       Scripts/publish-release.sh 1.4.0 49222250428

   It downloads the two assets from that CI run,
   checks them against the checksums in `Package.swift` on `main`, creates the
   release `bridge-v1.4.0` on the `main` commit with exactly these two files,
   creates and pushes the annotated tag `v1.4.0` on the same commit, downloads
   the public assets again to compare their checksums, and builds a clean
   consumer that depends on `exact: "1.4.0"`, which must download only
   `CTypstBridge-apple.zip`.
3. Optionally, verify on Linux: a package depending on `exact: "1.4.0"` must
   download only `CTypstBridge-portable.zip` and build.

To reconfigure the checksums after rebuilding the assets, run on the release
branch:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.4.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```
