"""Check the release decisions, the page template and the checks of the documentation site. No Swift needed."""
import importlib.util
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

root = Path(__file__).resolve().parents[1]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, root / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


resolve = load("resolve_release", "Scripts/Docs/resolve-release.py")
site = load("site_builder", "Scripts/Docs/site.py")
check = load("check_site", "Scripts/Docs/check-site.py")

A, B, C = "a" * 40, "b" * 40, "c" * 40
TAGS = {"v1.8.0": (A, "2026-12-21"), "v1.7.0": (B, "2026-12-19"), "bridge-v1.9.0": (C, "2026-12-22"), "v2.0.0-rc.1": (C, "2026-12-22")}


class ReleaseDecisionTests(unittest.TestCase):
    def rejected(self, reason, fatal, *arguments, tags=TAGS):
        with self.assertRaisesRegex(resolve.Rejected, reason) as caught:
            resolve.decide(*arguments, tags)
        self.assertEqual(caught.exception.fatal, fatal)

    def test_new_version_tag_is_published(self):
        plan = resolve.decide("push", {}, "refs/tags/v1.8.0", TAGS)
        self.assertEqual((plan["deploy"], plan["mode"], plan["sha"], plan["date"]), (True, "release", A, "2026-12-21"))

    def test_other_tags_build_nothing_and_do_not_fail(self):
        self.rejected("not the newest", False, "push", {}, "refs/tags/v1.7.0")
        self.rejected("not a stable", False, "push", {}, "refs/tags/v2.0.0-rc.1")
        self.rejected("not a stable", False, "push", {}, "refs/tags/bridge-v1.9.0")

    def test_main_publishes_the_newest_version_not_itself(self):
        for event in ("push", "workflow_dispatch"):
            plan = resolve.decide(event, {}, "refs/heads/main", TAGS)
            self.assertEqual((plan["tag"], plan["sha"], plan["deploy"]), ("v1.8.0", A, True))

    def test_other_refs_and_events_fail(self):
        self.rejected("only from main", True, "workflow_dispatch", {}, "refs/heads/topic")
        self.rejected("no stable version", True, "workflow_dispatch", {}, "refs/heads/main", tags={})
        self.rejected("does not build", True, "schedule", {}, "refs/heads/main")

    def test_pull_request_is_never_published(self):
        plan = resolve.decide("pull_request", {"pull_request": {"number": 7, "head": {"sha": C}}}, "refs/pull/7/merge", TAGS)
        self.assertEqual((plan["deploy"], plan["mode"], plan["sha"]), (False, "preview", C))

    def test_versions_compare_as_numbers(self):
        self.assertEqual(resolve.newest({"v1.9.0": (A, ""), "v1.10.0": (B, "")}), "v1.10.0")

    def test_recheck_refuses_a_stale_build(self):
        resolve.recheck("v1.8.0", A, TAGS)
        with self.assertRaisesRegex(resolve.Rejected, "no longer the newest"):
            resolve.recheck("v1.8.0", A, {**TAGS, "v1.8.1": (C, "")})
        with self.assertRaisesRegex(resolve.Rejected, "moved"):
            resolve.recheck("v1.8.0", B, TAGS)

    def test_tags_resolve_to_commits(self):
        with tempfile.TemporaryDirectory() as folder:
            def git(*arguments):
                return subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.org", "-c", "commit.gpgsign=false",
                                       "-c", "tag.gpgsign=false", *arguments], cwd=folder, check=True, capture_output=True, text=True).stdout.strip()
            git("init", "-q")
            git("commit", "-q", "--allow-empty", "-m", "one")
            git("tag", "v1.0.0")
            git("tag", "-a", "v1.0.1", "-m", "annotated")
            head, before = git("rev-parse", "HEAD"), os.getcwd()
            os.chdir(folder)
            try:
                tags = resolve.git_tags()
            finally:
                os.chdir(before)
        self.assertEqual({tag: sha for tag, (sha, _) in tags.items()}, {"v1.0.0": head, "v1.0.1": head})
        self.assertRegex(tags["v1.0.1"][1], r"^\d{4}-\d\d-\d\d$")


