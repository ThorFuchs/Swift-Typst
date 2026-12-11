# Releasing 1.1.0 and `bridge-v1.1.0`

The branch prepares everything except the GitHub release itself. The CI run on
the final commit builds the two bridge assets; `Package.swift` on that commit
already contains their URLs under `bridge-v1.1.0` and their SwiftPM checksums.

Prepared assets: CI [run 48709191556](https://github.com/ThorFuchs/Swift-Typst/actions/runs/48709191556)
(commit `21c7f03`). Its `Package.swift` checksums:

| Asset | Size | SHA-256 |
| --- | ---: | --- |
| `CTypstBridge-apple.zip` | 79.4 MiB | `aeeb0f232f2b2d9e7ffe4fae03d394824e525b18b032934ed6630c1f209dddcb` |
| `CTypstBridge-portable.zip` | 102.6 MiB | `0cb3bdb4104de0e6ea69eb0b32c003b585a22593e0437135ca8f4ed80cc3ccc1` |

Later runs rebuild the assets; their checksums can differ if a toolchain or
runner image changes. Always upload the files whose checksums match
`Package.swift`. GitHub keeps workflow artifacts for 90 days.

## Steps for the owner

1. **Pick the CI run.** Use run 48709191556 above (or a later green run whose
   `combine` summary shows the same checksums). All jobs must be green,
   including `apple_asset` and `portable_asset`, which test the merged ZIPs as
   SwiftPM/Xcode dependencies.
2. **Download the assets.** From that run, download the artifacts
   `release-asset-apple` and `release-asset-portable` and unzip them (GitHub
   wraps each artifact in an outer ZIP). You get `CTypstBridge-apple.zip`,
   `CTypstBridge-portable.zip`, `SHA256SUMS` and `RELEASE-ASSETS.md`.
3. **Verify the checksums** against the manifest:

   ```sh
   shasum -a 256 CTypstBridge-apple.zip CTypstBridge-portable.zip
   grep -o 'checksum: "[0-9a-f]*"' Package.swift
   ```

   Both values must match (`appleBridge` first, `portableBridge` second). If
   they differ, the run is not the one the manifest was configured from; use
   that run or reconfigure (step 7).
4. **Merge** the branch into `main` (the manifest change must be on the tagged
   commit).
5. **Create the bridge release** `bridge-v1.1.0` and upload exactly these two
   files with these names: `CTypstBridge-apple.zip`, `CTypstBridge-portable.zip`.
   Do not rename or re-zip them.
6. **Tag the package** `1.1.0` on the same commit and publish its release with
   the `CHANGELOG.md` section for 1.1.0.
7. **Verify from a clean consumer** (no Rust, no local artifact), for example
   a new SwiftPM package or an Xcode project that depends on
   `https://github.com/ThorFuchs/Swift-Typst.git` from `1.1.0`, on a Mac and,
   if used, on Linux. On a Mac only `CTypstBridge-apple.zip` should be
   downloaded. Xcode Cloud: resolve packages once in a workflow and confirm
   the download.

If the checksums need to be reconfigured (for example after rebuilding the
assets), run on the release commit:

```sh
python3 Scripts/configure-binary-target.py --release-tag bridge-v1.1.0 \
  --apple-checksum <sha256 of CTypstBridge-apple.zip> \
  --portable-checksum <sha256 of CTypstBridge-portable.zip>
```

Changing `Package.swift` does not change the bridge inputs, so the assets of
the earlier run stay valid.

## Licence scope

`Documentation/RELEASE-RISK-DECISION.md` records the owner's risk decision for
the exact 1.0.0 nine-variant asset. It does not cover the 1.1.0 assets; the
owner decides whether the same decision applies to them. The 1.1.0 assets
contain the same Cargo.lock, krilla source and notices as 1.0.0, and no new
third-party dependency (the SHA-256 used for the font cache is implemented in
the repository).
