# What Scrunchee does

The longer list.  The short version is in the [README](../README.md).

All you need is a Jellyfin server.  Browsing your libraries, the Home rows, search and watching things all work with just that.  A few extras need something else running next to Jellyfin, and it says so where they do.

## Home and libraries

- Put the Home rows in your own order, and hide the ones you don't want
- Rows from your own collections, playlists or tags
- Seasonal rows and effects, for Halloween, Christmas and more
- A Recommended tab for films: "Because you watched", unwatched, top rated and favourites
- Genres inside each library
- Keep the menu on screen while you look around, or go full screen

## Finding something new

*This part is for finding things you don't have yet, so it needs [Seerr](https://github.com/seerr-team/seerr).  Everything already in your Jellyfin libraries shows up without it.*

- A Discovery section with rows of trending, popular and upcoming films and shows
- Pages for genres, studios, networks, streaming services and people, each with their own rows
- Filters and sorting on the full lists
- Hide things you already have, have already watched, or aren't interested in
- "Picked for you", based on what you've watched and rated (needs my fork of Scrob)

## Requests

*Needs Seerr.*

- Request a film, a whole show or just some seasons
- Two request buttons you can name yourself, for example one for normal and one for 4K
- See where each request is up to, and get told in the app when it's ready
- Follows whatever limits you've set for each person in Seerr

## Search

- One search across your libraries and people, plus everything you could request if you have Seerr
- Works with phrases like "Christmas shows" or "recommend an action movie"
- Voice search
- Before you type: your recent searches, what's new in your library, and what's trending (trending needs Seerr).  You choose which

## Friends

*Needs [Scrob](https://github.com/ellite/scrob).  The parts marked with a star need [my fork](https://github.com/migingermohawk/scrob).*

- A Social page with what your friends have watched and said lately
- Profiles with recent watches, top rated titles, and charts of when and what people watch
- "Watched by" and your friends' ratings on a film's own page \*
- Write, edit and delete your own comments \*
- Your full friends list, not just the first eight \*

You don't need to set anything up for this.  If your Scrob can't do something, the app hides it and tells you what's missing in Settings.

## Comments and ratings

- Comments from Scrob and Trakt, and reviews from TMDB, under each title
- Spoilers stay hidden until you press Show
- Rate things on Scrob, Trakt and Simkl
- Each one switches on separately, so nothing is sent to any of them unless you say so

You can read Trakt comments and TMDB reviews without an account.  You do need a key for each.  Add your own in the app, or put them in Scrunchee Sync once for everyone.

## Watching

- Send what you're watching to your TV or PC, from the same spot
- Use your phone as the remote.  Devices pair with a code, and what they send each other is encrypted
- Skip intros and credits
- Change how subtitles look while you're watching, with a preview in Settings
- Jump from an episode to its show

## Looking after your library

*Needs [Scrunchee Sync](https://github.com/migingermohawk/jf-scrunchee-sync).*

- Swap the wrong version of a film or TV episode for a better one (also needs Seerr)
- Start a library scan from the app

You choose who's allowed to do each of these.

## Tags that mean something

- Give a Jellyfin tag its own badge, icon and colour on posters
- Decide if titles with that tag can be downloaded, need a warning first, or can't be
- [Scrunchee NFO Manager](https://github.com/migingermohawk/jf-scrunchee-nfo-manager) can add the tags for you

## For the family

- A "who's watching" screen when you open the app, like Netflix has.  Each person is their own Jellyfin user, with their own picture, watch history and optional PIN
- Settings are kept per person
- Set it all up once with Scrunchee Sync, or let each person do their own

## How it looks

- Four colour themes: Plum, Frost, Crimson and Amber
- Flat, elevated or glass style
- The same look on TV and PC, and it's built to work with a remote
- Search inside Settings, so you don't have to hunt for things

## What came from Plezy

A lot of the solid groundwork was already in [Plezy](https://github.com/edde746/plezy): the video player, HDR, subtitles, downloads for offline, Live TV, picture-in-picture, keyboard shortcuts and TV remote support.  Some of it I've changed since, and I still bring over fixes from Plezy.  Those are listed in [THIRD_PARTY.md](../THIRD_PARTY.md).

## Updates

The app checks for updates and offers to install them.  There are three channels, under Settings → Updates:

- **Stable**: finished versions, from GitHub.  This is the one to use.
- **Beta**: new things a bit early, also from GitHub, whenever I put one out.
- **Pre-release**: my own test builds.  You can ignore this one, as it only works with a private Forgejo server.

**What's Forgejo?**  It's like GitHub, but you run it yourself.  I build and test Scrunchee on mine at home, then put finished versions on GitHub.  You'll see a few Forgejo settings in the app and in Scrunchee Sync because that's how my test builds reach my own devices.  Leave them blank.
