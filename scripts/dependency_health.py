#!/usr/bin/env python3
"""Dependency health check (BACKLOG-L1).

0. Restore copies: checks the saved copies in ~/dependency-health/files against their recorded hashes (skipped where that folder does not exist).
1. Downloads: fetches every file in scripts/external_downloads.txt and checks
   its SHA-256, so a deleted or replaced release asset is noticed before a
   build breaks. A failure here exits 1.
2. Upstream news: for each package in packages/UPSTREAM.json, lists what the
   upstream projects have published since the version we copied. Informational
   only (exit code unaffected).

Usage:
  scripts/dependency_health.py                  # both checks
  scripts/dependency_health.py --skip-downloads # upstream news only (fast)
  scripts/dependency_health.py --summary out.md # also write Markdown (CI job summary)

Set GITHUB_TOKEN to avoid GitHub's low anonymous API limit.
"""
import argparse
import datetime
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
UA = {"User-Agent": "scrunchee-dependency-health"}


def get_json(url):
    headers = dict(UA)
    # Only a real GitHub token: on a Forgejo runner GITHUB_TOKEN is Forgejo's own job token,
    # which GitHub rejects with a 401. GITHUB_SERVER_URL tells the two apart.
    token = os.environ.get("DEP_GITHUB_TOKEN") or (
        os.environ.get("GITHUB_TOKEN") if os.environ.get("GITHUB_SERVER_URL", "").startswith("https://github.com") else None)
    if token and "api.github.com" in url:
        headers["Authorization"] = "Bearer " + token
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as r:
        return json.load(r)


def check_downloads(out):
    failures = 0
    out.append("## Downloads\n")
    path = os.path.join(ROOT, "scripts", "external_downloads.txt")
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, want, pinned, _keep, url = line.split("|", 4)
        status = None
        for attempt in range(3):
            # Retry network trouble (a DNS blip inside a CI container must not look like a
            # changed or missing file); a wrong hash is final and is never retried.
            h = hashlib.sha256()
            try:
                with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300) as r:
                    while True:
                        chunk = r.read(1 << 20)
                        if not chunk:
                            break
                        h.update(chunk)
                got = h.hexdigest()
                if got == want:
                    status = "OK" if attempt == 0 else "OK (after %d tries)" % (attempt + 1)
                else:
                    status = "HASH CHANGED (got %s)" % got
                    failures += 1
                break
            except (urllib.error.URLError, OSError) as e:
                if attempt < 2:
                    time.sleep(5 * (attempt + 1))
                    continue
                status = "FAILED (%s)" % e
                failures += 1
        note = "" if pinned == "yes" else " - not pinned in the build"
        out.append("- %s: **%s**%s" % (name, status, note))
    out.append("")
    return failures


RESTORE_DIR = os.environ.get("DEP_RESTORE_DIR", os.path.expanduser("~/dependency-health/files"))


def check_restore_copies(out):
    """Checks the saved restore copies (files marked 'yes' in external_downloads.txt).
    Skipped quietly where the folder does not exist (for example on GitHub's runner)."""
    if not os.path.isdir(RESTORE_DIR):
        return 0
    failures = 0
    out.append("## Restore copies (%s)\n" % RESTORE_DIR)
    path = os.path.join(ROOT, "scripts", "external_downloads.txt")
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, want, _pinned, keep, _url = line.split("|", 4)
        if keep != "yes":
            continue
        matches = [f for f in os.listdir(RESTORE_DIR) if f.startswith(want[:12] + "-")]
        if not matches:
            out.append("- %s: **MISSING** from the restore folder" % name)
            failures += 1
            continue
        h = hashlib.sha256()
        with open(os.path.join(RESTORE_DIR, matches[0]), "rb") as fh:
            for chunk in iter(lambda: fh.read(1 << 20), b""):
                h.update(chunk)
        if h.hexdigest() == want:
            out.append("- %s: **OK** (%s)" % (name, matches[0]))
        else:
            out.append("- %s: **CORRUPT** (hash differs)" % matches[0])
            failures += 1
    out.append("")
    return failures


MIRRORS_FILE = os.path.join(ROOT, "scripts", "upstream_mirrors.txt")
MIRROR_MAX_AGE_HOURS = 36  # the mirrors re-sync every 8 hours


