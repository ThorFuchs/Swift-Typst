#!/bin/sh
# Prelinks the Rust static library for an Apple target into an archive that
# exports only the bridge's C API (the swift_typst_* functions of the header).
# The Rust standard library and every dependency become private, so the bridge
# can share an app with other Rust libraries, such as Swift-VectorKit's bridge.
# Linking two plain Rust static libraries fails with duplicate symbols such as
# _rust_eh_personality; see
# https://github.com/ThorFuchs/Swift-VectorKit/tree/main/Spike/LinkProbe
# Usage: Scripts/prelink-apple.sh <rust-target> <input.a> <output.a>
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
target=${1:?"Usage: prelink-apple.sh <rust-target> <input.a> <output.a>"}
input=${2:?"Usage: prelink-apple.sh <rust-target> <input.a> <output.a>"}
output=${3:?"Usage: prelink-apple.sh <rust-target> <input.a> <output.a>"}
case "$target" in
  aarch64-apple-darwin) triple=arm64-apple-macos14.0 sdk=macosx ;;
  x86_64-apple-darwin) triple=x86_64-apple-macos14.0 sdk=macosx ;;
  aarch64-apple-ios) triple=arm64-apple-ios17.0 sdk=iphoneos ;;
  aarch64-apple-ios-sim) triple=arm64-apple-ios17.0-simulator sdk=iphonesimulator ;;
  x86_64-apple-ios) triple=x86_64-apple-ios17.0-simulator sdk=iphonesimulator ;;
  *) echo "Not an Apple target: $target" >&2; exit 1 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/swift-typst-prelink.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
# The exported symbols are the functions declared in the C header.
grep -o 'swift_typst_[a-z_]*(' "$root/Sources/CTypstBridge/include/typst_bridge.h" \
  | tr -d '(' | sort -u | sed 's/^/_/' > "$work/exports.txt"
# Always Xcode's default toolchain: an open-source Swift toolchain selected by
# TOOLCHAINS brings its own clang, whose relocatable link treats the export
# list differently.
unset TOOLCHAINS
sysroot=$(xcrun --sdk "$sdk" --show-sdk-path)
# A relocatable link through the clang driver, which passes the platform version to ld.
xcrun clang -target "$triple" -isysroot "$sysroot" -r -nostdlib \
  -Wl,-exported_symbols_list,"$work/exports.txt" -Wl,-all_load "$input" \
  -o "$work/swift_typst_bridge.o"
mkdir -p "$(dirname "$output")"
rm -f "$output"
xcrun libtool -static -o "$output" "$work/swift_typst_bridge.o" 2>/dev/null
exported=$(nm -gU "$output" | awk 'NF == 3 { print $3 }' | sort)
if [ "$exported" != "$(cat "$work/exports.txt")" ]; then
  echo "The prelinked archive exports other symbols than the header declares:" >&2
  printf '%s\n' "$exported" | diff - "$work/exports.txt" >&2 || true
  exit 1
fi
echo "Prelinked $target: $(wc -c < "$output" | tr -d ' ') bytes, $(wc -l < "$work/exports.txt" | tr -d ' ') exported symbols"
