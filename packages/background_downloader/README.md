# background_downloader (copied into Scrunchee)

> **Decided (2026-10-23):** this stays a copy in `packages/`, refreshed from upstream on purpose. `scripts/dependency_health.py` reports what upstream has published (`packages/UPSTREAM.json`).

Scrunchee's own copy of `background_downloader`, used for Downloads and the
in-app APK updater. Taken unchanged from edde746's fork
(https://github.com/edde746/background_downloader) at commit
`7c341be73df8a6a5ddccb06124807ac250a32bc1` (2026-10-15) — 9.6.2 plus edde746's fixes
(SAF pause/resume and numbered-copy fixes, resuming downloads the system stops, Wi-Fi-only tasks over a VPN or Ethernet, each byte counted once, stopping before storage runs out, de-duplicated Android task enqueues). Refreshed from commit `b4d36f88` (9.5.4) on 2026-10-23 (`BACKLOG-AA73`).

Why it's here: that fork's history was rewritten on 2026-09-17, so the
commit is on no branch any more and `flutter pub get` can't clone it fresh —
which broke the Windows build (`BACKLOG-AA37`, now part of `BACKLOG-L1`).

What was copied: `lib/`, `android/`, `pubspec.yaml`, `LICENSE`. Left out:
`ios/` (Scrunchee isn't built for iOS — its `ios` plugin entry was removed
from `pubspec.yaml` too), tests, example, docs, changelog.

Original project: https://github.com/781flyingdutchman/background_downloader
(BSD 3-clause, see LICENSE). Changes to this copy are Scrunchee's own from
here on.
