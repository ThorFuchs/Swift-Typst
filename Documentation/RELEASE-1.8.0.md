# Releasing 1.8.0

1.8.0 is step H2 of the [API review before 2.0](API-REVIEW-2.0.md): the API
names and types that stay in 2.0 arrive next to the 1.7 ones, which are
deprecated and keep working (see the [changelog](../CHANGELOG.md)). It also
brings the H1 tooling: the public API baseline and the compile check of the
documentation examples.

1.8.0 changes only Swift code. The Rust bridge, its C API, `Rust/Cargo.lock`
and Typst 0.15.1 are unchanged since 1.7.0, so `Package.swift` keeps the two
`bridge-v1.7.0` assets and there is no `bridge-v1.8.0` release.
`Scripts/publish-release.sh` expects a bridge release of the same version, so
this release is a tag only.

| Asset (unchanged, from `bridge-v1.7.0`) | SHA-256 |
| --- | --- |
| `CTypstBridge-apple.zip` | `c2c310fcbb1ead6db08b58e470f7d7e7309e5fb11ad5f96c499e8d5f6487a90d` |
| `CTypstBridge-portable.zip` | `dc36047675c7e4e2bd0a707dfdb64b71047f0e2f7a56e66892d19586aaa0faa8` |

## Licence scope

The lockfile is unchanged since 1.7.0
(`aff39c6d619116458b95798535d3336cae0043d48b0051c8c4e18436d7992d70`) and the
shipped binaries are the 1.7.0 assets, so the Rust license inventory and the
1.7.0 lockfile extension of the krilla risk decision apply unchanged; see
[RELEASE-RISK-DECISION.md](RELEASE-RISK-DECISION.md).

## Steps for the owner

In an up-to-date checkout of `main`:

1. Merge the release pull request.
2. Tag the merge commit and push the tag:

       git checkout main && git pull
       git tag -a v1.8.0 -m "Swift-Typst 1.8.0"
       git push origin v1.8.0

3. Optionally, create a GitHub release for `v1.8.0` with the 1.8.0 section of
   the changelog as notes and no assets:

       gh release create v1.8.0 --verify-tag --title "Swift-Typst 1.8.0" \
         --notes "$(sed -n '/^## 1.8.0/,/^## [0-9]/{/^## [0-9]/d;p;}' CHANGELOG.md)"

4. Optionally, verify on a Mac: a clean package depending on `exact: "1.8.0"`
   must download only `CTypstBridge-apple.zip` from `bridge-v1.7.0` and build.
   The Linux check (only `CTypstBridge-portable.zip`) can run in a cloud
   session once the tag exists.
