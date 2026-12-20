"""Check the public API baseline and documentation example tools."""
import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path

root = Path(__file__).resolve().parents[1]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, root / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


api = load("api", "Tools/API/api.py")
examples = load("doc_examples", "Scripts/doc-examples.py")


def symbol(path, kind, uri=None, doc=None, declaration="", parameters=None, returns="()"):
    value = {
        "identifier": {"precise": "s:" + ".".join(path)},
        "pathComponents": path,
        "kind": {"identifier": kind},
        "declarationFragments": [{"spelling": declaration}],
        "functionSignature": {"parameters": parameters or [], "returns": [{"spelling": returns}]},
    }
    if uri:
        value["location"] = {"uri": uri, "position": {"line": 0}}
    if doc is not None:
        value["docComment"] = {"lines": [{"text": line} for line in doc]}
    return value


class APIBaselineTests(unittest.TestCase):
    def lines(self, module, symbols, relationships=()):
        with tempfile.TemporaryDirectory() as temp:
            with open(os.path.join(temp, module + ".symbols.json"), "w") as handle:
                json.dump({"symbols": symbols, "relationships": list(relationships)}, handle)
            undocumented = set()
            return api.module_lines(temp, module, undocumented), undocumented

    def test_reexported_symbols_are_left_out(self):
        own = symbol(["TypstUniverse"], "swift.class", "file:///x/Sources/SwiftTypstUniverse/A.swift", ["Doc."], "actor TypstUniverse")
        reexported = symbol(["TypstSession"], "swift.class", "file:///x/Sources/SwiftTypst/B.swift", ["Doc."], "class TypstSession")
        lines, undocumented = self.lines("SwiftTypstUniverse", [own, reexported], [
            {"kind": "conformsTo", "source": "s:TypstSession", "target": "s:Sendable", "targetFallback": "Swift.Sendable"},
            {"kind": "conformsTo", "source": "s:TypstUniverse", "target": "s:Sendable", "targetFallback": "Swift.Sendable"},
        ])
        self.assertEqual(lines, ["TypstUniverse: actor TypstUniverse", "TypstUniverse: conforms to Swift.Sendable"])
        self.assertEqual(undocumented, set())

    def test_callable_needs_parameters_returns_and_throws(self):
        function = symbol(["TypstSession", "svg(page:)"], "swift.method", "file:///x/Sources/SwiftTypst/S.swift",
                          ["One page as SVG."], "func svg(page: Int) throws -> String?",
                          parameters=[{"name": "page"}], returns="String?")
        _, undocumented = self.lines("SwiftTypst", [function])
        self.assertEqual(len(undocumented), 1)
        self.assertIn("(no Parameters, Returns, Throws)", next(iter(undocumented)))

    def test_documented_callable_passes(self):
        function = symbol(["TypstSession", "svg(page:)"], "swift.method", "file:///x/Sources/SwiftTypst/S.swift",
                          ["One page as SVG.", "- Parameter page: The page.", "- Returns: SVG.", "- Throws: An error."],
                          "func svg(page: Int) throws -> String?", parameters=[{"name": "page"}], returns="String?")
        _, undocumented = self.lines("SwiftTypst", [function])
        self.assertEqual(undocumented, set())


class DocExampleTests(unittest.TestCase):
    def test_skip_marker_and_indentation(self):
        lines = [
            "<!-- doc-examples: skip -->",
            "```swift",
            ".package(url: \"x\", from: \"1.0.0\")",
            "```",
            "Text.",
            "  ```swift",
            "  let a = 1",
            "  ```",
        ]
        self.assertEqual(list(examples.blocks(lines)), [(7, "let a = 1")])

    def test_source_file_wraps_body_and_keeps_imports(self):
        text = examples.source_file("README.md:1", ["SwiftTypst"], "import SwiftTypstUniverse\nlet x = try await f()")
        self.assertIn("import SwiftTypstUniverse\nimport SwiftTypst\n", text)
        self.assertIn("@MainActor private func example() async throws {\n    let x = try await f()\n}", text)

    def test_doc_comments_are_unwrapped(self):
        with tempfile.NamedTemporaryFile("w", suffix=".swift", delete=False) as handle:
            handle.write("/// ```swift\n/// let a = 1\n/// ```\nlet b = 2\n")
        try:
            self.assertEqual(list(examples.blocks(examples.doc_comment_lines(handle.name))), [(2, "let a = 1")])
        finally:
            os.unlink(handle.name)


if __name__ == "__main__":
    unittest.main()
