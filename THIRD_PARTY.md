# Credits and third-party software

Scrunchee is built on other people's work. This file lists where each piece
comes from, who made it, and under what licence, so the credit stays with the
people who earned it even where Scrunchee has renamed identifiers (Android
package names, channel names and similar are Scrunchee's own; the work is not).

Scrunchee itself is GPL-3.0 (see `LICENSE`). Every component below is
licence-compatible with that.

The in-app **Settings → About → Licenses** screen lists the Dart/Flutter
packages automatically (including the copied-in ones, which keep their
`LICENSE` files), the video shaders, and (since 2026-10-24) the native
components in section 4: mpv, FFmpeg, libass, libdovi, WinSparkle, SDL3 and
simdutf. Permissive ones carry their licence text; the GPL/LGPL ones name the
licence and point to the source.

## 1. The app itself — Plezy, by edde746

Scrunchee began as a clone of [Plezy](https://github.com/edde746/plezy) at commit
[`0dfe0139`](https://github.com/edde746/plezy/commit/0dfe0139) (2026-07-05; that is
[`2.8.0`](https://github.com/edde746/plezy/tree/2.8.0) plus 80 commits, eight days before
`2.9.0`), by
[edde746](https://github.com/edde746) (GPL-3.0). The architecture, the player
integration, the focus/TV handling and most of the original screens come from
that work.

### Changes taken from Plezy since the clone

Scrunchee was cloned at Plezy commit `0dfe0139` (`2.8.0` plus 80 commits) and has diverged a long way, so Plezy's later
work is not merged: when a fix or idea is worth having, it is read in Plezy's code and
re-done by hand here. Each one is credited below with the Plezy commits it was based on
(newest first). Anything ported in future is added to this list at the same time.

| Date | What | Plezy source |
|---|---|---|
| 2026-10-25 | Downloads that pause and resume where they stopped (Feature 67): SAF downloads allow pause so they survive Android's 9-minute job window; a task that cannot pause is cancelled; the resume status race that restarted downloads at 0%; numbered "(1)" copies swept at any depth | [`397d4c8d`](https://github.com/edde746/plezy/commit/397d4c8d) (2026-10-15, 2.23/2.24) and [`54fdb6b7`](https://github.com/edde746/plezy/commit/54fdb6b7) (2026-09-25), with the matching plugin commit `7c341be` in [edde746/background_downloader](https://github.com/edde746/background_downloader) that was already copied into `packages/` |

## 2. Packages written by edde746, copied into `packages/`

These have no upstream project other than edde746's own repositories. Scrunchee
keeps a copy under `packages/` (iOS/macOS code left out) and maintains it from
here. Package names in the Android source are Scrunchee's; the code is his.

| Package | Used for | Original | Licence |
|---|---|---|---|
| `os_media_controls` | Lock-screen / OS media controls | [edde746/media_controls](https://github.com/edde746/media_controls) | GPL-3.0 |
| `universal_gamepad` | Game controller input | [edde746/universal_gamepad](https://github.com/edde746/universal_gamepad) (pub.dev 1.5.7) | GPL-3.0 |
| `win_http` | Windows HTTP client (system proxy) | [edde746/win_http](https://github.com/edde746/win_http) (pub.dev 0.2.2) | GPL-3.0 |

## 3. Forks of other people's work, made by edde746 and copied into `packages/`

| Package | What it is | Original author and project | edde746's changes kept here | Licence |
|---|---|---|---|---|
| `background_downloader` | Downloads and the in-app APK updater | [781flyingdutchman/background_downloader](https://github.com/781flyingdutchman/background_downloader) | Storage Access Framework pause/resume, stale temp-file cleanup, finalisation races, de-duplicated enqueues | BSD-3-Clause |
| `auto_updater`, `auto_updater_platform_interface`, `auto_updater_windows` | Windows self-update (WinSparkle) | [leanflutter/auto_updater](https://github.com/leanflutter/auto_updater) by LiJianying | WinSparkle 0.9.2, pure-Dart Ed25519 signing (`bin/sign_update.dart`), startup-hang fixes | MIT |

## 4. Native components Scrunchee depends on

| Component | Where it comes from | Real authors | Licence | Notes |
|---|---|---|---|---|
| **libmpv for Android** | Prebuilt AAR from [edde746/libmpv-android](https://github.com/edde746/libmpv-android) (release `v1.0.7`) | Fork of [jarnedemeulemeester/libmpv-android](https://github.com/jarnedemeulemeester/libmpv-android); the player is [mpv](https://mpv.io) and decoding is [FFmpeg](https://ffmpeg.org), built with the [mpv-android](https://github.com/mpv-android/mpv-android) build scripts | libmpv-android: MIT originally, relicensed GPL-3.0-or-later in the fork; mpv GPL-2.0+/LGPL-2.1+; FFmpeg LGPL-2.1+/GPL | edde746's additions: Dolby Vision profile 7 handling, audio passthrough (AC3/E-AC3/DTS/IEC61937), the coroutine-based `MpvPlayer` API the app is written against |
| **libass for Android** (subtitle renderer) | Prebuilt zip from [edde746/libass](https://github.com/edde746/libass) (release `0.18.2`, SHA-256 pinned) | [libass](https://github.com/libass/libass) project; the threaded-rendering work is by **rcombs** (open upstream PR #793); the performance work is edde746's | ISC | The Kotlin wrapper in `android/libass/` is Scrunchee's own, adapted from [peerless2012/libass-android](https://github.com/peerless2012/libass-android) (MIT) |
| **libdovi** (Dolby Vision RPU parsing) | **Built from source** by Scrunchee: [quietvoid/dovi_tool](https://github.com/quietvoid/dovi_tool) tag `2.3.1`, SHA-256 pinned | quietvoid | MIT | Previously downloaded as a prebuilt copy from edde746/libdovi-builds |
| **Patched Windows Flutter engine** (DirectComposition) | Prebuilt zip from [edde746/flutter-plezy](https://github.com/edde746/flutter-plezy) release `windows-v3.47.1`, SHA-256 pinned (`windows/tool/install-patched-engine.ps1`) | [Flutter](https://github.com/flutter/flutter) engine by the Flutter authors, patched by edde746 so the video window composites beneath the UI | BSD-3-Clause (Flutter) | **Still downloaded from edde746's repo** — see "Open items" |
| **libmpv for Windows** | [mpv-player-windows](https://sourceforge.net/projects/mpv-player-windows/files/libmpv/) builds | shinchiro and mpv contributors | mpv GPL-2.0+/LGPL-2.1+ | Official build the mpv project points Windows users to |
| **libmpv for Linux** | Built from source by `linux/packaging/build-libmpv.sh` (mpv, FFmpeg, shaderc) | mpv, FFmpeg and Google (shaderc) | GPL/LGPL, Apache-2.0 | Not downloaded from anyone's binary |
| **WinSparkle** | [vslavik/winsparkle](https://github.com/vslavik/winsparkle) `v0.9.2`, fetched at Windows build time | Vaclav Slavik | MIT | Used by `auto_updater_windows` |
| **SDL3** | [libsdl-org/SDL](https://github.com/libsdl-org/SDL) `3.2.8`, fetched at Windows build time | SDL contributors | zlib | Used by `universal_gamepad` |
| **simdutf** | [simdutf/simdutf](https://github.com/simdutf/simdutf) `v6.4.2`, fetched at Windows/Linux build time | Daniel Lemire and contributors | Apache-2.0 / MIT | |
| **googletest** | [google/googletest](https://github.com/google/googletest) `1.11.0`, fetched only when building the copied-in `auto_updater_windows` tests | Google | BSD-3-Clause | Test-only |
| **Media3 / ExoPlayer, Cronet** | Maven: `androidx.media3:*` `1.9.2`, `org.chromium.net:cronet-embedded` | Google / Android Open Source Project / Chromium authors | Apache-2.0 / BSD-3-Clause | |
| **Jellyfin FFmpeg decoder for Media3** | Maven: `org.jellyfin.media3:media3-ffmpeg-decoder` | The Jellyfin project | FFmpeg's licence (not checked in detail) | |

## 5. Video shaders (`assets/shaders/`)

| Shaders | Author | Licence | In the app's Licenses screen |
|---|---|---|---|
| Anime4K | bloc97 | MIT | Yes |
| NVIDIA Image Scaling (NVScaler) | NVIDIA | MIT | Yes |
| ArtCNN | Artoriuz (Joao Chrisostomo) and Kacper Michajłow | MIT | Yes (added 2026-10-22) |

## 6. Dart and Flutter packages from pub.dev

Everything else in `pubspec.yaml` is a published pub.dev package. Their
licences are listed automatically by the app's Licenses screen. Two groups
worth naming:

- `cached_network_image_ce` (+ `_platform_interface_ce`, `_web_ce`) by Erengun,
  and `hive_ce` by the IO Design Team, are community-maintained successors to
  abandoned packages.
- `connectivity_plus`, `wakelock_plus` and `material_symbols_icons` were
  forked by edde746 for a while; Scrunchee now uses the official releases.

## 7. Data and services

Scrunchee talks to servers and services run by others (Jellyfin, Plex, Seerr,
Trakt, TMDB, Simkl and the user's own servers). Those names and logos belong
to their owners. TMDB's terms ask apps that use its data to say so:
"This product uses the TMDB API but is not endorsed or certified by TMDB."
Shown on Settings → About and in the README (2026-10-24).

## 8. Logo and colour themes

- **The Scrunchee logo and app icon** (`assets/scrunchee.*` and the icons generated from them) were supplied by the maintainer for this project. No artwork from Plezy remains in the repository.
- **The colour themes** (Plum, Frost, Crimson and Amber, in `lib/theme/`) were written for Scrunchee in July 2026 and are not taken from Plezy. Plezy has its own preset themes (Ember, Glacier, Forest, Plum and Paper, added in October 2026, with a paid "Supporter" option in its store builds); they are a separate work. The name "Plum" appears in both; the colours differ. Scrunchee has no paid tier: every theme is free.

## Keeping the dependencies healthy

Scrunchee leans on other people's work: packages copied into `packages/`, a few repositories pinned by commit, and some files its builds download (the Android player libraries, the Windows engine, and so on). `scripts/dependency_health.py` checks on them:

1. **Downloads**: every file listed in `scripts/external_downloads.txt` is still there and its SHA-256 has not changed.
2. **Upstream news**: new commits on the repositories the copied-in packages came from, and newer releases on pub.dev (the list is in `packages/UPSTREAM.json`).

On GitHub this is a **manual** workflow only (`.github/workflows/dependency-health.yml`, "Run workflow"); it never runs on a schedule, on purpose, so a clone of this repository does not spend anyone's Actions minutes. The result is in the job summary. You can also run it yourself with `python3 scripts/dependency_health.py`.

The maintainer runs a scheduled version of the same check on a private server, which also verifies saved backup copies of the three binaries the builds download from the original developer's repositories, and a set of backup mirrors of the upstream repositories. Those parts depend on that server, so they are skipped quietly everywhere else.

## Open items

1. **Patched Windows engine** is still downloaded from edde746's repo. It is
   the single most important edde746-only dependency on Windows (without it
   the video window does not composite under the UI) and it pins CI to Flutter
   3.47.1. Tracked as `BACKLOG-AA71` (is it still needed?) and `BACKLOG-AA75` (own copy).
2. **Android libmpv and libass** are still downloaded from edde746's releases.
   Keeping our own copy of those files, with hash checks, is `BACKLOG-AA75`;
   rebuilding them is not planned.
3. ~~Native components are not in the in-app Licenses screen~~ — done 2026-10-24. The full GPL/LGPL texts are linked, not embedded.
4. ~~TMDB attribution line~~ — done 2026-10-24 (About screen and README).
5. ~~Brand marks~~ — one-line note added to the README (2026-10-24).

## Note on Trakt and Simkl

Until 2026-10-23 Scrunchee shipped with the Trakt and Simkl OAuth app
credentials that edde746 registered for Plezy (they came with the Trakt and
Simkl integrations in his commits of April 2026). They are no longer built in:
Scrunchee needs the client ID (and, for Trakt, the secret) of an app you
register yourself, supplied by the jf-scrunchee plugin or entered in
Settings → Integrations.
