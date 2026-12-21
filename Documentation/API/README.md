# Public API baseline

These lists record the public API, one file per module and platform:

- `linux/`: `SwiftTypst` and `SwiftTypstUniverse`.
- `macos/`: the same modules, as the Apple toolchain sees them.

Each line is a public declaration (`Path: declaration`) or a protocol
conformance (`Path: conforms to Protocol`). `Tools/API/api.py` builds the
lists from the compiler's symbol graphs. `SwiftTypstUniverse` re-exports
`SwiftTypst`; its list holds only its own declarations. CI compares the lists
with these files on Linux and on macOS, and any difference fails. It also
fails when a public declaration has no documentation comment, and when the
comment of a function, initializer or subscript leaves out `- Parameters:`,
`- Returns:` or `- Throws:` where they apply.

After a deliberate API change, run `python3 Tools/API/api.py --update` on the
platform concerned (on Linux and on a Mac), note the change in `CHANGELOG.md`
and commit the new lists. A removed or changed line breaks clients and needs a
new major version; an added line needs a new minor version.
