# Releasing 1.8.1 and `bridge-v1.8.1`

1.8.1 fixes a crash: deeply nested documents, values and SVG images overflowed
the 512 KiB stack that Swift concurrency and GCD threads have on Apple
platforms, which ended the whole app (see the [changelog](../CHANGELOG.md)).
The Swift API, the C API and Typst 0.15.1 are unchanged. The fix is in the
Rust bridge, so both bridge assets change.

Tag the commit whose bridge the assets were built from. Merge only this
release pull request between building the assets and running
`publish-release.sh`, or rebuild the assets on the merged commit first.

`Package.swift` still points at the `bridge-v1.7.0` assets. It gets the
`bridge-v1.8.1` URLs and checksums once CI has built the assets on the release
branch.

## Licence scope

`Rust/Cargo.lock` changed since 1.7.0 by one dependency edge on `stacker`; no
package or version was added. The owner accepted the 1.8.1 lockfile extension
of the krilla risk decision on 28 December 2026; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md).

## Steps for the owner

1. Done on 28 December 2026: the owner accepted the 1.8.1 lockfile extension.
2. After `Package.swift` points at the new assets, merge the release pull
   request. Merge nothing else in Swift-Typst until step 3 is done.
3. With the GitHub CLI on a Mac, in an up-to-date checkout of `main`, run

       Scripts/publish-release.sh 1.8.1 <CI run of the assets>

   It checks the assets against `Package.swift`, creates the release
   `bridge-v1.8.1` and the tag `v1.8.1`, and builds a clean consumer.
