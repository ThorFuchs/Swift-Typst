# Packages

Find out which packages a document needs, then supply them.

## Overview

SwiftTypst never downloads anything. When a document imports a package that
wasn't supplied, the compile fails with ``TypstError/missingPackages`` listing
every such ``TypstPackageSpec``. Fetch them however your app prefers, unpack
them with ``TypstPackageArchive``, add them with ``TypstSession/setPackage(_:)``
(or ``TypstProject/packages`` for one-shot compiles) and compile again:

```swift
func compile(_ project: TypstProject) async throws -> TypstCompileResult {
    let session = try TypstSession(project)
    while true {
        do {
            return try session.compile()
        } catch let error as TypstError where !error.missingPackages.isEmpty {
            for spec in error.missingPackages {
                let archive = try await fetchArchive(for: spec)   // your download or cache
                let unpacked = try TypstPackageArchive.unpack(archive, expecting: spec)
                try session.setPackage(unpacked.package)
            }
        }
    }
}
```

A package may import other packages, so a second compile can report new ones.
Bound the loop in production code; a few rounds are enough for real documents.
The report only names packages that weren't supplied at all: a missing file
inside a supplied package is an ordinary diagnostic.

## Archives

``TypstPackageArchive/unpack(_:expecting:limits:)`` reads the `.tar.gz` format
Typst Universe serves, entirely in memory. It rejects links, device entries,
absolute or `..` paths and archives past ``TypstPackageArchive/Limits``, and
checks that `typst.toml` names the expected package and version, that its
entrypoint exists and that this engine satisfies its minimum compiler version.
The result carries the parsed ``TypstPackageArchive/Manifest`` (including the
license) and the archive's SHA-256, which a caller can record to detect a
changed archive later.

## Completions

``TypstSession/setPackageIndex(_:)`` sets the packages offered when completing
`#import "@`. Without a colon in the string, only the newest version of each
package is offered.

## Topics

- ``TypstPackageSpec``
- ``TypstPackageVersion``
- ``TypstPackageArchive``
- ``TypstPackageIndexEntry``
