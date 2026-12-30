# auto_updater (copied into Scrunchee)

Scrunchee's own copy of `auto_updater`, taken unchanged from edde746's fork of leanflutter/auto_updater (WinSparkle 0.9.2, pure-Dart Ed25519 signing, hang fixes) at commit 9e150f71 (MIT). It has no upstream to track, so changes to this copy are Scrunchee's own from here on.

What was copied: the Dart code and the Android/Windows/Linux native code that Scrunchee ships. Left out: iOS/macOS folders (Scrunchee isn't built for them), tests, example. See `BACKLOG-L1` in `backlog.md`.

The macOS plugin (`auto_updater_macos`) was dropped: Scrunchee isn't built for macOS. `bin/sign_update.dart` is what CI uses to sign Windows installers (`.github/workflows/build.yml`), so CI no longer downloads it from anyone.
