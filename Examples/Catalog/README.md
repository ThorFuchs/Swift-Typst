# Swift-Typst example catalog

The official catalog of Typst examples for Swift-Typst. It shows, type by
type, what the embedded Typst 0.15.1 compiler can do with the bundled fonts
and nothing else: no packages, no images and no files besides the single
source. Every example compiles on its own with
`TypstCompiler().compilePDF(source)`.

Swift-Diagram-Gallery
copies this folder at build time; it never fetches it at runtime. The
catalog is the single source of truth for that app's Typst examples.

## Types and tiers

There are eleven types, ordered from most common to most specialized:
documents, typography, mathematics, tables, lists and references, grids and
layout, page setup, code and raw text, color and gradients, drawing and
shapes, and scripting and data. Each type has exactly one example per tier:

| Tier | Purpose |
| --- | --- |
| `simple` | The smallest example that shows what the type is for, with default styling. A starting point to copy. |
| `advanced` | A realistic, medium-sized case that uses the type's important features. |
| `showcase` | A polished, custom-styled example worth putting in a real document. |

Simple and advanced examples use compact pages
(`#set page(width: …, height: auto)`); document showcases may use full A4
pages. Every example fits on one page, except two page-setup examples that
deliberately show two pages. Showcases share one palette (indigo, teal,
coral, amber, violet, sky and rose with soft fills) so the gallery feels
like one product. Names, organizations, places and figures are fictional.

## Manifest

`catalog.json` describes every file:

```json
{
  "schemaVersion": 1,
  "engine": "typst",
  "tiers": ["simple", "advanced", "showcase"],
  "types": [
    {
      "id": "tables",
      "title": "Tables",
      "symbol": "tablecells",
      "summary": "Rows and columns with headers, merged cells and styled rules.",
      "examples": [
        {
          "file": "tables/simple-reading-list.typ",
          "tier": "simple",
          "title": "Reading list",
          "summary": "A four-row table with a header and per-column alignment.",
          "features": ["table header", "column widths", "alignment"],
          "darkSafe": false
        }
      ]
    }
  ]
}
```

- `id` is also the folder name; files are named `<tier>-<slug>.typ`.
- `symbol` is an SF Symbols 6 name; `summary` is one plain sentence.
- `features` lists two to six Typst features the example demonstrates, so a
  reader can find "how do I do X".
- `darkSafe` is `true` only when the example deliberately draws on a dark
  page. Typst renders pages on white by default, so most examples are
  `false`: the page itself is the background, not the app's theme.

## Adding or changing an example

1. Write a self-contained `.typ` file in the type's folder. Use only the
   bundled fonts (Libertinus Serif, STIX Two Text and Math, DejaVu Sans
   Mono), no `#import` of packages, no `image`/`read` and no `datetime.today()`
   (the default compile options have no clock).
2. Keep exactly one example per tier per type and list it in
   `catalog.json`, in tier order.
3. Run the tests: `swift test --filter Catalog`. `CatalogTests` checks the
   manifest against the folder and compiles every example, requiring a PDF of
   one or two pages and no warnings (a missing font, for example, is a
   warning).
4. Use invented data only, and do not copy examples from the Typst
   documentation or other galleries.

## Relation to the README gallery

The six one-page documents in [`../Documents`](../Documents) and their
previews in [`../Images`](../Images) remain the README gallery and are
rendered by [`../Gallery`](../Gallery). The catalog supersedes them as the
broader reference: its document, typography, mathematics and page-setup
examples revisit the same kinds of letter, invoice, résumé, report,
editorial and mathematics pages.
