# Release owner's krilla risk decision

On 19 November 2026, the release owner explicitly chose to document and accept
the remaining krilla provenance risk for the proposed public release. This is a
business risk decision, not an independent legal opinion, a finding that every
right has been established, or a new license grant.

The decision addresses the pinned krilla 0.8.2 distribution: its crate metadata
declares `MIT OR Apache-2.0`, while the separately captured upstream NOTICE
attributes the complete `content_draw_path` method to resvg and references the
MPL. Relevant resvg contributors later granted MIT/Apache terms for their
contributions, but the full method's origins and the scope of those grants have
not been independently resolved. If the distribution terms are inadequate, a
rights holder could request correction or removal, and downstream distributors
could be affected. The owner accepts this residual uncertainty for the scope
below, with attribution, source and notices preserved.

## Scope and safeguards

- krilla 0.8.2 crate SHA-256:
  `27da593198b20eeba65caeb73c2bbeec3e53ab08fa549898312ce81c4fce5e33`.
- Upstream krilla NOTICE SHA-256:
  `7aa87a70e18c9c160b5a14e24b46a8e407858b21fed635920c701657b4bd7976`.
- Cargo.lock SHA-256:
  `281020646050f2e17aee92329a442c4425dcfbba0e1b37a7a553b9fac3f60bb1`.
- Exact nine-variant CI candidate ZIP SHA-256:
  `c27788475defb885943d978406ab787a87339314251b9a3305e5499207c1cf76`,
  built from commit `04a0f7fc770a438980217cc9d3ccc37aac994735`.
- Proposed SwiftPM release version `1.0.0` and binary location:
  `https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.0.0/CTypstBridge.zip`.
  This address and its public consumer flow must be verified after publication.
- Deliver the unmodified krilla source archive and captured notices with the
  binary bundle; provide clear downstream instructions and retain access to the
  source and applicable licenses. Artifact tooling checks the bundled contents;
  final public download and downstream delivery remain to be tested.
- Keep the uncertainty visible in the third-party inventory and documentation.
  An independent review was not available at the time of this decision.

The public source history is intended to start from the separately prepared
clean candidate. The earlier private repository and its historical NewCM files
are outside this krilla risk decision and must not be published by importing
old refs or artifacts. Their prior private distribution remains a separate
question; removing the fonts from the public candidate does not decide it.

## Extension to 1.1.0 (11 December 2026)

On 11 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the 1.1.0 release. This is a new
decision for the assets below, not a silent inheritance. The inputs it rests
on are unchanged since 1.0.0:

- krilla 0.8.2 crate, upstream krilla NOTICE and Cargo.lock: the same SHA-256
  values as listed above (checked on the release commit).
- No third-party dependency was added; the SHA-256 code used for font caching
  is part of this repository.
- SwiftPM release version `1.1.0`, tags `v1.1.0` and `bridge-v1.1.0` on commit
  `802e10c`, built by CI runs 48709191556 and 48714712397 (byte-identical).
- `https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.1.0/CTypstBridge-apple.zip`,
  SHA-256 `aeeb0f232f2b2d9e7ffe4fae03d394824e525b18b032934ed6630c1f209dddcb`.
- `https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v1.1.0/CTypstBridge-portable.zip`,
  SHA-256 `0cb3bdb4104de0e6ea69eb0b32c003b585a22593e0437135ca8f4ed80cc3ccc1`.
- Both assets carry the unmodified krilla source archive and the captured
  notices; packaging verifies them as for 1.0.0.

The machine-readable `RELEASE-RISK-DECISION.json` and the scoped public-candidate
check remain specific to the 1.0.0 asset.

Changes to krilla, its attributed code or notices, the dependency lockfile,
included source, archive content, public-history scope, or applicable licensing
evidence require a new review and decision. A later release must not silently
inherit this decision. See [the distribution proposal](KRILLA-DISTRIBUTION-PROPOSAL.md)
and [license evidence](RELEASE-LICENSE-EVIDENCE.md).

## Extension to 1.2.0 (12 December 2026)

On 12 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the 1.2.0 release. This is a new
decision for the assets below, not a silent inheritance. The inputs it rests
on are unchanged since 1.0.0:

- krilla 0.8.2 crate, upstream krilla NOTICE and Cargo.lock: the same SHA-256
  values as listed above (`Rust/Cargo.lock` checked on the release branch).
- No third-party dependency was added. The only change to the bridge is how
  the Apple archives are linked: they are prelinked so that only the
  `swift_typst_*` C functions stay exported. The archives contain the same
  compiled code and the same unmodified krilla source archive and notices.
