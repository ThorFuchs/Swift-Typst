#!/usr/bin/env bash
# Builds the DocC archives of SwiftTypst and SwiftTypstUniverse without
# downloading or linking the binary bridge. Warnings, such as an unresolved
# link, fail the build. Runs on macOS and Linux.
#
#   bash Scripts/build-docc.sh [OUT [SOURCE]]
#
# OUT receives SwiftTypst and SwiftTypstUniverse, by default below
# .build/docc-archives; earlier archives there are replaced. SOURCE is the
# checkout to document, by default this one. Scripts/Docs/site.sh turns the
# archives into the documentation site.
#
# DOCS_SOURCE_URL, a GitHub blob URL of the documented commit, makes symbol
# pages link to their declaration.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
output="${1:-$root/.build/docc-archives}"
source_dir="$(cd "${2:-$root}" && pwd)"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/modules" "$work/cache"

# Use the host SDK. macOS keeps the deployment target of the package.
case "$(uname -s)" in
  Darwin) swiftc=(xcrun swiftc -target "$(uname -m)-apple-macosx14.0"); docc=(xcrun docc) ;;
  Linux) swiftc=(swiftc); docc=(docc) ;;
  *) echo "Unsupported DocC host" >&2; exit 1 ;;
esac

# The path below which GitHub Pages serves a module. SwiftTypst has been at the
# root since 1.0; its published addresses must keep working.
build() {
  local module="$1" base="$2"
  local options=()
  mkdir -p "$work/graphs/$module"
  "${swiftc[@]}" -emit-module -module-name "$module" -swift-version 6 \
    -I "$work/modules" -I "$source_dir/Sources/CTypstBridge/include" \
    -module-cache-path "$work/cache" \
    -emit-symbol-graph -emit-symbol-graph-dir "$work/graphs/$module" \
    -emit-module-path "$work/modules/$module.swiftmodule" \
    "$source_dir/Sources/$module"/*.swift
  if [[ -n "${DOCS_SOURCE_URL:-}" ]]; then
    options+=(--source-service github --source-service-base-url "$DOCS_SOURCE_URL" --checkout-path "$source_dir")
  fi
  rm -rf "${output:?}/$module"
  "${docc[@]}" convert "$source_dir/Sources/$module/$module.docc" \
    --additional-symbol-graph-dir "$work/graphs/$module" \
    --fallback-display-name "$module" \
    --fallback-bundle-identifier "com.thorfuchs.$module" \
    --output-dir "$output/$module" \
    --transform-for-static-hosting --hosting-base-path "$base" \
    ${options[@]+"${options[@]}"} --warnings-as-errors
  test -s "$output/$module/data/documentation/$(tr '[:upper:]' '[:lower:]' <<<"$module").json"
}

build SwiftTypst Swift-Typst
build SwiftTypstUniverse Swift-Typst/SwiftTypstUniverse
echo "DocC archives in $output"
