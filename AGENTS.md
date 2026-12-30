# Agent instructions

For coding agents working on a local clone of [Scrunchee](https://github.com/migingermohawk/scrunchee).

## About this repository

Scrunchee is a Jellyfin client (with legacy Plex support inherited from [Plezy](https://github.com/edde746/plezy), planned for removal in version 2) built with Flutter for Android phones, Android TV, Windows and Linux.  See [README.md](README.md), [architecture.md](architecture.md) and [docs/features.md](docs/features.md) for how it fits together.

- **Issues are open** for bug reports and ideas, with no guarantee they will be answered or acted on.
- **Pull requests are not accepted.**  See [CONTRIBUTING.md](CONTRIBUTING.md).
- **Licence**: GPL-3.0 (`LICENSE`) and third-party notices in [THIRD_PARTY.md](THIRD_PARTY.md).

## Build and test

Requires the Flutter and Dart SDK versions listed in `pubspec.yaml`.

```sh
flutter pub get
flutter test
```

- Run only the test files covering what you changed when iterating (`flutter test test/path_to_test.dart`), and run the full suite when changing shared models, enums or widely-imported services.
- On Linux, `libsqlite3-dev` is required so Dart FFI resolves `libsqlite3.so` during database-backed tests.
- `test/` is the fast, offline unit and widget suite (mocked HTTP).
- Release builds pass `--dart-define=ENABLE_UPDATE_CHECK=true` and `--dart-define=APP_BUILD_NUMBER=<build>`; Android release builds use `--split-per-abi`.  See `.github/workflows/build.yml` and `linux/packaging/` for each platform's build steps.

## Code layout

| Path | Purpose |
|---|---|
| `lib/screens/` | UI screens, grouped by area (`settings/`, `libraries/`, `discover/`, `profile/`, …) |
| `lib/widgets/` | Shared UI components (including `hub_row_list.dart` used across Home, Discovery, Social, Search and title pages) |
| `lib/providers/` | State holders (`provider` package) |
| `lib/services/` | Jellyfin, Seerr, Scrob, TMDB, Trakt, Simkl, updates, downloads and encrypted settings |
| `lib/media/` | Server-neutral media models and `MediaServerClient` interface |
| `lib/focus/` | TV D-pad remote and desktop keyboard focus management |
| `lib/i18n/` | Translations (`slang`; edit `.i18n.json` files and regenerate, never edit generated `.g.dart` files directly) |
| `packages/` | In-tree Flutter plugins and native player wrappers (`mpv`, `ExoPlayer`, `auto_updater`, `background_downloader`) |

## Conventions

- **State management**: the app uses `provider`.  Check how a screen reads its state before changing widgets.
- **TV, desktop and phone**: every interactive control must remain reachable and visible with a TV remote (D-pad focus), keyboard and mouse as well as touch.
- **No hardcoded addresses or keys**: server URLs, API keys and tokens come either from user settings or from the optional [Scrunchee Sync](https://github.com/migingermohawk/jf-scrunchee-sync) Jellyfin plugin.  Use `example.com` or documentation-reserved IP ranges (`192.0.2.x`, `198.51.100.x`, `203.0.113.x`) in tests and examples (`./scripts/check_private_details.sh`).
- **Wording**: use British spelling in user-facing text, and say "server" rather than "household".