- SwiftPM release version `1.2.0`, tags `v1.2.0` and `bridge-v1.2.0`; the
  CI run, commit and asset checksums are recorded in
  [RELEASE-1.2.0.md](RELEASE-1.2.0.md).

## Extension to the 1.3.0 lockfile (13 December 2026)

On 13 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the dependency lockfile of the
session API (1.3.0). This is a new decision for the lockfile below, not a
silent inheritance. It is recorded as the accepted `lockfile_extensions` entry
in `RELEASE-RISK-DECISION.json`; the public-candidate check accepts this
lockfile in addition to the 1.0.0 one. Release assets and their checksums are
recorded with the release.

- New Cargo.lock SHA-256:
  `4eca0586704557fd692c1b442ee67685dc585e26cac908cbcdd1d9d29659b890`.
- The only added package is `typst-ide` 0.15.1 from crates.io, licensed
  Apache-2.0, published from the same upstream Typst commit
  (`9dfd3a08500b7896045f907433cf7b4b02434fad`) as the `typst` crates already
  in the lockfile, with the same captured LICENSE and NOTICE. No other package
  or version changes.
- krilla 0.8.2, its crate archive and the upstream krilla NOTICE are unchanged
  and stay pinned by the SHA-256 values above. The krilla finding itself is
  unchanged.

- SwiftPM release version `1.3.0`, tags `v1.3.0` and `bridge-v1.3.0`. Assets
  from CI run 49144669101 (commit `d5acb368737dc0a17e7ca53440ee6854018b22f6`):
  `CTypstBridge-apple.zip`
  `55a35c17a948aeb3d62671888935139bdea6113fb9d4bc461c3de7bb5e55fb1a` and
  `CTypstBridge-portable.zip`
  `b485b9813c81ee1d499b60df71d33f85da6621b87e848a6f0b4ad07fdf77346e`; see
  [RELEASE-1.3.0.md](RELEASE-1.3.0.md).

## Extension to the 1.4.0 lockfile (13 December 2026)

On 13 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the lockfile of the package support
planned for 1.4.0, which makes the bridge depend directly on `flate2`, `toml`
and `ecow`. This is a new decision for the lockfile below, not a silent
inheritance. It is recorded as the accepted `lockfile_extensions` entry in
`RELEASE-RISK-DECISION.json`.

- New Cargo.lock SHA-256:
  `bf127e22b59f5cc34e55087df44c08df2ee5fc9c58e83ce140d608339e1952f0`.
- No package or version is added or changed. The only difference to the
  1.3.0 lockfile is three dependency edges of `swift-typst-bridge` on
  `flate2` 1.1.11, `toml` 0.8.23 and `ecow` 0.2.6, which were already in the
  lockfile through Typst. `Notices/Rust/inventory.json` lists the same 299
  packages and only records the new lockfile hash.
- krilla 0.8.2, its crate archive and the upstream krilla NOTICE are unchanged.

- SwiftPM release version `1.4.0`, tags `v1.4.0` and `bridge-v1.4.0`. Assets
  from CI run 49222250428 (commit `5d61e1bb6b1369054703a3794e34f356cab83422`):
  `CTypstBridge-apple.zip`
  `4acddab024d0a2f7f69dd238cef1648ce181aac3d6e196d108ebb416f672b576` and
  `CTypstBridge-portable.zip`
  `5f6bd7c53e0132b08dd9aeebda79ee1df7f4fdfc04cd09af98fe0bf62fb20918`; see
  [RELEASE-1.4.0.md](RELEASE-1.4.0.md).

- SwiftPM release version `1.5.0`, tags `v1.5.0` and `bridge-v1.5.0`, same
  lockfile. Assets from CI run 49747109280 (commit `f100566f1c4e5c59a0f362853b042ab77aa10181`):
  `CTypstBridge-apple.zip`
  `d14fe73a0447e78790ac88f30b427003a65004e4f026f8a8be6cd27451f78e1f` and
  `CTypstBridge-portable.zip`
  `43cdf9fc175af49956e3e0fa9a2f849afaa0595d78ea73991aa0a9863d3e65fe`; see
  [RELEASE-1.5.0.md](RELEASE-1.5.0.md).

## Extension to the 1.6.0 lockfile (16 December 2026)

On 16 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the lockfile of the SVG export
planned for 1.6.0, which makes the bridge depend directly on `typst-svg`. This
is a new decision for the lockfile below, not a silent inheritance. It is
recorded as the accepted `lockfile_extensions` entry in
`RELEASE-RISK-DECISION.json`.

- New Cargo.lock SHA-256:
  `6b0ffaa81801afe2ffbdc70fa2284fb07edc42f843ce736027165a03ed007ef4`.
