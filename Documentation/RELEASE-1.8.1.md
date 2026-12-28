# Releasing 1.8.1 and `bridge-v1.8.1`

1.8.1 fixes a crash: deeply nested documents, values and SVG images overflowed
the 512 KiB stack that Swift concurrency and GCD threads have on Apple
platforms, which ended the whole app (see the [changelog](../CHANGELOG.md)).
The Swift API, the C API and Typst 0.15.1 are unchanged. The fix is in the
Rust bridge, so both bridge assets change.

Tag the commit whose bridge the assets were built from. Merge only this
release pull request between building the assets and running
`publish-release.sh`, or rebuild the assets on the merged commit first.

Prepared assets: CI run [52298092513](https://github.com/ThorFuchs/Swift-Typst/actions/runs/52298092513) (commit `1d35a0e755d8e6495e62812e2a488935927e5ed9`).

| Asset | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `762ac055684a751a7835d297588b33bf612b9e627cf221b7f10c80756c2bb840` |
| `CTypstBridge-portable.zip` | `45f45abe92285438d2d4319ec0f93181cc7269e2755782a33136df335dc0dc37` |

Later runs rebuild the assets; their checksums can differ. Always upload the
files whose checksums match `Package.swift`.

## Licence scope

`Rust/Cargo.lock` changed since 1.7.0 by one dependency edge on `stacker`; no
package or version was added. The owner accepted the 1.8.1 lockfile extension
of the krilla risk decision on 28 December 2026; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md).

## Steps for the owner

1. Done on 28 December 2026: the owner accepted the 1.8.1 lockfile extension.
2. Merge the release pull request; `Package.swift` points at the assets of CI
   run 52298092513. Merge nothing else in Swift-Typst until step 3 is done.
3. With the GitHub CLI on a Mac, in an up-to-date checkout of `main`, run

       Scripts/publish-release.sh 1.8.1 52298092513

   It checks the assets against `Package.swift`, creates the release
   `bridge-v1.8.1` and the tag `v1.8.1`, and builds a clean consumer.
