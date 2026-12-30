<h1>
  <img src="assets/scrunchee.png" alt="Scrunchee Logo" height="24" style="vertical-align: middle;" />
  Scrunchee
</h1>

[![Version](https://img.shields.io/github/v/release/migingermohawk/scrunchee?label=version&color=6d3b7a)](https://github.com/migingermohawk/scrunchee/releases)
![Made with Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![For Jellyfin](https://img.shields.io/badge/for-Jellyfin-00A4DC?logo=jellyfin&logoColor=white)
[![Runs on Android, Android TV, Windows and Linux](https://img.shields.io/badge/runs_on-Android_%7C_Android_TV_%7C_Windows_%7C_Linux-555)](#install)
[![Licence: GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-blue)](LICENSE)

A Jellyfin app for Android, Android TV, Windows and Linux.

![Scrunchee as placeholders: Social on a phone, and Home in the four colour themes, Plum, Frost, Crimson and Amber](docs/screenshots/themes.png)

## What's Scrunchee?

Scrunchee is a Jellyfin app for Android phones, Android TV, Windows and Linux.  You use it to watch what's on your Jellyfin server, find and request new things, and see what your friends are watching.

It was cloned from [Plezy](https://github.com/edde746/plezy) in July 2026 and built on from there.  Plezy is a great app, and thanks to [edde746](https://github.com/edde746) for making it and sharing the code.  I had a few things I wanted for my own setup, the list kept growing, and this is where it ended up.

Plezy has carried on too, and has things this doesn't, like Emby, music and Mac and iPhone versions.  Have a look at both and use whichever suits you.

## Who it's for

I made this for myself and my family.  It's built around a local setup: my own Jellyfin server at home, with everything else running next to it.  There's no Scrunchee account and no cloud service in the middle.  You point the app at your own server and sign in with your Jellyfin login.

## The plugins

There are two Jellyfin plugins that go with it.  Both are optional, and the app works fine without them.

- **[Scrunchee Sync](https://github.com/migingermohawk/jf-scrunchee-sync)**: set the app up once for the whole family, instead of on every phone and TV
- **[Scrunchee NFO Manager](https://github.com/migingermohawk/jf-scrunchee-nfo-manager)**: sorts out tags, missing details and artwork in your library.  It works without the app too

## The good stuff

These are the things I've added since cloning it.

- **Find and request**: browse what's trending, popular and coming up, by genre, studio, network or streaming service.  Tap Request and it goes to Seerr, then the app tells you when it's ready to watch.
- **Ask for it in plain English**: search for "show me Halloween movies" or "recommend an action movie", as well as names and actors.
- **A social side**: see what your friends are watching, what they thought of it, and their stats.  Every film shows who's seen it.  This part needs [Scrob](#what-i-run-it-with).
- **Comments on everything**: read what people said on Scrob, Trakt and TMDB under each title, with spoilers hidden until you want them.
- **Send to your TV**: start on your phone, send it to the TV and carry on from the same spot.  The phone then works as the remote.
- **It gets festive**: snow at Christmas, cobwebs at Halloween, and rows of films to match.  You can turn it off.
- **Fix a bad copy**: ended up with the wrong version of a film or TV episode?  Swap it for a better one from its own page.  This needs Scrunchee Sync and Seerr.
- **Your own tag badges**: make a tag mean something, with its own icon and colour, and choose whether those titles can be downloaded.
- **Everyone gets their own**: pick who's watching, with their own Home rows, settings and watch history.
- **Looks the same everywhere**: four colour themes, with TV and PC built to match.

I took a few things out that I don't use: Watch Together, Discord, MyAnimeList, AniList and the Apple versions.

**[See the full feature list](docs/features.md)**

## Install

Get it from the [Releases page](https://github.com/migingermohawk/scrunchee/releases).

- **Phone, tablet or Android TV**: the `arm64-v8a` APK.  If your device is older and it won't install, use `armeabi-v7a`.
- **Windows**: the `.exe` installer.
- **Linux**:
  - **AppImage** (recommended, single file): mark the `.AppImage` file executable and run it (or open it with **Gear Lever**).  On newer distros you may need FUSE 2 installed first (`fuse-libs` on Fedora, `fuse2` on Arch, `libfuse2t64` or `libfuse2` on Ubuntu/Debian).  To uninstall: remove it in Gear Lever, or delete the `.AppImage` file and `~/.local/share/applications/com.migingermohawk.scrunchee.desktop`.
  - **Portable `.tar.gz`**: unpack it somewhere permanent in your home folder (for example `~/.local/share`) and run `scrunchee.sh`.  You can delete the `.tar.gz` file afterwards, **not** the unpacked `scrunchee` folder — that folder is the installed app and your app-menu shortcut points to it.  To uninstall: run `scrunchee.sh --uninstall-desktop` inside that folder, then delete the folder.
  - No root is needed for either; both add Scrunchee to your app menu and update themselves inside the app.

After that the app tells you when there's an update.  You can stay on **Stable**, or switch to **Beta** to get new things a bit early.  [How updates work](docs/features.md#updates) explains the channels, and what Forgejo is for.

## What I run it with

You only need Jellyfin.  The rest is optional, but it's what I use.

- [Jellyfin](https://jellyfin.org): the media server
- [Seerr](https://github.com/seerr-team/seerr): requests
- [Scrob](https://github.com/ellite/scrob): the social side, so friends, ratings and comments.  You need this for the Social page.  I use [my own fork](https://github.com/migingermohawk/scrob), which adds a few things the app can use.  The normal version works too, and the app hides what it can't do.  To run mine, use the image `ghcr.io/migingermohawk/scrob:scrunchee`; [this page](https://github.com/migingermohawk/scrob/blob/scrunchee/SCRUNCHEE.md) says how.
- [CrossWatch](https://github.com/cenodude/CrossWatch): keeps track of what's been watched and keeps it in sync

Trakt and Simkl work too, but you need to add your own app keys.  You can read Trakt comments and TMDB reviews without signing in to either.  They just need a key, which you can add in the app or once for everyone in Scrunchee Sync.  Plex still works because Plezy had it, but I don't test it and plan to remove it.

## Docs

- [Feature list](docs/features.md): everything it does, in a bit more detail
- [How updates work](docs/features.md#updates): Stable, Beta, and what Forgejo is for
- [What I run it with](#what-i-run-it-with): the apps I use next to it
- [Architecture](architecture.md): how it fits together
- [Third-party code](THIRD_PARTY.md): what it's built on, and the licences
- [Contributing](CONTRIBUTING.md): reporting a problem, and the tests
- The plugins: [Scrunchee Sync](https://github.com/migingermohawk/jf-scrunchee-sync) and [Scrunchee NFO Manager](https://github.com/migingermohawk/jf-scrunchee-nfo-manager)

## Built with AI

I used [Claude Code](https://claude.com/claude-code) to build this.  It wrote most of the code.  I decided what to build and how it should work, and tested it on my own phone, TV and PC.

## Help and bugs

This is a hobby project.  You can open an [issue](https://github.com/migingermohawk/scrunchee/issues) and I'll have a look when I can, but I can't promise a fix, and I'm not taking pull requests.

## Build it yourself

You need [Flutter](https://flutter.dev) 3.47.2.

```
flutter pub get
flutter build apk --release --split-per-abi   # Android
flutter build windows --release               # Windows, on a Windows PC
./scripts/build-linux-local.sh                # Linux (x64)
```

[architecture.md](architecture.md) explains how it fits together.

## Credit and licence

Scrunchee was cloned from Plezy on 5 July 2026 (commit [`0dfe0139`](https://github.com/edde746/plezy/commit/0dfe0139)).  Everything else it uses is listed in [THIRD_PARTY.md](THIRD_PARTY.md).

Scrunchee is [GPL-3.0](LICENSE).

Names and logos belong to their owners.  Scrunchee isn't connected to or endorsed by any of them.  This product uses the TMDB API but is not endorsed or certified by TMDB.