- No package or version is added or changed. The only difference to the
  1.4.0 lockfile is one dependency edge of `swift-typst-bridge` on
  `typst-svg` 0.15.1, which was already in the lockfile through
  `typst-html`. `Notices/Rust/inventory.json` lists the same 299 packages
  and only records the new lockfile hash.
- krilla 0.8.2, its crate archive and the upstream krilla NOTICE are unchanged.

- SwiftPM release version `1.6.0`, tags `v1.6.0` and `bridge-v1.6.0`. Assets
  from CI run 49933432589 (commit `2636cbceac4022102a565a6697ca45daf404880f`):
  `CTypstBridge-apple.zip`
  `32017a092e94ee3506b17fb494c568305e1dc6e725921d489f2ebddfc97c8bf3` and
  `CTypstBridge-portable.zip`
  `a2142ac12dd276f0d8f9519134189e2ee36807317dbe0bfbcb79c9e48c1946f8`; see
  [RELEASE-1.6.0.md](RELEASE-1.6.0.md).

## Extension to the 1.7.0 lockfile (18 December 2026)

On 18 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the lockfile of the HTML export
planned for 1.7.0 (`TypstSession.html(pretty:)`), which makes the bridge
depend directly on `typst-html`. This is a new decision for the lockfile
below, not a silent inheritance. It is recorded as the accepted
`lockfile_extensions` entry in `RELEASE-RISK-DECISION.json`.

- Cargo.lock SHA-256 on top of the 1.6.0 lockfile:
  `aff39c6d619116458b95798535d3336cae0043d48b0051c8c4e18436d7992d70`. The only difference to the 1.6.0 lockfile is this edge.
- No package or version is added or changed: one dependency edge of
  `swift-typst-bridge` on `typst-html` 0.15.1, which `typst` already depends
  on. `Notices/Rust/inventory.json` lists the same 299 packages and only
  records the new lockfile hash.
- HTML export is experimental upstream. The bridge enables Typst's `html`
  feature only in a separate library used for this export, so paged compiles,
  PDF output and the IDE queries are unchanged.
- krilla 0.8.2, its crate archive and the upstream krilla NOTICE are unchanged.
- SwiftPM release version `1.7.0`, tags `v1.7.0` and `bridge-v1.7.0`. Assets
  from CI run 50359121552 (commit `39f686104a110c96e9e59c443c58301dbf095214`):
  `CTypstBridge-apple.zip`
  `c2c310fcbb1ead6db08b58e470f7d7e7309e5fb11ad5f96c499e8d5f6487a90d` and
  `CTypstBridge-portable.zip`
  `dc36047675c7e4e2bd0a707dfdb64b71047f0e2f7a56e66892d19586aaa0faa8`; see
  [RELEASE-1.7.0.md](RELEASE-1.7.0.md).

- SwiftPM release version `1.8.0`, tag `v1.8.0`, same lockfile and the same
  two `bridge-v1.7.0` assets with the checksums above: 1.8.0 changes only
  Swift code and publishes no bridge release; see
  [RELEASE-1.8.0.md](RELEASE-1.8.0.md).

## Extension to the 1.8.1 lockfile (28 December 2026)

On 28 December 2026, the release owner explicitly extended the same decision,
with the same reasoning and safeguards, to the lockfile of 1.8.1, which fixes a
crash with deeply nested input and makes the bridge depend directly on
`stacker`. This is a new decision for the lockfile below, not a silent
inheritance. It is recorded as the accepted `lockfile_extensions` entry in
`RELEASE-RISK-DECISION.json`.

- Cargo.lock SHA-256 on top of the 1.7.0 lockfile:
  `92de0ccaff9076bf65b1401c79007ce3871d46c465743b7423218e5e0ad999e4`. The only difference to the 1.7.0 lockfile is this edge.
- No package or version is added or changed: one dependency edge of
  `swift-typst-bridge` on `stacker` 0.1.25 (MIT OR Apache-2.0), which
  `typst-eval` already depends on. `Notices/Rust/inventory.json` lists the
  same 299 packages and only records the new lockfile hash.
- krilla 0.8.2, its crate archive and the upstream krilla NOTICE are unchanged.
- SwiftPM release version `1.8.1`, tags `v1.8.1` and `bridge-v1.8.1`. Assets
  from CI run 52298092513 (commit `1d35a0e755d8e6495e62812e2a488935927e5ed9`):
  `CTypstBridge-apple.zip`
  `762ac055684a751a7835d297588b33bf612b9e627cf221b7f10c80756c2bb840` and
  `CTypstBridge-portable.zip`
  `45f45abe92285438d2d4319ec0f93181cc7269e2755782a33136df335dc0dc37`; see
  [RELEASE-1.8.1.md](RELEASE-1.8.1.md).
