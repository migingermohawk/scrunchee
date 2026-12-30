import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/utils/play_button_label.dart';

const _minute = Duration.millisecondsPerMinute;

void main() {
  setUp(() => LocaleSettings.setLocaleSync(AppLocale.en));

  String movie({int? offset, int? duration, bool short = false}) =>
      playButtonText(kind: MediaKind.movie, offsetMs: offset, durationMs: duration, short: short);

  String episodeOf(MediaKind kind, {int? offset, int? duration, bool short = false}) =>
      playButtonText(kind: kind, season: 2, episode: 5, offsetMs: offset, durationMs: duration, short: short);

  test('a movie or episode that has not been started reads Play', () {
    for (final kind in [MediaKind.movie, MediaKind.episode]) {
      expect(playButtonText(kind: kind, season: 2, episode: 5, durationMs: 90 * _minute), 'Play');
    }
    expect(movie(offset: 0, duration: 90 * _minute), 'Play');
  });

  test('a part-watched movie or episode says how long is left', () {
    for (final kind in [MediaKind.movie, MediaKind.episode]) {
      expect(playButtonText(kind: kind, offsetMs: 43 * _minute, durationMs: 90 * _minute), 'Resume · 47 min left');
    }
  });

  test('a show or season names the episode Play starts', () {
    for (final kind in [MediaKind.show, MediaKind.season]) {
      expect(episodeOf(kind, duration: 45 * _minute), 'Play S2E5');
      expect(episodeOf(kind, offset: 22 * _minute, duration: 45 * _minute), 'Resume S2E5 · 23 min left');
    }
  });

  test('an hour or more reads in hours and minutes', () {
    expect(movie(offset: _minute, duration: 73 * _minute), 'Resume · 1 h 12 min left');
    expect(movie(offset: _minute, duration: 61 * _minute), 'Resume · 1 h left');
    expect(movie(offset: _minute, duration: 60 * _minute), 'Resume · 59 min left');
    expect(movie(offset: _minute, duration: 121 * _minute), 'Resume · 2 h left');
  });

  test('under a minute left drops the time', () {
    expect(movie(offset: 89 * _minute + 1, duration: 90 * _minute), 'Resume');
    expect(movie(offset: 89 * _minute, duration: 90 * _minute), 'Resume · 1 min left');
    expect(movie(offset: 91 * _minute, duration: 90 * _minute), 'Resume');
    expect(episodeOf(MediaKind.show, offset: 45 * _minute - 1, duration: 45 * _minute), 'Resume S2E5');
  });

  test('an unknown duration drops the time', () {
    expect(movie(offset: _minute), 'Resume');
    expect(movie(offset: _minute, duration: 0), 'Resume');
    expect(episodeOf(MediaKind.season, offset: _minute), 'Resume S2E5');
  });

  test('a show with no episode to name yet reads Play', () {
    expect(playButtonText(kind: MediaKind.season), 'Play');
  });

  test('the short form keeps only the action', () {
    expect(episodeOf(MediaKind.show, offset: _minute, duration: 45 * _minute, short: true), 'Resume');
    expect(episodeOf(MediaKind.show, short: true), 'Play');
    expect(movie(offset: _minute, duration: 90 * _minute, short: true), 'Resume');
  });
}
