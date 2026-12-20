#!/usr/bin/env python3
"""Compiles every Swift example of the documentation.

Collects each ```swift block of README.md, of the DocC catalogs in
Sources/<Module>/<Module>.docc and of the documentation comments in Sources,
and builds them all in an outside package that depends on this checkout by
path. An outside package sees only public declarations, so a green build
means every example compiles against the public API as written.

Each block becomes one file. Its `import` lines stay at the top; the rest
becomes the body of an async throwing @MainActor function, so a block reads
like the inside of a function, with `try` and `await` where needed. A block in a DocC catalog or
a documentation comment also imports the product it documents; a block of the
README imports SwiftTypst and names any other import itself. A block that imports SwiftUI, AppKit, UIKit or
PDFKit is compiled only where that framework exists, so Linux builds the rest.

Examples may use the names in PRELUDE below (`project`, `session`, `text`,
…) without declaring them, so a short fragment can show one call. The prelude
only declares them; nothing runs.

To keep a block out, such as a fragment of a package manifest, put the line
`<!-- doc-examples: skip -->` before it; neither GitHub nor DocC shows it.

Usage:
  python3 Scripts/doc-examples.py           # extract and build
  python3 Scripts/doc-examples.py --list    # list the examples, build nothing
"""
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
PORTABLE = ['SwiftTypst', 'SwiftTypstUniverse']
APPLE = []
# Modules whose documentation comments are read through a product.
PRODUCT_OF = {}
# A block that imports one of these compiles only where the framework exists.
CONDITIONS = {'SwiftUI': 'canImport(SwiftUI)', 'AppKit': 'canImport(AppKit)',
              'UIKit': 'canImport(UIKit)', 'PDFKit': 'canImport(PDFKit)'}
# Placeholders that documentation fragments use without declaring them.
PRELUDE = """\
import Foundation
import SwiftTypst
import SwiftTypstUniverse

let text = "= Hello"
let source = text
let project = TypstProject(main: "main.typ", files: ["main.typ": .text(text)])
let compiler = TypstCompiler()
let session = try! TypstSession(project)
let token = TypstCancellationToken()
let cursorUTF8Offset = 0
let cursor = 0
let data = Data()
let interRegular = Data()
let interBold = Data()
let files: [String: TypstFile] = ["main.typ": .text(text)]
let spec = try! TypstPackageSpec("@preview/example:1.0.0")
let savedLock = TypstPackageLock()
struct SourceBlock: Decodable { let id: String; let start: Int; let end: Int }
func fetchArchive(for spec: TypstPackageSpec) async throws -> Data { Data() }
func show(_ spec: TypstPackageSpec, _ error: TypstUniverseError) {}
let newText = "= Hello, world"
let fixedDate = Date(timeIntervalSince1970: 0)
let documentID = "document-id"
let jetBrainsMono = Data()
let fonts = try! TypstFontSet(data: [interRegular, interBold])
let universe = TypstUniverse()
let newFolder = URL(fileURLWithPath: "/tmp/new-project")
func save(_ lock: TypstPackageLock) {}
func save(_ data: Data) {}
"""
FENCE = re.compile(r'^(\s*)```(\S*)\s*$')
SKIP = '<!-- doc-examples: skip -->'


def blocks(lines):
    """Yields (first line number, code) for each ```swift block of these lines."""
    start, code, indent, previous = None, [], '', ''
    for number, line in enumerate(lines, 1):
        match = FENCE.match(line)
        if start is None:
            if match and match.group(2) == 'swift' and previous != SKIP:
                start, code, indent = number + 1, [], match.group(1)
            if line.strip():
                previous = line.strip()
        elif match and match.group(2) == '':
            yield start, '\n'.join(code)
            start = None
        else:
            code.append(line[len(indent):] if line.startswith(indent) else line.lstrip())


def doc_comment_lines(path):
    """The file's lines with `///` comments unwrapped and all other lines blank."""
    result = []
    for line in open(path, encoding='utf-8').read().splitlines():
        stripped = line.lstrip()
        if stripped.startswith('///'):
            text = stripped[3:]
            result.append(text[1:] if text.startswith(' ') else text)
        else:
            result.append('')
    return result


