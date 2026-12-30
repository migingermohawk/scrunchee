#!/usr/bin/env python3
"""Fails when a package in pubspec.lock has a known vulnerability in the OSV
database (osv.dev), the AB5 dependency check. Only hosted (pub.dev) packages
are asked about: the vendored ones under packages/ and git pins have no
registry version to look up. Run: python3 -I scripts/osv_check.py"""
import json
import os
import re
import sys
import urllib.request

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')


def hosted_packages(lock_text):
    packages = []
    for block in re.split(r'\n  (?=[A-Za-z0-9_]+:\n)', lock_text.split('packages:', 1)[1]):
        name = re.match(r'\s*([A-Za-z0-9_]+):', block)
        source = re.search(r'\n    source: (\w+)', block)
        version = re.search(r'\n    version: "([^"]+)"', block)
        if name and source and version and source.group(1) == 'hosted':
            packages.append((name.group(1), version.group(1)))
    return packages


def main():
    with open(os.path.join(ROOT, 'pubspec.lock')) as f:
        packages = hosted_packages(f.read())
    query = {'queries': [{'package': {'name': n, 'ecosystem': 'Pub'}, 'version': v} for n, v in packages]}
    request = urllib.request.Request(
        'https://api.osv.dev/v1/querybatch',
        data=json.dumps(query).encode(),
        headers={'Content-Type': 'application/json'},
    )
    with urllib.request.urlopen(request, timeout=60) as response:  # nosemgrep: fixed https URL
        results = json.load(response)['results']
    found = [(packages[i], r['vulns']) for i, r in enumerate(results) if r.get('vulns')]
    for (name, version), vulns in found:
        print('%s %s: %s' % (name, version, ', '.join(v['id'] for v in vulns)))
    if found:
        print('Known vulnerabilities in %d package(s) (above). Update them, or note why one is accepted.' % len(found))
        return 1
    print('No known vulnerabilities in %d packages.' % len(packages))
    return 0


if __name__ == '__main__':
    sys.exit(main())
