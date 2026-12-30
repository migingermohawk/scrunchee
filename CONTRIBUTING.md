# Contributing

This is a personal project, built with [Claude Code](https://claude.com/claude-code).

- **Issues are open** for bug reports and ideas.  There is no guarantee any will be answered or acted on.  For a bug, say which version you're on (Settings → Advanced → About), which device, and what happened; a log helps (Settings → Advanced → Logs), with anything private removed.
- **Pull requests aren't accepted.**

If you're looking for a supported, actively-maintained version of this app, use [Plezy](https://github.com/edde746/plezy) instead — that's a separate project from a separate maintainer.  Plezy is linked here for context on what this fork is built from, not as a support channel: issues specific to this fork aren't something the Plezy developer handles.

See [README.md](README.md) for more on how this project works.

## Tests

`test/` is the standard Flutter unit and widget suite, laid out like `lib/`.  It uses mocked HTTP (`package:http/testing`), runs fast, and is what the automatic checks and `flutter test` run.
