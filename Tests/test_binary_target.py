"""Verify release-manifest changes without publishing or downloading an asset."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "Scripts/configure-binary-target.py"
APPLE_URL = "https://github.com/example/typst/releases/download/bridge-1/CTypstBridge-apple.zip"
PORTABLE_URL = "https://github.com/example/typst/releases/download/bridge-1/CTypstBridge-portable.zip"
APPLE, PORTABLE = "a" * 64, "b" * 64


class BinaryTargetTests(unittest.TestCase):
    def run_config(self, manifest, *args):
        return subprocess.run([sys.executable, str(SCRIPT), "--manifest", str(manifest), *args],
                              capture_output=True, text=True)

    def manifest(self, directory):
        manifest = Path(directory) / "Package.swift"
        manifest.write_text((ROOT / "Package.swift").read_text())
        return manifest

    def test_remote_and_local_round_trip(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = self.manifest(directory)
            local = self.run_config(manifest, "--local")
            self.assertEqual(local.returncode, 0, local.stderr)
            local_source = manifest.read_text()
            self.assertEqual(local_source.count('path: "Artifacts/CTypstBridge.artifactbundle"'), 2)
            remote = self.run_config(manifest, "--apple-url", APPLE_URL, "--apple-checksum", APPLE,
                                     "--portable-url", PORTABLE_URL, "--portable-checksum", PORTABLE)
            self.assertEqual(remote.returncode, 0, remote.stderr)
            source = manifest.read_text()
            self.assertIn(f'let appleBridge: Target = .binaryTarget(name: "CTypstBridge", url: "{APPLE_URL}", checksum: "{APPLE}")', source)
            self.assertIn(f'let portableBridge: Target = .binaryTarget(name: "CTypstBridge", url: "{PORTABLE_URL}", checksum: "{PORTABLE}")', source)
            local = self.run_config(manifest, "--local")
            self.assertEqual(local.returncode, 0, local.stderr)
            self.assertEqual(manifest.read_text(), local_source)

    def test_release_tag_derives_both_urls(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = self.manifest(directory)
            result = self.run_config(manifest, "--release-tag", "bridge-v9.9.9",
                                     "--apple-checksum", APPLE, "--portable-checksum", PORTABLE)
            self.assertEqual(result.returncode, 0, result.stderr)
            source = manifest.read_text()
            base = "https://github.com/ThorFuchs/Swift-Typst/releases/download/bridge-v9.9.9/"
            self.assertIn(f'url: "{base}CTypstBridge-apple.zip", checksum: "{APPLE}"', source)
            self.assertIn(f'url: "{base}CTypstBridge-portable.zip", checksum: "{PORTABLE}"', source)

    def test_local_zip_paths_for_downloaded_assets(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = self.manifest(directory)
            result = self.run_config(manifest, "--apple-path", "CTypstBridge-apple.zip",
                                     "--portable-path", "assets/CTypstBridge-portable.zip")
            self.assertEqual(result.returncode, 0, result.stderr)
            source = manifest.read_text()
            self.assertIn('let appleBridge: Target = .binaryTarget(name: "CTypstBridge", path: "CTypstBridge-apple.zip")', source)
            self.assertIn('path: "assets/CTypstBridge-portable.zip")', source)
            self.assertEqual(self.run_config(manifest, "--local").returncode, 0)
            for bad in ("../a.zip", "/tmp/a.zip", "a.tar"):
                with self.subTest(path=bad):
                    result = self.run_config(manifest, "--apple-path", bad, "--portable-path", "b.zip")
                    self.assertNotEqual(result.returncode, 0)

    def test_rejects_unsafe_inputs_without_changing_manifest(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = self.manifest(directory)
            original = manifest.read_text()
            for url, checksum in (("http://example.com/a.zip", APPLE),
                                  ("https://user@example.com/a.zip", APPLE),
                                  ("https://example.com/a.zip?token=secret", APPLE),
                                  ("https://example.com/a.zip", "bad"),
                                  ('https://example.com/"a.zip', APPLE)):
                with self.subTest(url=url, checksum=checksum):
                    result = self.run_config(manifest, "--apple-url", url, "--apple-checksum", checksum,
                                             "--portable-url", PORTABLE_URL, "--portable-checksum", PORTABLE)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertEqual(manifest.read_text(), original)
            for extra in (["--release-tag", "bad tag", "--apple-checksum", APPLE, "--portable-checksum", PORTABLE],
                          ["--apple-url", APPLE_URL, "--apple-checksum", APPLE],
                          ["--local", "--apple-checksum", APPLE]):
                with self.subTest(arguments=extra):
                    self.assertNotEqual(self.run_config(manifest, *extra).returncode, 0)
                    self.assertEqual(manifest.read_text(), original)

    def test_rejects_an_ambiguous_manifest(self):
        with tempfile.TemporaryDirectory() as directory:
            manifest = Path(directory) / "Package.swift"
            source = (ROOT / "Package.swift").read_text()
            duplicate = source + "\n" + source
            manifest.write_text(duplicate)
            result = self.run_config(manifest, "--local")
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(manifest.read_text(), duplicate)


if __name__ == "__main__":
    unittest.main()
