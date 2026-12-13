# Scratch material from the previous session (not part of the package)

Kept only for reference; nothing here is built by CI.

- `tinymist-spike/`: proof that tinymist v0.15.14 runs in-process over a byte pipe
  (`embedded-lsp` was a crate inside a tinymist git checkout at tag v0.15.14;
  `tests/round_trip.rs` exercised completion, hover and diagnostics). Rejected in
  favour of typst-ide (see HANDOVER.md §4).
- `docc.py`: reads Apple DocC JSON (`https://developer.apple.com/tutorials/data/documentation/swiftui/<page>.json`),
  used to verify the SwiftUI 27 document API for TypstDocs.
- `profiles.sh`, `bench/`: release-profile (LTO/opt-level) size and speed comparison for 1.1.0.
- `consumer110/`: consumer package used to smoke-test the 1.1.0 release assets.
- `combine.yml`: draft of the CI `combine` job from 1.1.0 work.
- `pr-drafts/`: PR bodies for Swift-Typst #6, #3 and Swift-Highlight #22.
