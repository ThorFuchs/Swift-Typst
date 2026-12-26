#!/usr/bin/env bash
# Builds and checks the documentation site for one source checkout.
#
#   bash Scripts/Docs/site.sh --out DIR [--source DIR] [--work DIR]
#        [--mode preview|release] [--tag TAG --date YYYY-MM-DD]
#
# The scripts, the page and the demonstrations come from this checkout (the
# tooling), the documented package from --source, by default this checkout.
#
#   1. Scripts/build-docc.sh         DocC archives of both modules
#   2. Documentation/Site/QuickStart, Showcase: built against the source and run
#   3. Scripts/Docs/site.py          the site
#   4. Scripts/Docs/check-site.py    links, versions, code, leaks
#
# --out and --work must be new or empty. With --work, steps 3 and 4 can be
# repeated alone while working on the page.
#
# Preview:  bash Scripts/Docs/site.sh --out /tmp/site && python3 Scripts/Docs/serve.py /tmp/site
# Adapted from Scripts/Docs/site.sh of Swift Math Engine (Apache-2.0).
set -euo pipefail

tooling="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source_dir="$tooling" out="" work="" mode=preview tag="" date=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) out="$2"; shift 2 ;;
    --source) source_dir="$2"; shift 2 ;;
    --work) work="$2"; shift 2 ;;
    --mode) mode="$2"; shift 2 ;;
    --tag) tag="$2"; shift 2 ;;
    --date) date="$2"; shift 2 ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
[[ -n "$out" ]] || { echo "usage: site.sh --out DIR [options]" >&2; exit 2; }
source_dir="$(cd "$source_dir" && pwd)"
work="${work:-$(mktemp -d)}"
mkdir -p "$work"
work="$(cd "$work" && pwd)"
[[ -z "$(ls -A "$work")" ]] || { echo "error: $work is not empty" >&2; exit 2; }
sha="$(git -C "$source_dir" rev-parse HEAD)"
tooling_sha="$(git -C "$tooling" rev-parse HEAD)"
echo "== Documenting $sha ($mode) with the tooling at $tooling_sha"

echo "== 1. DocC"
DOCS_SOURCE_URL="https://github.com/ThorFuchs/Swift-Typst/blob/$sha" \
  bash "$tooling/Scripts/build-docc.sh" "$work/archives" "$source_dir"

echo "== 2. Results"
export SWIFT_TYPST_SOURCE="$source_dir"
design="$tooling/Documentation/Site"
mkdir -p "$work/results/quickstart"
swift build --package-path "$design/QuickStart" --scratch-path "$work/build-quickstart"
(cd "$work/results/quickstart" && "$work/build-quickstart/debug/QuickStart" | tee output.txt)
swift build --package-path "$design/Showcase" --scratch-path "$work/build-showcase"
"$work/build-showcase/debug/Showcase" "$source_dir/Examples/Documents" \
  "$design/QuickStart/Sources/QuickStart" "$work/results"

echo "== 3. Site"
python3 "$tooling/Scripts/Docs/site.py" --source "$source_dir" --sha "$sha" --tooling-sha "$tooling_sha" \
  --archives "$work/archives" --results "$work/results" --out "$out" --mode "$mode" --tag "$tag" --date "$date"

echo "== 4. Checks"
check=(python3 "$tooling/Scripts/Docs/check-site.py" "$out" --source "$source_dir" --work "$work" --expect-sha "$sha")
if [[ "$mode" == release ]]; then check+=(--expect-version "${tag#v}"); fi
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then check+=(--report "$GITHUB_STEP_SUMMARY"); fi
"${check[@]}"