def examples():
    """(location, implicit imports, code) for every example."""
    found = []
    readme = os.path.join(ROOT, 'README.md')
    for line, code in blocks(open(readme, encoding='utf-8').read().splitlines()):
        found.append((f'README.md:{line}', ['SwiftTypst'], code))
    for path in sorted(glob.glob(os.path.join(ROOT, 'Sources', '*', '*.docc', '**', '*.md'), recursive=True)):
        module = os.path.relpath(path, ROOT).split(os.sep)[1]
        for line, code in blocks(open(path, encoding='utf-8').read().splitlines()):
            found.append((f'{os.path.relpath(path, ROOT)}:{line}', [module], code))
    for path in sorted(glob.glob(os.path.join(ROOT, 'Sources', '*', '**', '*.swift'), recursive=True)):
        module = os.path.relpath(path, ROOT).split(os.sep)[1]
        product = PRODUCT_OF.get(module, module)
        if product not in PORTABLE + APPLE:
            continue
        for line, code in blocks(doc_comment_lines(path)):
            found.append((f'{os.path.relpath(path, ROOT)}:{line}', [product], code))
    return found


def source_file(location, implicit, code):
    imports, body = [], []
    for line in code.splitlines():
        if re.match(r'^(@\w+ )?import \w+', line) and not body:
            imports.append(line.strip())
        elif line.strip() or body:
            body.append(line)
    imported = {line.split()[-1] for line in imports}
    for module in implicit:
        if module not in imported:
            imports.append(f'import {module}')
            imported.add(module)
    conditions = sorted({CONDITIONS[module] for module in imported if module in CONDITIONS})
    text = [f'// {location}']
    if conditions:
        text.append('#if ' + ' && '.join(conditions))
    text += ['import Foundation'] + imports + [
        '',
        '@MainActor private func example() async throws {',
        *('    ' + line if line else '' for line in body),
        '}',
    ]
    if conditions:
        text.append('#endif')
    return '\n'.join(text) + '\n'


def main():
    found = examples()
    if '--list' in sys.argv:
        for location, _, _ in found:
            print(location)
        print(f'{len(found)} examples')
        return
    work = os.path.join(os.environ.get('RUNNER_TEMP') or tempfile.gettempdir(), 'doc-examples')
    shutil.rmtree(work, ignore_errors=True)
    sources = os.path.join(work, 'Sources', 'DocExamples')
    os.makedirs(sources)
    dependency = lambda name: f'.product(name: "{name}", package: "Swift-Typst")'
    with open(os.path.join(work, 'Package.swift'), 'w') as handle:
        handle.write(f'''// swift-tools-version: 6.0
import PackageDescription

let products: [Target.Dependency] = [{", ".join(map(dependency, PORTABLE))}]

let package = Package(
    name: "DocExamples",
    platforms: [.macOS(.v14), .iOS(.v17)],
    dependencies: [.package(name: "Swift-Typst", path: {ROOT!r})],
    targets: [.target(name: "DocExamples", dependencies: products)],
    swiftLanguageModes: [.v6]
)
'''.replace("'", '"'))
    with open(os.path.join(sources, 'Prelude.swift'), 'w') as handle:
        handle.write(PRELUDE)
    for number, (location, implicit, code) in enumerate(found, 1):
        with open(os.path.join(sources, f'Example{number:03}.swift'), 'w') as handle:
            handle.write(source_file(location, implicit, code))
    print(f'{len(found)} examples in {work}')
    build = subprocess.run(['swift', 'build', '--package-path', work], capture_output=True, text=True)
    output = re.sub(r'\x1b\[[0-9;]*m', '', build.stdout + build.stderr)
    if build.returncode != 0:
        # Name the documentation file beside each error in a generated file.
        for line in output.splitlines():
            match = re.match(r'(.*/Example(\d{3})\.swift):(\d+):\d+: error: (.*)', line)
            if match:
                location = found[int(match.group(2)) - 1][0]
                print(f'{location}: error: {match.group(4)}  [{os.path.basename(match.group(1))}:{match.group(3)}]')
        print('\n'.join(line for line in output.splitlines() if 'error:' in line or 'warning:' in line)[-8000:])
        sys.exit('Documentation examples do not compile.')
    print('Documentation examples: OK')


if __name__ == '__main__':
    main()
