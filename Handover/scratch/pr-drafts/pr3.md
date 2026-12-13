## Summary

Repository hygiene after the 1.1.0 release: documentation, community files and release records. This PR changes documentation, templates and community files only; Swift, Rust, scripts and workflows are untouched.

- **README:** `v1.1.0` badge and install text (it still referred to `v1.0.0`/`bridge-v1.0.0`), current scope, changelog link, new *Documentation and project files* and *License* sections.
- **DocC:** the `GettingStarted` install snippet uses `from: "1.1.0"`.
- **Documentation index:** `Documentation/README.md` separates current from historical documents; `RELEASE-TODAY.md` is marked historical.
- **Release records:** `RELEASE-RISK-DECISION.md` records the owner's extension of the krilla risk decision to the 1.1.0 assets, with asset checksums and unchanged lockfile/krilla hashes; the JSON record stays specific to 1.0.0. `RELEASE-1.1.0.md`, `PRODUCTION-STATUS.md` and `CHANGELOG.md` gain the release date and the public post-release verification.
- **Community files:** `CONTRIBUTING.md`, `SECURITY.md` (GitHub private vulnerability reporting), `CODE_OF_CONDUCT.md` (Contributor Covenant 2.1), issue forms for bugs and features with a `config.yml`, and a pull request template.

## Checklist

- [x] Tests added or updated (Rust and/or Swift): not applicable, no code change
- [x] `cargo test`, `swift test` and the Python tooling tests pass locally: Python tooling tests pass; no code change
- [x] Public API documented; DocC builds without warnings: only the install snippet changed
- [x] `CHANGELOG.md` updated
- [x] README, DocC articles and `Documentation/` updated where behaviour or measurements change
- [x] No new Rust dependency or font, or license evidence added and discussed
- [x] `Package.swift` still points to the published bridge assets (not `--local`)

All relative Markdown links resolve, and the issue-form YAML parses.

## Settings to change by hand

The proxy does not allow repository-settings writes, so these remain for the owner:

- Enable **Settings → Security → Private vulnerability reporting**; `SECURITY.md` relies on it.
- Update the About description.
- Optionally: disable Wiki and Projects, enable automatic deletion of head branches, protect `main`, and delete the merged branches.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_018L75UrsYZpNqV52kznsbPm
