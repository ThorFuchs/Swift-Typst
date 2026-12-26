#!/usr/bin/env python3
"""Assembles the documentation site from DocC archives and recorded results.

    index.html, 404.html, assets/   the landing page, from Documentation/Site
    documentation/, data/, …        DocC of SwiftTypst, at its address since 1.0
    SwiftTypstUniverse/             DocC of SwiftTypstUniverse
    results/                        what the quick start and the showcase wrote
    build-info.json                 version, tag, commit and module routes

Version, examples, DocC and results come from the documented checkout; the page
and the demonstrations from this one. Swift code on the page is cut from the
programs that ran. A placeholder that names a missing file, page or snippet
stops the build. Scripts/Docs/site.sh runs this script.

Adapted from Scripts/Docs/site.py of Swift Content Collections and Swift Math
Engine (Apache-2.0).
"""
import argparse
import datetime
import glob
import html
import json
import os
import re
import shutil
import sys
import textwrap

TOOLING = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
DESIGN = os.path.join(TOOLING, 'Documentation', 'Site')
SHOWCASE = os.path.join(DESIGN, 'Showcase', 'Sources', 'Showcase')
BLOCK = re.compile(r'[ \t]*<!-- if:([a-z]+) -->\n?(.*?)[ \t]*<!-- endif:\1 -->\n?', re.S)
PLACEHOLDER = re.compile(r'\{\{([^{}]+)\}\}')


class SiteError(Exception):
    pass


def read(path):
    try:
        with open(path, encoding='utf-8') as f:
            return f.read()
    except FileNotFoundError:
        raise SiteError(f'no file {path}') from None


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)


def esc(text):
    return html.escape(str(text), quote=True)


def render(text, flags, resolve):
    """Fills <!-- if:NAME --> blocks, then every {{placeholder}} once."""
    text = BLOCK.sub(lambda m: m.group(2) if m.group(1) in flags else '', text)
    if re.search(r'<!-- (end)?if:', text):
        raise SiteError('unbalanced template block')
    return PLACEHOLDER.sub(lambda m: str(resolve(m.group(1))), text)


def snippet(name, sources):
    """The lines between `// snippet:NAME` and the next `// end` in one of the texts."""
    found = [m.group(1) for text in sources
             for m in re.finditer(rf'^[ \t]*// snippet:{re.escape(name)}\n(.*?)^[ \t]*// end$', text, re.S | re.M)]
    if len(found) != 1:
        raise SiteError(f'{len(found)} snippets named {name}')
    return textwrap.dedent(found[0]).rstrip()


def swift_blocks(markdown):
    return re.findall(r'^```swift\n(.*?)^```$', markdown, re.S | re.M)


def highlighted(panel):
    """A Typst source as HTML: the engine's tokens as classes, and the panel's marks. Offsets are UTF-8 bytes."""
    data = panel['source'].encode()
    spans = [(t['start'], t['end'], f't-{t["tag"]}') for t in panel['tokens']]
    marks = [(m['start'], m['end'], f'm-{m["kind"]}') for m in panel['marks']]
    for start, end, name in spans + marks:
        if not 0 <= start <= end <= len(data):
            raise SiteError(f'{panel["id"]}: {name} at {start}..<{end} is outside the source')
    cuts = sorted({0, len(data), *(p for s in spans + marks for p in s[:2])})
    pins = {m[0]: i + 1 for i, m in enumerate(marks) if m[2] == 'm-pin'}
    out = []
    for start, end in zip(cuts, cuts[1:]):
        # Of nested tokens the shortest is the most specific.
        token = min((s for s in spans if s[0] <= start and end <= s[1]), key=lambda s: s[1] - s[0], default=None)
        classes = ([token[2]] if token else []) + [m[2] for m in marks if m[0] <= start and end <= m[1]]
        text = esc(data[start:end].decode())
        if start in pins:
            out.append(f'<span class="pin" aria-hidden="true">{pins[start]}</span>')
        out.append(f'<span class="{" ".join(classes)}">{text}</span>' if classes else text)
    return ''.join(out)


