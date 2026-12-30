import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/scrob/scrob_friend_profile.dart';
import 'package:scrunchee/models/scrob/scrob_profile.dart';
import 'package:scrunchee/services/social/social_feed.dart';

final _now = DateTime(2026, 10, 21, 12);

ScrobProfileMediaEntry _movie(int id, String title, DateTime at, {double? rating}) =>
    ScrobProfileMediaEntry(tmdbId: id, mediaType: 'movie', title: title, watchedAt: at, userRating: rating);

ScrobProfile _profile(
  int id,
  String name, {
  List<ScrobProfileMediaEntry> movies = const [],
  List<ScrobProfileMediaEntry> shows = const [],
  List<ScrobProfileComment> comments = const [],
}) => ScrobProfile(
  id: id,
  username: name.toLowerCase(),
  displayName: name,
  createdAt: DateTime(2026),
  recentlyWatchedMovies: movies,
  recentlyWatchedShows: shows,
  recentComments: comments,
);

void main() {
  const ann = ScrobFriendProfile(id: 1, displayName: 'Ann');
  const bob = ScrobFriendProfile(id: 2, displayName: 'Bob');

  test('two friends watching the same title is one card naming both, newest first', () {
    final feed = buildSocialFeed(
      friends: [ann, bob],
      profiles: {
        1: _profile(1, 'Ann', movies: [_movie(10, 'Coraline', _now.subtract(const Duration(days: 2)), rating: 9)]),
        2: _profile(2, 'Bob', movies: [_movie(10, 'Coraline', _now.subtract(const Duration(hours: 5)))]),
      },
      window: const Duration(days: 7),
      now: _now,
    );
    expect(feed.watches, hasLength(1));
    expect(feed.watches.single.friends.map((f) => f.displayName), ['Bob', 'Ann']);
    expect(feed.watches.single.watchedAt, _now.subtract(const Duration(hours: 5)));
    expect(feed.watches.single.rating, 9);
  });

  test('anything older than the window is left out', () {
    final feed = buildSocialFeed(
      friends: [ann],
      profiles: {
        1: _profile(
          1,
          'Ann',
          movies: [
            _movie(10, 'New', _now.subtract(const Duration(hours: 3))),
            _movie(11, 'Old', _now.subtract(const Duration(days: 3))),
          ],
        ),
      },
      window: const Duration(hours: 24),
      now: _now,
    );
    expect(feed.watches.map((w) => w.title), ['New']);
  });

  test('a private or missing profile contributes nothing', () {
    final feed = buildSocialFeed(
      friends: [ann, bob],
      profiles: {
        1: null,
        2: _profile(2, 'Bob', movies: [_movie(12, 'X', _now.subtract(const Duration(hours: 1)))]),
      },
      window: const Duration(days: 7),
      now: _now,
    );
    expect(feed.watches.single.friends.single.displayName, 'Bob');
  });

  test('recent comments are included, newest first, inside the window only', () {
    ScrobProfileComment comment(int id, DateTime at) =>
        ScrobProfileComment(id: id, content: 'c$id', mediaType: 'movie', tmdbId: id, createdAt: at);
    final feed = buildSocialFeed(
      friends: [ann],
      profiles: {
        1: _profile(
          1,
          'Ann',
          comments: [
            comment(1, _now.subtract(const Duration(days: 1))),
            comment(2, _now.subtract(const Duration(hours: 2))),
            comment(3, _now.subtract(const Duration(days: 40))),
          ],
        ),
      },
      window: const Duration(days: 7),
      now: _now,
    );
    expect(feed.comments.map((c) => c.comment.id), [2, 1]);
  });
}
