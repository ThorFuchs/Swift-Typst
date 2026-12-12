#!/usr/bin/env python3
"""Build the two bridge release assets from individually packaged variants.

    make-release-assets.py <variant ZIPs or directories...> --output <dir> [--tag bridge-v1.2.0]

Writes, deterministically:

* CTypstBridge-apple.zip     macOS and iOS variants (resolved on macOS hosts)
* CTypstBridge-portable.zip  Linux and WASI variants (resolved on other hosts)
* SHA256SUMS                 SwiftPM checksums of both ZIPs
* RELEASE-ASSETS.md          sizes, checksums and the Package.swift command

Every variant of a group is required. The inputs are verified by
merge-artifacts.py and package-artifact.py (checksums, provenance, notices).
"""
import argparse
import hashlib
import json
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GROUPS = {
    "apple": ["arm64-apple-macosx", "x86_64-apple-macosx", "arm64-apple-ios", "arm64-apple-ios-simulator"],
    "portable": ["x86_64-unknown-linux-gnu", "aarch64-unknown-linux-gnu", "x86_64-swift-linux-musl",
                 "aarch64-swift-linux-musl", "wasm32-unknown-wasip1"],
}
PREFIX = "CTypstBridge.artifactbundle/"


def digest(path):
    sha = hashlib.sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            sha.update(chunk)
    return sha.hexdigest()


def triples(path):
    with zipfile.ZipFile(path) as archive:
        info = json.loads(archive.read(PREFIX + "info.json"))
    return [v["supportedTriples"][0] for v in info["artifacts"]["CTypstBridge"]["variants"]]


def run(script, *args):
    result = subprocess.run([sys.executable, str(ROOT / "Scripts" / script), *map(str, args)],
                            capture_output=True, text=True)
    if result.returncode:
        raise SystemExit(f"{script} failed:\n{result.stdout}{result.stderr}")
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("inputs", type=Path, nargs="+", help="variant ZIPs, or directories searched for *.zip")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--tag", default="bridge-v1.2.0", help="release tag used in the printed instructions")
    parser.add_argument("--only", choices=sorted(GROUPS), action="append", help="build only these groups")
    args = parser.parse_args()
    groups = {name: GROUPS[name] for name in (args.only or GROUPS)}

    zips = []
    for path in args.inputs:
        zips += sorted(path.rglob("*.zip")) if path.is_dir() else [path]
    members = {name: [] for name in groups}
    for path in zips:
        found = triples(path)
        owners = {name for name, wanted in GROUPS.items() if set(found) & set(wanted)}
        if len(owners) != 1 or not set(found) <= set(GROUPS[next(iter(owners))]):
            raise SystemExit(f"{path} mixes or lacks known release groups: {', '.join(found)}")
        owner = owners.pop()
        if owner in members:
            members[owner].append(path)

    args.output.mkdir(parents=True, exist_ok=True)
    rows = []
    with tempfile.TemporaryDirectory() as temp:
        for name, wanted in groups.items():
            if not members[name]:
                raise SystemExit(f"No variants for the {name} asset")
            bundle = Path(temp) / name / "CTypstBridge.artifactbundle"
            run("merge-artifacts.py", bundle, *members[name])
            output = args.output / f"CTypstBridge-{name}.zip"
            requirements = [item for triple in wanted for item in ("--require", triple)]
            run("package-artifact.py", output, "--bundle", bundle, *requirements)
            if sorted(triples(output)) != sorted(wanted):
                raise SystemExit(f"{output.name} does not contain exactly: {', '.join(wanted)}")
            rows.append((name, output, digest(output), output.stat().st_size, wanted))

    (args.output / "SHA256SUMS").write_text("".join(f"{sha}  {path.name}\n" for _, path, sha, _, _ in rows))
    checksums = " ".join(f"--{name}-checksum {sha}" for name, _, sha, _, _ in rows)
    lines = [f"# Bridge release assets for `{args.tag}`", "",
             "| Asset | Variants | Size | SwiftPM checksum |", "| --- | --- | ---: | --- |"]
    lines += [f"| `{path.name}` | {', '.join(wanted)} | {size / 1_048_576:.1f} MiB | `{sha}` |"
              for _, path, sha, size, wanted in rows]
    if len(rows) == len(GROUPS):
        lines += ["", "Configure the release manifest with:", "", "```sh",
                  f"python3 Scripts/configure-binary-target.py --release-tag {args.tag} {checksums}", "```"]
    (args.output / "RELEASE-ASSETS.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
