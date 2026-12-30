#!/usr/bin/env bash
# Fails when a tracked file names a private network address, a machine path,
# a personal e-mail address or, with the maintainer's local pattern file, the
# maintainer's own names and hosts (BACKLOG-AA99, BACKLOG-AB5). The public
# repository must not trace back to anyone: a server address or token is typed
# into the app or comes from the Scrunchee Sync plugin, and examples use
# example.com or the documentation ranges (192.0.2.x, 198.51.100.x,
# 203.0.113.x), tests and translations included.
#
# The maintainer's own names, hosts and ports are not written here, because
# this script is public. Put them, one extended regular expression per line,
# in the file named by PRIVATE_DETAILS_FILE (default
# ~/.config/scrunchee/private-patterns), or in PRIVATE_DETAILS_PATTERNS as one
# expression. Those are checked in every tracked file, the planning docs too.
#
# The planning docs (*.md other than the README) are checked for those
# personal patterns and e-mail addresses only: they stay on the private
# Forgejo, are not part of the public snapshot, and keep this machine's paths
# as working notes. Vendored third-party code under packages/, android/libass/
# and windows/runner/mpv/ is checked for personal patterns only.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Personal: e-mail addresses and .local host names, plus the local patterns.
personal='@gmail\.com|://[A-Za-z0-9.-]+\.local\b|@[A-Za-z0-9.-]+\.local\b'
patterns_file="${PRIVATE_DETAILS_FILE:-$HOME/.config/scrunchee/private-patterns}"
if [ -r "$patterns_file" ]; then
  while IFS= read -r line; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    personal+="|$line"
  done <"$patterns_file"
else
  echo "Note: no local pattern file at $patterns_file; the maintainer's own names and hosts are not checked."
fi
[ -n "${PRIVATE_DETAILS_PATTERNS:-}" ] && personal+="|$PRIVATE_DETAILS_PATTERNS"

# Code, tests, scripts and the README: any private address or machine path.
private='\b192\.168\.[0-9]{1,3}\.[0-9]{1,3}\b|\b10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b|\b172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3}\b|/config/|/github/ForgeJoRepos'

mapfile -t files < <(git ls-files | grep -vE '\.g\.dart$|\.freezed\.dart$|^pubspec\.lock$|^scripts/(check_private_details|launch_snapshot)\.sh$')
mapfile -t strict < <(printf '%s\n' "${files[@]}" | grep -vE '(^|/)[^/]*\.md$|^packages/|^android/libass/|^windows/runner/mpv/' ; git ls-files README.md AGENTS.public.md CONTRIBUTING.md THIRD_PARTY.md architecture.md docs/features.md)

found=0
if out=$(grep -nIiE "$personal" "${files[@]}" 2>/dev/null); then
  echo "$out"; found=1
fi
if out=$(grep -nIE "$private" "${strict[@]}" 2>/dev/null); then
  echo "$out"; found=1
fi
if [ "$found" -ne 0 ]; then
  echo "Private network addresses, machine paths or personal details found (above). Use example.com or 192.0.2.x in examples, and \"User1\", \"User2\" for people."
  exit 1
fi
echo "No private details in ${#files[@]} tracked files."
