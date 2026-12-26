# The documentation site

<https://thorfuchs.github.io/Swift-Typst/> is one static site: a landing page
that shows what the package does, and the DocC reference of both modules. It
documents **the newest package version**, built from that version's tag. Pull
requests get a checked preview, which is never published.

| Address below `/Swift-Typst/` | Content | Comes from |
| --- | --- | --- |
| (root) | landing page | `Documentation/Site`, with values of the documented version |
| `documentation/swifttypst/…` | DocC of `SwiftTypst`, at its address since 1.0 | the documented version |
| `SwiftTypstUniverse/documentation/swifttypstuniverse/…` | DocC of `SwiftTypstUniverse` | the documented version |
| `results/` | PDF, SVG, HTML and recorded answers shown on the page | the example programs, run against the documented version |
| `build-info.json` | version, tag, commits, module addresses | the build |

A version is a package tag such as `v1.8.0`. GitHub releases do not decide,
because they hold the bridge assets and a Swift-only version has none.

## How the page stays true

Nothing on the page is typed in as a result. Two small packages run during the
build and write what the page shows:

- `Documentation/Site/QuickStart` is the program under "Your first page".
- `Documentation/Site/Showcase` typesets the gallery, exports the formats and
  asks a session the editor questions. Code between `// snippet:NAME` and
  `// end` appears on the page as it ran. An unexpected answer stops the build.

The other Swift examples are taken from the DocC articles, which
`Scripts/doc-examples.py` compiles in CI. Module texts, the gallery and the
badge of `SwiftTypstUniverse` are in `Documentation/Site/site.json`.

**A demonstration of new API lands together with the version that has it.** The
page of `main` is built against the newest tag. If it uses API that is only on
`main`, the build on `main` fails and the published site stays as it was. The
tag of the new version then publishes page and API together.

## When it runs

| Event | Builds | Publishes |
| --- | --- | --- |
| Pull request that touches the site, sources, examples or the manifest | the pull request's head | no; artifact `docs-site-preview-<sha>` for 14 days |
| Tag `v1.2.3` that is the newest stable version | that version | yes |
| Any other tag | nothing | no |
| Push to `main` that changes the page or its scripts | the newest version | yes |
| **Run workflow** on `main` | the newest version | yes |

Changes to the API reference on `main` appear with the next version. A failed
build or check leaves the published site as it is. Just before publishing, the
deploy job checks that the tag is still the newest and has not moved; afterwards
it reads the live site until it reports the built commit. Only that job may
write to Pages.

## Setup (once)

1. **Settings → Pages → Source: GitHub Actions.** Already set.
2. **Settings → Environments → `github-pages` → Deployment branches and tags:**
   keep `main` and add the **tag** rule `v*`. Without it, the run of a version
   tag stops at the deploy job, and **Run workflow** on `main` publishes instead.

## Local preview

```bash
bash Scripts/Docs/site.sh --out /tmp/site      # this checkout, macOS or Linux
python3 Scripts/Docs/serve.py /tmp/site        # http://localhost:8000/Swift-Typst/
```

A published version, as the workflow builds it:

```bash
git worktree add /tmp/release v1.8.0
bash Scripts/Docs/site.sh --out /tmp/site --source /tmp/release \
    --mode release --tag v1.8.0 --date 2026-12-21
```

To view the preview of a pull request, download the artifact, unpack
`docs-site.tar.gz` into an empty directory and serve that.

## Checks

`Scripts/Docs/site.sh` treats DocC warnings as errors and ends with
`Scripts/Docs/check-site.py`: local links and anchors, DocC references, source
links to the documented commit, one version everywhere, readable results, and
no build paths. `Scripts/Docs/browser-check.js` then uses the site in Chrome:
narrow and wide, light and dark, by keyboard, without JavaScript, with search
and copy buttons. `Tests/test_docs_site.py` tests the scripts themselves.

## Recovery

- **Site wrong or missing:** Actions → Documentation site → Run workflow on
  `main`.
- **"No longer the newest version" or "tag moved":** a tag changed during the
  build. Run the workflow again on `main`.
- **Deploy refused by the environment:** add the tag rule from the setup.
