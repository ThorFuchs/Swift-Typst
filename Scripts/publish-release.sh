#!/bin/sh
# Publishes a Swift-Typst release whose manifest is already merged to main:
# the bridge release with the two CI-built assets, and the package tag.
# Run it on a Mac with Xcode, the GitHub CLI (logged in with write access) and
# Python 3, in an up-to-date checkout of main.
#
#   Scripts/publish-release.sh 1.2.0 <ci-run-id>
#
# See Documentation/RELEASE-<version>.md.
set -eu
version=${1:?"Usage: Scripts/publish-release.sh <version> <ci-run-id>"}
run=${2:?"Usage: Scripts/publish-release.sh <version> <ci-run-id>"}
case "$version" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) echo "The version must look like 1.2.0" >&2; exit 1 ;;
esac
repo=ThorFuchs/Swift-Typst
bridge="bridge-v$version"
tag="v$version"
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
step() { printf '\n==> %s\n' "$1"; }
checksum() { env -u TOOLCHAINS xcrun swift package compute-checksum "$1"; }

step "1/5 Checking main"
gh auth status > /dev/null
[ "$(git branch --show-current)" = main ] || { echo "Check out main first." >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "The working tree has changes." >&2; exit 1; }
git fetch --quiet origin main --tags
commit=$(git rev-parse HEAD)
[ "$commit" = "$(git rev-parse origin/main)" ] || { echo "main differs from origin/main; pull first." >&2; exit 1; }
if git rev-parse -q --verify "refs/tags/$tag" > /dev/null; then echo "The tag $tag exists already." >&2; exit 1; fi
grep -q "releases/download/$bridge/CTypstBridge-apple.zip" Package.swift \
  || { echo "Package.swift on main doesn't use $bridge; merge the release pull request first." >&2; exit 1; }
if grep -q 'pending the owner' Documentation/RELEASE-RISK-DECISION.md; then
  echo "The krilla risk decision for $version is still pending; record it first." >&2; exit 1
fi
apple_expected=$(grep 'let appleBridge' Package.swift | grep -o 'checksum: "[0-9a-f]*"' | cut -d'"' -f2)
portable_expected=$(grep 'let portableBridge' Package.swift | grep -o 'checksum: "[0-9a-f]*"' | cut -d'"' -f2)
echo "main is at $commit."

step "2/5 Downloading the assets of CI run $run"
work=$(mktemp -d "${TMPDIR:-/tmp}/swift-typst-release.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
conclusion=$(gh run view "$run" --repo "$repo" --json conclusion --jq .conclusion)
[ "$conclusion" = success ] || { echo "CI run $run is '$conclusion', not success." >&2; exit 1; }
gh run download "$run" --repo "$repo" --name release-asset-apple --dir "$work/apple"
gh run download "$run" --repo "$repo" --name release-asset-portable --dir "$work/portable"
apple="$work/apple/CTypstBridge-apple.zip"
portable="$work/portable/CTypstBridge-portable.zip"
[ "$(checksum "$apple")" = "$apple_expected" ] || { echo "CTypstBridge-apple.zip doesn't match Package.swift." >&2; exit 1; }
[ "$(checksum "$portable")" = "$portable_expected" ] || { echo "CTypstBridge-portable.zip doesn't match Package.swift." >&2; exit 1; }
echo "Both assets match Package.swift."

step "3/5 Creating the release $bridge and the tag $tag"
notes=$(sed -n "/^## $version/,/^## [0-9]/{/^## [0-9]/d;p;}" CHANGELOG.md)
gh release create "$bridge" "$apple" "$portable" --repo "$repo" --target "$commit" \
  --title "Swift-Typst $version" --notes "$notes"
git tag -a "$tag" -m "Swift-Typst $version" "$commit"
git push --quiet origin "$tag"

step "4/5 Checking the public assets"
gh release download "$bridge" --repo "$repo" --dir "$work/public"
[ "$(checksum "$work/public/CTypstBridge-apple.zip")" = "$apple_expected" ]
[ "$(checksum "$work/public/CTypstBridge-portable.zip")" = "$portable_expected" ]
echo "The published assets match Package.swift."

step "5/5 Building a clean consumer of $version"
mkdir -p "$work/consumer/Sources/Consumer"
cat > "$work/consumer/Package.swift" <<MANIFEST
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "Consumer",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/$repo.git", exact: "$version")],
    targets: [.executableTarget(name: "Consumer", dependencies: [.product(name: "SwiftTypst", package: "Swift-Typst")])]
)
MANIFEST
cat > "$work/consumer/Sources/Consumer/main.swift" <<'SOURCE'
import SwiftTypst
print("SwiftTypst linked")
SOURCE
(cd "$work/consumer" && env -u TOOLCHAINS xcrun swift build --scratch-path "$work/build" 2>&1 | tee "$work/build.log" | tail -5)
grep -q 'CTypstBridge-apple.zip' "$work/build.log" || echo "Note: the build log doesn't show the Apple asset download." >&2
if grep -q 'CTypstBridge-portable.zip' "$work/build.log"; then echo "The consumer downloaded the portable asset on macOS." >&2; exit 1; fi
printf '\nDone: %s and %s are published on %s.\n' "$bridge" "$tag" "$commit"