class TemplateTests(unittest.TestCase):
    def test_blocks_and_inserted_braces(self):
        values = {"a": "1", "typst": "{{ x }}"}
        text = site.render("<!-- if:preview -->\nP\n<!-- endif:preview -->\n{{a}} {{typst}}", {"release"}, values.__getitem__)
        self.assertEqual(text, "1 {{ x }}")
        with self.assertRaisesRegex(site.SiteError, "unbalanced"):
            site.render("<!-- if:preview -->", set(), str)

    def test_snippet_is_cut_once_and_dedented(self):
        program = "func f() {\n    // snippet:a\n    let x = 1\n    if x {\n    }\n    // end\n}\n"
        self.assertEqual(site.snippet("a", [program]), "let x = 1\nif x {\n}")
        for name, sources in (("b", [program]), ("a", [program, program])):
            with self.assertRaisesRegex(site.SiteError, "snippets named"):
                site.snippet(name, sources)

    def test_tokens_and_marks_use_byte_offsets(self):
        panel = {"id": "p", "source": "é <b>", "tokens": [{"start": 0, "end": 6, "tag": "outer"}, {"start": 3, "end": 6, "tag": "inner"}],
                 "marks": [{"start": 3, "end": 6, "kind": "pin"}]}
        self.assertEqual(site.highlighted(panel), '<span class="t-outer">é </span><span class="pin" aria-hidden="true">1</span>'
                                                  '<span class="t-inner m-pin">&lt;b&gt;</span>')
        panel["marks"] = [{"start": 3, "end": 9, "kind": "pin"}]
        with self.assertRaisesRegex(site.SiteError, "outside"):
            site.highlighted(panel)

    def test_page_names_existing_snippets_and_examples(self):
        """What the page takes from this checkout exists, so a rename fails here and not in the site build."""
        page = (root / "Documentation/Site/index.html").read_text()
        programs = [p.read_text() for p in (root / "Documentation/Site/Showcase/Sources/Showcase").glob("*.swift")]
        kinds = {"snippet": 0, "example": 0, "src": 0, "tool": 0}
        for key in site.PLACEHOLDER.findall(page):
            kind, *arguments = key.split("|") if "|" in key else key.split(":", 1)
            if kind == "snippet":
                self.assertTrue(site.snippet(arguments[0], programs))
            elif kind == "example":
                self.assertGreater(len(site.swift_blocks((root / arguments[1]).read_text())), int(arguments[2]), key)
            elif kind in ("src", "tool"):
                self.assertTrue((root / arguments[0]).exists(), key)
            else:
                continue
            kinds[kind] += 1
        self.assertTrue(all(kinds.values()), kinds)

    def test_readme_names_the_version(self):
        config = json.loads((root / "Documentation/Site/site.json").read_text())
        self.assertRegex((root / config["version"]["file"]).read_text(), config["version"]["pattern"])


class CheckTests(unittest.TestCase):
    def checker(self, files):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        info = {"repository": "o/r", "pathPrefix": "/r/", "commit": A, "toolingCommit": B, "tag": None, "version": "1.0.0",
                "mode": "preview", "modules": {}}
        for name, text in {"index.html": '<p id="top">', "build-info.json": json.dumps(info), **files}.items():
            path = Path(folder.name, name)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        return check.Checker(SimpleNamespace(site=folder.name, source=folder.name + "-source", work=None))

    def test_links(self):
        good = ["ok.html", "/r/ok.html", "/r/#top", "#here", f"https://github.com/o/r/blob/{A}/x", f"https://github.com/o/r/tree/{B}/x",
                "https://github.com/o/r/issues"]
        bad = ["gone.html", "/ok.html", "/r/#gone", "#gone", "http://example.org/", "../../x", "https://github.com/o/r/blob/main/x"]
        checker = self.checker({"ok.html": '<p id="here">' + "".join(f'<a href="{u}">x</a>' for u in good + bad)})
        checker.links()
        self.assertEqual(len(checker.problems), len(bad), checker.problems)
        for url in bad:
            self.assertTrue(any(f" {url} " in problem for problem in checker.problems), url)

    def test_leaks(self):
        checker = self.checker({"a.html": "see /home/runner/work", "b.json": '"/tmp/x"', "c.html": "at https://example.org/home"})
        checker.leaks()
        self.assertEqual(len(checker.problems), 2, checker.problems)

    def test_broken_results(self):
        checker = self.checker({"results/a.pdf": "%PDF-1.7 cut off", "results/a.svg": "<svg/>", "results/a.json": "{}"})
        checker.results()
        self.assertEqual(len(checker.problems), 2, checker.problems)


if __name__ == "__main__":
    unittest.main()
