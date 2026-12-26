#!/usr/bin/env python3
"""Decides what the documentation workflow builds, and whether it may publish.

    python3 Scripts/Docs/resolve-release.py            in GitHub Actions: decide
    python3 Scripts/Docs/resolve-release.py --recheck TAG SHA
                                                       before deploying: is TAG at SHA
                                                       still the newest package version?

A version of Swift-Typst is its package tag, such as v1.8.0. GitHub releases do
not decide: they hold the bridge assets (bridge-v1.7.0), and a version that
changes only Swift code has none.

  pull_request       a preview of the pull request's head, never published
  push of a tag      that version, if it is the newest stable one; another tag
                     builds nothing
  push to main,      the newest stable version with the page and scripts of main;
  workflow_dispatch  from any other ref a manual run fails

Reads the tags of the checkout, which needs its full history (fetch-depth: 0).
Outputs (GITHUB_OUTPUT): build, deploy, mode, sha, tag, date.

Adapted from Scripts/Docs/resolve-release.py of Swift Math Engine (Apache-2.0).
"""
import json
import os
import re
import subprocess
import sys

STABLE = re.compile(r'^v(\d+)\.(\d+)\.(\d+)$')


class Rejected(Exception):
    """The event must not publish; `fatal` says whether the run should fail."""

    def __init__(self, reason, fatal=False):
        super().__init__(reason)
        self.fatal = fatal


def newest(tags):
    """The highest stable version among {tag: (sha, date)}."""
    stable = [tag for tag in tags if STABLE.match(tag)]
    return max(stable, key=lambda tag: tuple(map(int, STABLE.match(tag).groups())), default=None)


def release(tags, tag, reason):
    sha, date = tags[tag]
    return {'build': True, 'deploy': True, 'mode': 'release', 'sha': sha, 'tag': tag, 'date': date, 'reason': reason}


def decide(event_name, event, ref, tags):
    if event_name == 'pull_request':
        pull = event['pull_request']
        return {'build': True, 'deploy': False, 'mode': 'preview', 'sha': pull['head']['sha'], 'tag': '', 'date': '',
                'reason': f'preview of pull request #{pull["number"]}, not published'}
    current = newest(tags)
    if event_name == 'push' and ref.startswith('refs/tags/'):
        tag = ref.removeprefix('refs/tags/')
        if not STABLE.match(tag):
            raise Rejected(f'{tag} is not a stable package version')
        if tag != current:
            raise Rejected(f'{tag} is not the newest version ({current})')
        return release(tags, tag, f'new version {tag}')
    if event_name in ('push', 'workflow_dispatch'):
        if ref != 'refs/heads/main':
            raise Rejected(f'the site is published only from main or a version tag, not {ref}', fatal=True)
        if not current:
            raise Rejected('there is no stable version to publish', fatal=True)
        return release(tags, current, f'{current} with the page of main')
    raise Rejected(f'event {event_name} does not build the site', fatal=True)


def recheck(tag, sha, tags):
    current = newest(tags)
    if tag != current:
        raise Rejected(f'{tag} is no longer the newest version ({current}); not publishing a stale build', fatal=True)
    if tags[tag][0] != sha:
        raise Rejected(f'tag {tag} moved from {sha} to {tags[tag][0]} during the build; not publishing', fatal=True)


def git_tags():
    """{tag: (commit, date)}. The date is that of an annotated tag, else of the commit."""
    listing = subprocess.run(
        ['git', 'for-each-ref', 'refs/tags', '--format=%(refname:strip=2) %(objectname) %(*objectname) %(creatordate:short)'],
        check=True, capture_output=True, text=True).stdout
    tags = {}
    for line in listing.splitlines():
        parts = line.split()
        tags[parts[0]] = (parts[-2], parts[-1])  # the peeled commit of an annotated tag comes second
    return tags


def main(argv):
    if argv[:1] == ['--recheck'] and len(argv) == 3:
        try:
            recheck(argv[1], argv[2], git_tags())
        except Rejected as rejected:
            print(f'::error::{rejected}')
            return 1
        print(f'{argv[1]} at {argv[2]} is still the newest version')
        return 0
    with open(os.environ['GITHUB_EVENT_PATH'], encoding='utf-8') as f:
        event = json.load(f)
    status = 0
    try:
        plan = decide(os.environ['GITHUB_EVENT_NAME'], event, os.environ['GITHUB_REF'], git_tags())
    except Rejected as rejected:
        print(f'::{"error" if rejected.fatal else "notice"}::{rejected}')
        plan, status = {'build': False, 'deploy': False, 'reason': f'nothing built, {rejected}'}, int(rejected.fatal)
    reason = plan.pop('reason')
    lines = [f'{key}={str(value).lower() if isinstance(value, bool) else value}' for key, value in plan.items()]
    print('\n'.join([reason, *lines]))
    for variable, text in (('GITHUB_OUTPUT', '\n'.join(lines)), ('GITHUB_STEP_SUMMARY', f'**Documentation site:** {reason}.')):
        if os.environ.get(variable):
            with open(os.environ[variable], 'a', encoding='utf-8') as f:
                f.write(text + '\n')
    return status


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