def check_mirrors(out, api_base=None, token=None):
    """Checks the Forgejo pull-mirrors of the upstream repos (BACKLOG-AA74): each still
    exists, is a non-empty mirror, and synced recently. The mirrors exist only on Forgejo,
    so this is skipped quietly when no Forgejo address is given (for example on GitHub's
    runner) or when Forgejo cannot be reached. api_base is e.g. https://forgejo.example.com/api/v1."""
    # DEP_HEALTH_* on purpose: a Forgejo runner sets FORGEJO_TOKEN/GITHUB_TOKEN itself
    # (its own job token, which cannot see private repos) and would override ours.
    api_base = api_base or os.environ.get("DEP_HEALTH_API")
    token = token or os.environ.get("DEP_HEALTH_TOKEN")
    if not api_base or not os.path.exists(MIRRORS_FILE):
        return 0
    org = "upstream-mirrors"
    rows = []
    for line in open(MIRRORS_FILE, encoding="utf-8"):
        line = line.strip()
        if line.startswith("# org="):
            org = line[6:].strip()
        if not line or line.startswith("#"):
            continue
        name, upstream = line.split("|", 1)
        rows.append((name, upstream))
    headers = dict(UA)
    if token:
        headers["Authorization"] = "token " + token
    out.append("## Forgejo mirrors (%s)\n" % org)
    failures = 0
    now = datetime.datetime.utcnow()
    for name, upstream in rows:
        try:
            req = urllib.request.Request("%s/repos/%s/%s" % (api_base, org, name), headers=headers)
            with urllib.request.urlopen(req, timeout=30) as r:
                j = json.load(r)
        except urllib.error.HTTPError as e:
            out.append("- %s: **%s** (HTTP %d)" % (name, "MISSING" if e.code == 404 else "cannot read", e.code))
            failures += 1
            continue
        except (urllib.error.URLError, OSError):
            out.append("- Forgejo not reachable from here; mirror check skipped\n")
            return 0
        if not j.get("mirror"):
            out.append("- %s: **NOT A MIRROR** any more" % name)
            failures += 1
        elif j.get("empty"):
            out.append("- %s: **EMPTY** (never synced %s)" % (name, upstream))
            failures += 1
        else:
            try:
                age = (now - parse_iso(j["mirror_updated"][:19] + "Z")).total_seconds() / 3600
            except (KeyError, ValueError):
                age = None
            if age is None or age > MIRROR_MAX_AGE_HOURS:
                out.append("- %s: **STALE** (last sync %s)" % (name, j.get("mirror_updated")))
                failures += 1
            else:
                out.append("- %s: OK (synced %.0f h ago)" % (name, age))
    out.append("")
    return failures


def parse_iso(s):
    return datetime.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ")


def check_upstream(out):
    out.append("## Upstream news for copied-in packages\n")
    data = json.load(open(os.path.join(ROOT, "packages", "UPSTREAM.json"), encoding="utf-8"))
    for pkg in data["packages"]:
        out.append("### %s\n" % pkg["package"])
        out.append("Copied: %s (since %s)\n" % (pkg["vendored"], pkg["since"]))
        since = (parse_iso(pkg["since"]) + datetime.timedelta(seconds=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
        for w in pkg["watch"]:
            try:
                if w["type"] == "github":
                    url = "https://api.github.com/repos/%s/commits?sha=%s&since=%s&per_page=100" % (
                        w["repo"], w["branch"], since)
                    commits = get_json(url)
                    if not commits:
                        out.append("- %s: nothing new" % w["repo"])
                    else:
                        count = "%d" % len(commits) if len(commits) < 100 else "100 or more"
                        out.append("- %s: **%s new commit(s)** on %s; latest:" % (w["repo"], count, w["branch"]))
                        for c in commits[:5]:
                            out.append("  - %s %s" % (c["commit"]["author"]["date"][:10],
                                                       c["commit"]["message"].split("\n")[0][:100]))
                elif w["type"] == "pubdev":
                    latest = get_json("https://pub.dev/api/packages/" + w["name"])["latest"]["version"]
                    if latest == w["version"]:
                        out.append("- pub.dev %s: up to date (%s)" % (w["name"], latest))
                    else:
                        out.append("- pub.dev %s: **newer release %s** (we have %s)" % (w["name"], latest, w["version"]))
            except (urllib.error.URLError, OSError, KeyError, ValueError) as e:
                out.append("- %s: could not check (%s)" % (w.get("repo") or w.get("name"), e))
        out.append("")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--skip-downloads", action="store_true")
    ap.add_argument("--summary")
    args = ap.parse_args()
    out = ["# Dependency health\n"]
    def timed(label, fn):
        start = time.time()
        result = fn()
        out.append("_%s took %.0f s_\n" % (label, time.time() - start))
        return result or 0

    failures = 0 if args.skip_downloads else timed("Downloads", lambda: check_downloads(out))
    failures += timed("Restore copies", lambda: check_restore_copies(out))
    failures += timed("Mirrors", lambda: check_mirrors(out))
    timed("Upstream news", lambda: check_upstream(out))
    text = "\n".join(out)
    print(text)
    if args.summary:
        open(args.summary, "w", encoding="utf-8").write(text)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
