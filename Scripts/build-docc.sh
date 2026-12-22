#!/bin/sh
# Build native symbol graphs without downloading or linking the binary bridge.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
output=${1:-"$root/.build/docc-site"}
work="$root/.build/docc-work"
mkdir -p "$work/graphs" "$work/modules" "$work/cache"
rm -f "$work/graphs"/*.json
# Use the host SDK. macOS keeps the deployment target of the package.
compile_module() {
  case "$(uname -s)" in
    Darwin) xcrun swiftc -target "$(uname -m)-apple-macosx14.0" "$@" ;;
    Linux) swiftc "$@" ;;
    *) echo "Unsupported DocC host" >&2; return 1 ;;
  esac
}
convert_docs() {
  if [ "$(uname -s)" = Darwin ]; then xcrun docc convert "$@"; else docc convert "$@"; fi
}
compile_module -emit-module -module-name SwiftTypst -swift-version 6 \
  -I "$root/Sources/CTypstBridge/include" \
  -module-cache-path "$work/cache" \
  -emit-symbol-graph -emit-symbol-graph-dir "$work/graphs" \
  -emit-module-path "$work/modules/SwiftTypst.swiftmodule" \
  "$root"/Sources/SwiftTypst/*.swift
convert_docs "$root/Sources/SwiftTypst/SwiftTypst.docc" \
  --additional-symbol-graph-dir "$work/graphs" \
  --fallback-display-name SwiftTypst \
  --fallback-bundle-identifier com.thorfuchs.SwiftTypst \
  --output-dir "$output" \
  --transform-for-static-hosting --hosting-base-path Swift-Typst \
  --warnings-as-errors
# Direct the project root to the module reference, with a usable no-JS link.
printf '%s\n' '<!doctype html><html lang="en"><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=/Swift-Typst/documentation/swifttypst/"><title>SwiftTypst documentation</title><a href="/Swift-Typst/documentation/swifttypst/">SwiftTypst documentation</a></html>' > "$output/index.html"
touch "$output/.nojekyll"
test -s "$output/data/documentation/swifttypst.json"
for route in swifttypst swifttypst/gettingstarted swifttypst/projectsandresources swifttypst/repeatedcompilation swifttypst/diagnosticsandsafety swifttypst/packages swifttypst/typstcompiler; do
  test -s "$output/documentation/$route/index.html"
done
# Check the experimental SwiftTypstUniverse reference too. It is not published
# yet; the build fails on broken links or missing documentation.
mkdir -p "$work/universe-graphs"
rm -f "$work/universe-graphs"/*.json
compile_module -emit-module -module-name SwiftTypstUniverse -swift-version 6 \
  -I "$work/modules" -I "$root/Sources/CTypstBridge/include" \
  -module-cache-path "$work/cache" \
  -emit-symbol-graph -emit-symbol-graph-dir "$work/universe-graphs" \
  -emit-module-path "$work/modules/SwiftTypstUniverse.swiftmodule" \
  "$root"/Sources/SwiftTypstUniverse/*.swift
rm -rf "$work/universe-site"
convert_docs "$root/Sources/SwiftTypstUniverse/SwiftTypstUniverse.docc" \
  --additional-symbol-graph-dir "$work/universe-graphs" \
  --fallback-display-name SwiftTypstUniverse \
  --fallback-bundle-identifier com.thorfuchs.SwiftTypstUniverse \
  --output-dir "$work/universe-site" \
  --warnings-as-errors
printf 'DocC site built at %s\n' "$output"
