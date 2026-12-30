import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/scrob/scrob_avatar.dart';
import 'package:scrunchee/models/scrob/scrob_profile.dart';

void main() {
  group('ScrobProfile.fromJson null tmdb_id (2026-10-15 real-device report)', () {
    // Real bug: scrob sends `tmdb_id: null` for an episode with no TMDB id
    // of its own. The hard `as int` cast threw, so the whole profile came
    // back null - an empty Friends section and a padlock on the profile.
    Map<String, dynamic> profileWith(List<Map<String, dynamic>> shows) => {
      'id': 2,
      'username': 'Alex',
      'display_name': 'Alex',
      'created_at': '2026-09-07T13:00:08.192151',
      'recently_watched_shows': shows,
      'following': [
        {'id': 5, 'display_name': 'claude', 'avatar_url': null},
        {'id': 3, 'display_name': 'GeneralBovid', 'avatar_url': null},
      ],
    };

    test("falls back to the show's id for an episode with a null tmdb_id", () {
      final profile = ScrobProfile.fromJson(
        profileWith([
          {
            'tmdb_id': null,
            'media_type': 'episode',
            'title': "Rayne Ames and God's Gift",
            'show_tmdb_id': 204832,
            'season_number': 1,
            'episode_number': 3,
          },
        ]),
        baseUrl: 'http://scrob.example.com',
      );

      expect(profile.following.map((f) => f.displayName), ['claude', 'GeneralBovid']);
      expect(profile.recentlyWatchedShows.single.openTmdbId, 204832);
    });

    test('skips an entry with no usable id instead of failing the profile', () {
      final profile = ScrobProfile.fromJson(
        profileWith([
          {'tmdb_id': null, 'media_type': 'episode', 'show_tmdb_id': null},
          {'tmdb_id': 1399, 'media_type': 'series', 'title': 'Game of Thrones'},
        ]),
        baseUrl: 'http://scrob.example.com',
      );

      expect(profile.recentlyWatchedShows.map((e) => e.tmdbId), [1399]);
      expect(profile.following, hasLength(2));
    });

    test('skips a comment missing its tmdb_id', () {
      final profile = ScrobProfile.fromJson({
        ...profileWith(const []),
        'recent_comments': [
          {'id': 1, 'content': 'x', 'tmdb_id': null, 'created_at': '2026-10-01T00:00:00'},
          {'id': 2, 'content': 'y', 'tmdb_id': 550, 'created_at': '2026-10-01T00:00:00'},
        ],
      }, baseUrl: 'http://scrob.example.com');

      expect(profile.recentComments.map((c) => c.id), [2]);
    });
  });

  group('resolveScrobAvatarUrl (2026-10-15)', () {
    // Real bug: base + /profile/avatar/{id} is scrob's web page, not the
    // image; the image is behind /api/proxy and needs the API key.
    test('goes through /api/proxy with the API key', () {
      expect(
        resolveScrobAvatarUrl('http://scrob.example.com', '/profile/avatar/2', apiKey: 'k'),
        'http://scrob.example.com/api/proxy/profile/avatar/2?api_key=k',
      );
    });

    test('leaves absolute URLs and missing avatars alone', () {
      expect(resolveScrobAvatarUrl('http://s', 'https://cdn/x.png', apiKey: 'k'), 'https://cdn/x.png');
      expect(resolveScrobAvatarUrl('http://s', null, apiKey: 'k'), isNull);
    });
  });
}
