# Diagnostics and resource boundaries

Inspect structured warnings and errors, and understand the wrapper's limits.

## Handle diagnostics

Successful compiles expose warnings through ``TypstCompileResult/warnings``.
Failures throw ``TypstError``, which includes a stable wrapper code and any
available Typst diagnostics:

```swift
import SwiftTypst

do {
    let result = try TypstCompiler().compile("#let x = (")
    for warning in result.warnings { print(warning.message) }
} catch let error as TypstError {
    print(error.code.rawValue)
    for diagnostic in error.diagnostics {
        print(diagnostic.message)
        if let range = diagnostic.range {
            print("\(range.path): bytes \(range.start)..<\(range.end)")
        }
    }
}
```

A ``TypstSourceRange`` is zero-based and half-open, measured in UTF-8 bytes.
Diagnostic paths identify the virtual source; paths for packages include the
package identity. Hints and trace entries may have their own ranges.

## Bound input and output

``TypstResourceLimits`` can cap the aggregate supplied file and font bytes and
the returned PDF size. The output limit is checked after PDF export. These
limits don't bound peak memory, execution time, or internal compiler work.

The memoization cache is bounded by ``TypstCompileOptions/cacheRetention``,
not by a byte limit. ``TypstCancellationToken`` stops a compile between its
phases but cannot interrupt layout or export.

Calls that run Typst use a 64 MiB stack, whatever thread they are made on, so
deeply nested documents, values and SVG images report an error or compile
instead of overflowing the small stack of a Swift concurrency or GCD thread. On
WASI the host sets the stack size. Extreme nesting, such as XML data nested
100,000 levels deep, can still overflow the stack and end the process.

The compiler runs in process and does not provide preemptive cancellation, a
general sandbox, or hard isolation. For untrusted documents requiring strict time or
memory guarantees, use an appropriately isolated host process and enforce those
limits outside SwiftTypst.