def svg_size(text):
    found = re.search(r'<svg[^>]*?viewBox="0 0 ([\d.]+) ([\d.]+)"', text)
    if not found:
        raise SiteError('an SVG has no size')
    return float(found.group(1)), float(found.group(2))


def kilobytes(count):
    return f'{count / 1000:.0f} kB'


class Site:
    def __init__(self, args):
        self.args = args
        self.source, self.out = os.path.abspath(args.source), os.path.abspath(args.out)
        self.config = json.loads(read(os.path.join(DESIGN, 'site.json')))
        self.base = f'/{self.config["pathPrefix"]}/'
        self.repo = f'https://github.com/{self.config["repository"]}'
        self.modules = {m['name']: m for m in self.config['modules']}
        self.programs = [read(p) for p in sorted(glob.glob(os.path.join(SHOWCASE, '*.swift')))]
        spec = self.config['version']
        found = re.search(spec['pattern'], read(os.path.join(self.source, spec['file'])))
        if not found:
            raise SiteError(f'{spec["file"]} names no version')
        self.version, sha, release = found.group(1), args.sha, args.mode == 'release'
        if release and args.tag != f'v{self.version}':
            raise SiteError(f'{spec["file"]} says {self.version}, but the tag is {args.tag}')
        typst = re.search(r'^Typst (\S+)$', self.result('quickstart/output.txt'), re.M)
        if not typst:
            raise SiteError('the quick start printed no Typst version')
        self.editor = {p['id']: p for p in json.loads(self.result('editor.json'))}
        self.values = {
            'title': self.config['title'], 'base': self.base, 'repo_url': self.repo, 'version': self.version,
            'typst': typst.group(1), 'sha': sha, 'sha_short': sha[:7],
            'version_text': self.version if release else f'revision {sha[:7]}',
            'version_label': f'Documentation for {self.version}' + ('' if release else f' (preview of revision {sha[:7]})'),
            'source_tree': f'{self.repo}/tree/{sha}',
            'version_url': f'{self.repo}/tree/{args.tag}' if release else f'{self.repo}/tree/{sha}',
            'date': format_date(args.date) if args.date else '',
        }

    def result(self, name):
        return read(os.path.join(self.args.results, name))

    def route(self, module):
        return f'{self.modules[module]["path"]}documentation/{module.lower()}/'

    # -- Placeholders: {{value}} or {{kind:argument}} or {{kind|argument|…}} --------
    def resolve(self, key):
        if key in self.values:
            return self.values[key]
        if '|' in key:
            kind, *arguments = key.split('|')
        else:
            kind, *arguments = key.split(':', 1)  # no argument if there is no colon
        method = getattr(self, 'part_' + kind.replace('-', '_'), None)
        if not method:
            raise SiteError(f'unknown placeholder {{{{{key}}}}}')
        return method(*arguments)

    def part_src(self, path):
        if not os.path.exists(os.path.join(self.source, path)):
            raise SiteError(f'the documented source has no {path}')
        kind = 'tree' if os.path.isdir(os.path.join(self.source, path)) else 'blob'
        return f'{self.repo}/{kind}/{self.args.sha}/{path}'

    def part_tool(self, path):
        if not os.path.exists(os.path.join(TOOLING, path)):
            raise SiteError(f'the tooling has no {path}')
        return f'{self.repo}/tree/{self.args.tooling_sha}/{path}'

    def part_doc(self, name):
        module, _, page = name.partition('/')
        route = self.route(module) + (f'{page.lower()}/' if page else '')
        if not os.path.isfile(os.path.join(self.out, route, 'index.html')):
            raise SiteError(f'no page {route}')
        return route

    def part_result(self, name):
        if not os.path.isfile(os.path.join(self.args.results, name)):
            raise SiteError(f'no result {name}')
        return f'results/{name}'

    def panel(self, label, body, copy=None):
        button = f'<button class="copy" type="button" hidden data-copy="{copy}" aria-label="Copy: {esc(label)}">Copy</button>' if copy else ''
        return f'<div class="panel"><header><span>{esc(label)}</span>{button}</header>{body}</div>'

    def pre(self, text, label, identifier=None, markup=False):
        body = text if markup else esc(text.rstrip())
        name = f' id="{identifier}"' if identifier else ''
        return f'<pre tabindex="0" role="region" aria-label="{esc(label)}"><code{name}>{body}</code></pre>'

    def code(self, identifier, label, text):
        return self.panel(label, self.pre(text, label, identifier), identifier)

    def part_code(self, identifier, label, text):
        return self.code(identifier, label, text)

    def part_dependency(self):
        return self.code('dependency', 'Package.swift, dependencies', f'.package(url: "{self.repo}.git", from: "{self.version}")')

    def part_quickstart(self):
        return self.code('quickstart', 'main.swift', read(os.path.join(DESIGN, 'QuickStart/Sources/QuickStart/main.swift')))

    def part_output(self, label, name):
        return self.panel(label, self.pre(self.result(name), label))

    def part_snippet(self, name, label='Swift'):
        return self.code(f'code-{name}', label, snippet(name, self.programs))

    def part_example(self, identifier, path, number):
        """A Swift example of a DocC article. CI compiles these against the public API."""
        found = swift_blocks(read(os.path.join(self.source, path)))
        if len(found) <= int(number):
            raise SiteError(f'{path} has no Swift example {number}')
        return self.code(identifier, 'Swift', textwrap.dedent(found[int(number)]))

    def part_typst(self, name, label):
        return self.panel(label, self.pre(self.result(name), label))

    def part_sheet(self, name, alt):
        width, height = svg_size(self.result(name))
        return f'<img class="sheet" src="results/{name}" width="{width:.0f}" height="{height:.0f}" loading="lazy" alt="{esc(alt)}">'

    def part_gallery(self):
        cards = []
        for item in self.config['gallery']:
            name = item['file']
            cards.append(f'      <li><a href="results/gallery/{name}.pdf">{self.part_sheet(f"gallery/{name}.svg", item["title"] + ", a typeset page")}</a>'
                         f'<h3>{esc(item["title"])}</h3><p>{esc(item["text"])}</p>'
                         f'<p class="links"><a href="{self.part_src(f"Examples/Documents/{name}.typ")}">Typst source</a> · '
                         f'<a href="results/gallery/{name}.pdf">PDF</a> · <a href="results/gallery/{name}.svg">SVG</a></p></li>')
        return '\n'.join(cards)

    def part_standards(self):
        rows = ''.join(f'<tr><th scope="row"><a href="results/{s["file"]}">{esc(s["label"])}</a></th><td><code>.{esc(s["name"])}</code></td><td>{kilobytes(s["bytes"])}</td></tr>'
                       for s in json.loads(self.result('formats.json'))['standards'])
        return ('<table class="facts-table"><caption>The same article, written by this build</caption><thead><tr><th scope="col">Standard</th>'
                f'<th scope="col">Swift</th><th scope="col">Size</th></tr></thead><tbody>{rows}</tbody></table>')

    def part_identical(self):
        if json.loads(self.result('formats.json'))['identical'] is not True:
            raise SiteError('two equal compiles gave different PDFs')
        return 'true'

    def part_html_body(self):
        body = re.search(r'<body>\n(.*?)\n *</body>', self.result('formats/article.html'), re.S)
        if not body:
            raise SiteError('the HTML export has no body')
        return self.panel('article.html, its body', self.pre(textwrap.dedent(body.group(1)), 'HTML export').replace('<pre ', '<pre class="tall" ', 1))

    def part_editor_source(self, name):
        return self.panel('report.typ', self.pre(highlighted(self.editor[name]), 'report.typ', markup=True))

    def part_facts(self, name):
        rows = ''.join(f'<tr><th scope="row">{esc(f["name"])}</th><td>{esc(f["value"])}</td></tr>' for f in self.editor[name]['facts'])
        return f'<table class="facts-table"><caption>Recorded answer</caption><tbody>{rows}</tbody></table>'

    def part_completions(self):
        rows = ''.join(f'<li><small>{esc(c["kind"])}</small><b>{esc(c["label"])}</b>' + (f'<em>{esc(c["detail"])}</em>' if c['detail'] else '') + '</li>'
                       for c in self.editor['completions']['completions'])
        return f'<ul class="answers" aria-label="Completions that start with gr">{rows}</ul>'

    def part_preview(self):
        width, height = svg_size(self.result('editor/report.svg'))
        pins = ''.join(f'<span class="pin" style="left:{p["x"] / width:.2%};top:{p["y"] / height:.2%}" title="{esc(p["label"])}">{p["number"]}</span>'
                       for p in self.editor['sync']['pins'])
        return f'<div class="preview">{self.part_sheet("editor/report.svg", "The report as a typeset page with four numbered positions")}{pins}</div>'

    def part_outcomes(self):
        rows = ''.join(f'<tr><th scope="row">{esc(o["case_"])}</th><td><code>.{esc(o["code"])}</code></td><td>{esc(o["message"])}</td></tr>'
                       for o in json.loads(self.result('outcomes.json')))
        return ('<table class="facts-table"><caption>Errors provoked in this build</caption><thead><tr><th scope="col">Situation</th>'
                f'<th scope="col"><code>TypstError.code</code></th><th scope="col">Message</th></tr></thead><tbody>{rows}</tbody></table>')

    def articles(self, module):
        found = []
        folder = os.path.join(self.out, self.modules[module]['path'], 'data/documentation', module.lower())
        for path in sorted(glob.glob(os.path.join(folder, '*.json'))):
            page = json.loads(read(path))
            if page.get('metadata', {}).get('role') == 'article':
                abstract = ''.join(part.get('text', part.get('code', '')) for part in page.get('abstract', []))
                found.append((os.path.basename(path)[:-len('.json')], page['metadata']['title'], abstract))
        return found

    def part_guides(self):
        return '\n'.join(f'      <li><a class="name" href="{self.part_doc(f"SwiftTypst/{slug}")}">{esc(title)}</a><p>{esc(abstract)}</p></li>'
                         for slug, title, abstract in self.articles('SwiftTypst'))

    def part_modules(self):
        cards = []
        for name, module in self.modules.items():
            badge = f' <span class="badge">{esc(module["badge"])}</span>' if 'badge' in module else ''
            entries = ' · '.join(f'<a href="{self.part_doc(f"{name}/{entry}")}"><code>{entry}</code></a>' for entry in module['entries'])
            cards.append(f'      <li><a class="name" href="{self.part_doc(name)}">{name}</a>{badge}<p>{esc(module["text"])}</p><p class="more">{entries}</p></li>')
        return '\n'.join(cards)

    # -- Output ---------------------------------------------------------------
    def docc(self):
        theme = read(os.path.join(DESIGN, 'theme-settings.json'))
        header = render(read(os.path.join(DESIGN, 'docc-header.html')), set(), self.resolve)
        # The module without a path lies at the root, so it has to come first.
        for name, module in sorted(self.modules.items(), key=lambda item: item[1]['path']):
            target = os.path.join(self.out, module['path'])
            shutil.copytree(os.path.join(self.args.archives, name), target, dirs_exist_ok=module['path'] == '')
            if f'var baseUrl = "{self.base}{module["path"]}"' not in read(os.path.join(target, 'index.html')):
                raise SiteError(f'{name}: the archive is not built for {self.base}{module["path"]}')
            write(os.path.join(target, 'theme-settings.json'), theme)
            for page in glob.glob(os.path.join(target, 'documentation', '**', '*.html'), recursive=True):
                text, count = re.subn(r'(<body[^>]*>)', lambda m: f'{m.group(1)}<template id="custom-header">{header}</template>', read(page), count=1)
                if count != 1 or text.count('id="custom-header"') != 1:
                    raise SiteError(f'{page}: cannot add the header bar')
                write(page, text)
            if module['path']:
                route = self.base + self.route(name)
                write(os.path.join(target, 'index.html'),
                      f'<!doctype html><html lang="en"><head><meta charset="utf-8"><title>{name}</title>'
                      f'<meta http-equiv="refresh" content="0; url={route}"></head>'
                      f'<body><p><a href="{route}">Open the {name} reference</a></p></body></html>\n')

    def build(self):
        if os.path.exists(self.out) and os.listdir(self.out):
            raise SiteError(f'{self.args.out} is not empty')
        self.docc()
        shutil.copytree(self.args.results, os.path.join(self.out, 'results'))
        for name in ('site.css', 'site.js', 'favicon.svg'):
            os.makedirs(os.path.join(self.out, 'assets'), exist_ok=True)
            shutil.copy2(os.path.join(DESIGN, name), os.path.join(self.out, 'assets', name))
        flags = {self.args.mode}
        write(os.path.join(self.out, 'index.html'), render(read(os.path.join(DESIGN, 'index.html')), flags, self.resolve))
        write(os.path.join(self.out, '404.html'), render(NOT_FOUND, flags, self.resolve))
        write(os.path.join(self.out, '.nojekyll'), '')
        write(os.path.join(self.out, 'build-info.json'), json.dumps({
            'project': self.config['title'], 'repository': self.config['repository'], 'mode': self.args.mode,
            'version': self.version, 'typst': self.values['typst'], 'tag': self.args.tag or None, 'commit': self.args.sha,
            'date': self.args.date or None, 'toolingCommit': self.args.tooling_sha, 'pathPrefix': self.base,
            'modules': {name: {'path': m['path'], 'route': self.route(name)} for name, m in self.modules.items()},
        }, indent=2) + '\n')


