# How Scrunchee fits together

A short map for anyone poking around the code.  It's written in Dart with [Flutter](https://flutter.dev), and the same code runs on Android, Android TV, Windows and Linux.

## The big picture

Only Jellyfin is needed.  Everything with a dotted line is optional.

![The app on phone, TV and PC talks to your server at home: Jellyfin with its two plugins, Seerr and Scrob.  TMDB, Trakt and Simkl are on the internet](docs/screenshots/architecture.png)

With Scrunchee Sync, the app reaches Seerr and TMDB through the plugin, so their keys stay on the server.  Without it, the app talks to them directly with the keys you type in.

## Inside the app

![Three layers: what you see, what it knows, and who it talks to](docs/screenshots/inside.png)

- **Screens** draw things.  They get what they need from **providers**, which load it and tell the screen when it changes.  This uses the [provider](https://pub.dev/packages/provider) package.
- **`MediaServerClient`** is one common way to talk to a media server.  The screens don't know if it's Jellyfin or Plex behind it.  Plex came with Plezy, and is planned to go.
- **Requests are kept separate** from the media server.  One is about what you have, the other is about what you could have.
- **Playing things** uses mpv, or ExoPlayer on Android.
- **On the device**, settings, profiles and downloads are kept in a small database and the app's settings file.  Sign-ins are encrypted.

## Loading a library

Big libraries aren't loaded in one go.  The app asks Jellyfin for one page, shows it, then gets the next one as you scroll.

## One set of rows

Home, Discovery, Social, title pages and Search all use the same row (`lib/widgets/hub_row_list.dart`).  A fix there fixes it everywhere, on phone, TV and PC, and moving around with a TV remote works the same on every page.

## Where to look

| Folder | What's in it |
|---|---|
| `lib/screens` | The pages |
| `lib/widgets` | The parts pages are made of |
| `lib/providers` | What's loaded, and keeping it up to date |
| `lib/services` | Talking to Jellyfin, Seerr, Scrob and the rest, plus settings |
| `lib/media` | What a film, show or library looks like to the app, whichever server it's from |
| `lib/focus` | Remote and keyboard control |
| `lib/mpv` | The player |
| `packages` | Copies of a few packages, some with changes.  See [THIRD_PARTY.md](THIRD_PARTY.md) |

## The plugins

These are separate projects, written in C#:

- [Scrunchee Sync](https://github.com/migingermohawk/jf-scrunchee-sync), with [more detail here](https://github.com/migingermohawk/jf-scrunchee-sync/blob/main/docs/details.md)
- [Scrunchee NFO Manager](https://github.com/migingermohawk/jf-scrunchee-nfo-manager), with [more detail here](https://github.com/migingermohawk/jf-scrunchee-nfo-manager/blob/main/docs/details.md)
