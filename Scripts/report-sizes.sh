#!/bin/sh
# Report the bridge archive size and the linked size of a Release consumer.
# Usage: report-sizes.sh <triple> [linked binary]
# Without a binary, builds Tests/Consumer in the release configuration.
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
triple=${1:?"Usage: report-sizes.sh <triple> [linked binary]"}
binary=${2:-}
archive="$root/Artifacts/CTypstBridge.artifactbundle/lib/$triple/libswift_typst_bridge.a"
if [ -z "$binary" ]; then
  swift build --package-path "$root/Tests/Consumer" -c release >/dev/null
  binary="$(swift build --package-path "$root/Tests/Consumer" -c release --show-bin-path)/Consumer"
fi
stripped=$(mktemp "${TMPDIR:-/tmp}/swift-typst-size.XXXXXX")
trap 'rm -f "$stripped"' EXIT HUP INT TERM
cp "$binary" "$stripped"
case "$triple" in
  *apple*) strip -x "$stripped" ;;
  *) strip "$stripped" ;;
esac
size() { wc -c < "$1" | tr -d ' '; }
report="| $triple | $( [ -f "$archive" ] && size "$archive" || echo n/a ) | $(size "$binary") | $(size "$stripped") |"
echo "Bridge archive, linked Release binary, stripped binary (bytes):"
echo "$report"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "| Target | Bridge .a | Release binary | Stripped |"
    echo "| --- | ---: | ---: | ---: |"
    echo "$report"
  } >> "$GITHUB_STEP_SUMMARY"
fi