NOT_FOUND = '''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark"><title>Page not found · {{title}}</title>
<link rel="stylesheet" href="{{base}}assets/site.css"><link rel="icon" href="{{base}}assets/favicon.svg" type="image/svg+xml"></head>
<body><main class="page"><div class="wrap">
<h1>Page not found</h1>
<p class="lead">This address is not part of the documentation for {{version_text}}. A page may have moved between versions.</p>
<p class="actions"><a class="button primary" href="{{base}}">Home</a> <a class="button" href="{{base}}#reference">API reference</a></p>
</div></main></body></html>
'''


def format_date(day):
    day = datetime.date.fromisoformat(day)
    return f'{day.day} {day.strftime("%B %Y")}'


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--source', required=True, help='the documented checkout')
    parser.add_argument('--sha', required=True, help='its commit')
    parser.add_argument('--tooling-sha', required=True)
    parser.add_argument('--archives', required=True, help='output of Scripts/build-docc.sh')
    parser.add_argument('--results', required=True, help='output of the quick start and the showcase')
    parser.add_argument('--out', required=True)
    parser.add_argument('--mode', choices=['release', 'preview'], required=True)
    parser.add_argument('--tag', default='')
    parser.add_argument('--date', default='')
    args = parser.parse_args(argv)
    if args.mode == 'release' and not (args.tag and args.date):
        parser.error('--mode release needs --tag and --date')
    try:
        site = Site(args)
        site.build()
    except SiteError as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    print(f'site for {site.version} ({args.mode}, {args.sha[:7]}) in {args.out}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
