#!/usr/bin/env python3
"""Switch the package between a local bridge and explicitly pinned release ZIPs.

Package.swift declares two bridge assets: `appleBridge` (macOS and iOS
variants, used on macOS hosts) and `portableBridge` (Linux and WASI variants,
used on other hosts).

    configure-binary-target.py --local
    configure-binary-target.py --release-tag bridge-v1.2.0 \\
        --apple-checksum <sha256> --portable-checksum <sha256>
    configure-binary-target.py --apple-url <url> --apple-checksum <sha256> \\
        --portable-url <url> --portable-checksum <sha256>
    configure-binary-target.py --apple-path CTypstBridge-apple.zip \\
        --portable-path CTypstBridge-portable.zip   # test downloaded assets
"""
import argparse
import re
from pathlib import Path
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parent.parent
REPOSITORY = "https://github.com/ThorFuchs/Swift-Typst"
ASSETS = {"apple": "CTypstBridge-apple.zip", "portable": "CTypstBridge-portable.zip"}
LOCAL = '.binaryTarget(name: "CTypstBridge", path: "Artifacts/CTypstBridge.artifactbundle")'
DECLARATION = re.compile(
    r'^let (appleBridge|portableBridge): Target = '
    r'(\.binaryTarget\(name: "CTypstBridge", (?:path: "[A-Za-z0-9._/-]+\.(?:zip|artifactbundle)"'
    r'|url: "[^"\n]*", checksum: "[0-9a-f]{64}")\))$', re.M)


def checked_url(parser, url):
    try:
        parts = urlsplit(url)
        port = parts.port
    except ValueError:
        parser.error("remote URL has an invalid host or port")
    if (not re.fullmatch(r"https://[A-Za-z0-9._~!$&'()*+,;=:@%/-]+", url)
            or not parts.hostname or parts.username is not None or parts.password is not None
            or port == 0 or not parts.path.endswith(".zip") or parts.query or parts.fragment):
        parser.error("remote URL must be an HTTPS ZIP URL without credentials, query, or fragment")
    return url


def checked_checksum(parser, name, value):
    if not value or not re.fullmatch(r"[0-9a-f]{64}", value):
        parser.error(f"--{name}-checksum must be a lowercase 64-character SHA-256")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--local", action="store_true", help="use a locally built artifact for both declarations")
    parser.add_argument("--release-tag", help="derive both URLs from this GitHub release tag")
    for name in ASSETS:
        parser.add_argument(f"--{name}-url", help=f"immutable HTTPS URL of the {name} bridge ZIP")
        parser.add_argument(f"--{name}-checksum", help=f"SwiftPM SHA-256 checksum of the {name} bridge ZIP")
        parser.add_argument(f"--{name}-path", help=f"package-relative path of a local {name} bridge ZIP")
    parser.add_argument("--manifest", type=Path, default=ROOT / "Package.swift")
    args = parser.parse_args()

    remote = {name: (getattr(args, f"{name}_url"), getattr(args, f"{name}_checksum")) for name in ASSETS}
    paths = {name: getattr(args, f"{name}_path") for name in ASSETS}
    if args.local or any(paths.values()):
        if args.release_tag or any(url or checksum for url, checksum in remote.values()):
            parser.error("--local and local paths cannot be combined with remote settings")
        if args.local and any(paths.values()):
            parser.error("--local cannot be combined with local paths")
        replacements = {}
        for name, path in paths.items():
            if args.local:
                replacements[name] = LOCAL
            elif not path or not re.fullmatch(r"[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*\.zip", path) or ".." in path.split("/"):
                parser.error(f"--{name}-path must be a relative path to a ZIP inside the package")
            else:
                replacements[name] = f'.binaryTarget(name: "CTypstBridge", path: "{path}")'
    else:
        if args.release_tag:
            if not re.fullmatch(r"[A-Za-z0-9._-]+", args.release_tag):
                parser.error("--release-tag contains unsupported characters")
            if any(url for url, _ in remote.values()):
                parser.error("--release-tag cannot be combined with explicit URLs")
            remote = {name: (f"{REPOSITORY}/releases/download/{args.release_tag}/{asset}", remote[name][1])
                      for name, asset in ASSETS.items()}
        replacements = {}
        for name, (url, checksum) in remote.items():
            if not url:
                parser.error(f"--{name}-url or --release-tag is required")
            url = checked_url(parser, url)
            checksum = checked_checksum(parser, name, checksum)
            replacements[name] = f'.binaryTarget(name: "CTypstBridge", url: "{url}", checksum: "{checksum}")'

    source = args.manifest.read_text()
    found = DECLARATION.findall(source)
    names = sorted(variable for variable, _ in found)
    if names != ["appleBridge", "portableBridge"] or source.count('.binaryTarget(') != 2:
        raise SystemExit("Expected exactly one appleBridge and one portableBridge binary declaration")
    result = DECLARATION.sub(lambda m: f"let {m[1]}: Target = {replacements[m[1].removesuffix('Bridge')]}", source)
    if result != source:
        args.manifest.write_text(result)
    print("Configured " + ("local bridge" if args.local else "local bridge ZIPs" if any(paths.values()) else "remote bridge ZIPs"))


if __name__ == "__main__":
    main()
