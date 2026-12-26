# ``SwiftTypstUniverse``

Provide Typst Universe packages to SwiftTypst sessions: cached, downloaded,
checked and locked.

## Overview

SwiftTypst itself never uses the network. It reports the packages a document
imports and lacks; this library fetches them from
[Typst Universe](https://typst.app/universe), stores them on disk and adds them
to a `TypstSession`. The product is experimental until 2.0: its API
may still change in minor releases.

```swift
import SwiftTypstUniverse

let universe = TypstUniverse(lock: savedLock)
let resolution = try await universe.resolve(session)
for (spec, error) in resolution.unresolved {
    print(spec, error)          // show in the app's error list
}
save(try await universe.lock.jsonData())
let result = try session.compile()
```

``TypstUniverse/resolve(_:vendored:maximumRounds:progress:)`` compiles the session
(layout only), provides every missing package and compiles again, so packages
that packages import are found too.

### Cache and offline use

Packages are stored in the Typst CLI's layout
(`<cache>/<namespace>/<name>/<version>/`), see ``TypstPackageCache/default``.
A document whose packages were downloaded once compiles without network.
``TypstUniversePolicy/cacheOnly`` never touches the network; packages that are
not cached then end up in ``TypstResolution/unresolved`` as
``TypstUniverseError/offline(_:)``. On iOS the system may clear the cache when
storage runs low, so apps that must work offline should keep the packages of
a document with the document as well. `@local` packages are read from
``TypstPackageCache/localDirectory`` and never downloaded.

### Templates and the package browser

The index carries what a package browser needs: authors, keywords,
categories, disciplines, the compiler bound, the publication date and, for
template packages, the `[template]` section.
``TypstUniverse/latestPackages(refresh:)`` lists the newest version of every
package, ``TypstUniverse/templates(refresh:)`` only the templates, and
``TypstUniversePackageInfo/matches(_:)`` filters by search words.
``TypstUniverse/thumbnailURL(for:small:)`` is where Universe serves a
template's preview image.

``TypstUniverse/project(fromTemplate:)`` makes the files of a new project
from a template, as `typst init` does; ``TypstTemplateProject/write(to:)``
writes them without overwriting anything.

```swift
let templates = try await universe.templates()
let project = try await universe.project(fromTemplate: templates[0].spec)
try project.write(to: newFolder)   // then open newFolder/project.main
```

### Embedding packages

``TypstUniverse/copy(_:into:)`` copies a package into a folder with the CLI
layout, for example a project's own `typst-packages` folder. Pass such folders
as `vendored` to ``TypstUniverse/resolve(_:vendored:maximumRounds:progress:)``
and the project compiles without the cache or the network, also where the
cache was cleared. `typst compile --package-path` reads the same layout.

### Integrity

Typst Universe publishes no checksums. Downloads use HTTPS and are limited to
32 MiB, and `TypstPackageArchive` rejects unsafe or oversized
archives and manifests that don't match. ``TypstUniverse/lock`` records each
archive's SHA-256; pass it back in later sessions and a changed archive is
rejected with ``TypstUniverseError/checksumMismatch(_:expected:actual:)``.

### Platforms

macOS, iOS and Linux download with ``URLSessionTransport`` (on Linux through
`FoundationNetworking`). A sandboxed macOS app needs the
`com.apple.security.network.client` entitlement. On WASI there is no
`URLSession`: pass your own ``TypstUniverseTransport``. The library uses no
file timestamp or disk space APIs.

## Topics

### Resolving

- ``TypstUniverse``
- ``TypstResolution``
- ``TypstUniverseEvent``
- ``TypstUniversePolicy``
- ``TypstUniverseError``

### Templates

- ``TypstTemplateProject``

### Storage and integrity

- ``TypstPackageCache``
- ``TypstPackageLock``

### Index

- ``TypstUniversePackageInfo``

### Networking

- ``TypstUniverseTransport``
- ``URLSessionTransport``
- ``TypstHTTPResponse``
