# ``SwiftTypst``

Compile Typst documents to PDF from Swift with an embedded, in-process engine.

## Overview

SwiftTypst wraps Typst 0.15.1 in a synchronous, value-oriented Swift API. Supply
a source string for a quick conversion or a ``TypstProject`` containing files,
assets, local packages, and fonts. The compiler returns PDF bytes, page counts,
and structured warnings; failures carry structured diagnostics.

```swift
import Foundation
import SwiftTypst

let result = try TypstCompiler().compile("= Hello, Typst!")
try result.pdf.write(to: URL(fileURLWithPath: "hello.pdf"))
```

The published package includes a prebuilt bridge. It supports macOS, iOS, Linux,
and WASI on the variants listed in the repository README. On macOS hosts,
SwiftPM and Xcode download only the Apple variants. WASI support does not by
itself establish support for browser hosts.

Compilation is synchronous and can be expensive. Schedule work away from the
main actor in interactive applications. For editors that recompile on every
change, see <doc:RepeatedCompilation>. Supply all resources explicitly: the
compiler does not discover system fonts or fetch packages over the network;
it reports missing packages so the caller can supply them (see <doc:Packages>).

## Topics

### Essentials

- <doc:GettingStarted>
- ``TypstCompiler``
- ``TypstCompileResult``

### Documents and resources

- <doc:ProjectsAndResources>
- ``TypstProject``
- ``TypstFile``
- ``TypstPackage``
- ``TypstFontSet``

### Packages

- <doc:Packages>
- ``TypstPackageSpec``
- ``TypstPackageVersion``
- ``TypstPackageArchive``
- ``TypstPackageIndexEntry``

### Editors and live previews

- <doc:RepeatedCompilation>
- <doc:EditingSessions>
- ``TypstSession``
- ``TypstSession/Update``
- ``TypstLabelPosition``
- ``TypstJSON``
- ``TypstCancellationToken``

### Language services

- ``TypstCompletions``
- ``TypstCompletion``
- ``TypstHover``
- ``TypstDefinition``
- ``TypstJump``
- ``TypstDocumentPosition``
- ``TypstSemanticToken``
- ``TypstHeading``
- ``TypstFix``
- ``TypstHTMLDocument``
- ``TypstLabel``
- ``TypstCursorSide``
- ``TypstSourceMap``

### Configuration

- ``TypstCompileOptions``
- ``TypstPDFOptions``
- ``TypstPDFCreator``
- ``TypstPDFStandard``
- ``TypstPageRange``
- ``TypstClock``
- ``TypstResourceLimits``

### Diagnostics

- <doc:DiagnosticsAndSafety>
- ``TypstError``
- ``TypstDiagnostic``
- ``TypstSourceRange``

### Deprecated

- ``TypstPDFResult``
