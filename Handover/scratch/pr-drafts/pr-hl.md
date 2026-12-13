## Problem and behavior

Swift-Highlight has no grammar for Typst, so the editor can't colour Typst source. This PR adds an original `typst` grammar (alias `typ`). It is the editor building block for **TypstDocs**, a native Typst editor with live preview, and is also useful wherever Typst source is shown, for example code blocks in Markdocs.

The grammar covers Typst's three syntactic modes:

- **Markup:** headings, list/enum/term markers, `*strong*`, `_emphasis_`, inline and fenced raw text, labels `<intro>`, references `@intro`, URLs, escapes, and line and nested block comments.
- **Code after `#`:**
  - statement keywords (`#let`, `#set`, `#show`, `#import`, `#if`, …)
  - function calls with arguments and trailing `[…]` content
  - `#{…}` / `#(…)`
  - strings, numbers with units (`11pt`, `3.5em`, `50%`) and `none`/`auto`/`true`/`false`
  - named arguments and field access
  - nested content that is highlighted as markup again
- **Math** between `$` signs (scope `formula`), with embedded `#` expressions.

Tokens use the existing standard scopes (`section`, `strong`, `emphasis`, `code`, `formula`, `symbol`, `link`, `bullet`, …), so every theme and `CodeRole` renderer works unchanged. Like `mermaid`, the grammar is opt-in and excluded from automatic detection. It is lexical; a language server's semantic tokens (Swift-LSP with tinymist) refine it in the editor.

## Verification

- [x] Relevant tests and build checks ran: `swift build --build-tests && swift test` on Linux x86_64 with Swift 6.4.2 passes all 382 tests. This includes the new `TypstTests` (markup, statements and calls, code blocks, nested content/math/comments, raw blocks, unterminated markup, roles and registration) and the opt-in check in `ThirdPartyGrammarTests`, which now includes `typst`. The macOS/iOS jobs run in CI.
- [x] Public API and behavior changes are documented: the grammar's DocC comment and the README (76 languages, opt-in note).
- [x] `CHANGELOG.md` is updated (Unreleased).
- [x] Grammar or engine changes preserve or explain the pinned reference fixtures: no existing grammar or engine code changed. highlight.js has no Typst grammar, so there are hand-checked token tests instead of reference fixtures, as for `mermaid`.
- [x] Third-party material and notices are reviewed when applicable: the grammar is original, with no third-party material.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_018L75UrsYZpNqV52kznsbPm
