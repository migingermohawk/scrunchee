import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/friends/friend_entry.dart';
import 'package:scrunchee/models/scrob/scrob_friend_profile.dart';
import 'package:scrunchee/models/scrob/scrob_rating.dart';
import 'package:scrunchee/models/scrob/scrob_watcher.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';

ScrobFriendRating _rating(int id, String name, double value, {String? review, DateTime? at}) => ScrobFriendRating(
  profile: ScrobFriendProfile(id: id, displayName: name),
  rating: ScrobRating(rating: value, review: review, ratedAt: at ?? DateTime(2026, 10, 1)),
);

void main() {
  group('mergeScrobFriends', () {
    test('a friend who rated and watched is one card with both', () {
      final merged = mergeScrobFriends(
        ratings: [_rating(1, 'Ann', 8.5, review: 'Loved it')],
        watchers: [ScrobWatcher(id: 1, displayName: 'Ann', lastWatchedAt: DateTime(2026, 10, 5))],
      );
      expect(merged, hasLength(1));
      expect(merged.single.rating, 8.5);
      expect(merged.single.review, 'Loved it');
      expect(merged.single.watchedAt, DateTime(2026, 10, 5));
      expect(merged.single.scrobUserId, 1);
    });

    test('a friend who only watched, and one who only rated, each still get a card', () {
      final merged = mergeScrobFriends(
        ratings: [_rating(2, 'Bob', 6)],
        watchers: [ScrobWatcher(id: 3, displayName: 'Cat', lastWatchedAt: DateTime(2026, 10, 2))],
      );
      expect(merged.map((e) => e.displayName), unorderedEquals(['Bob', 'Cat']));
      expect(merged.firstWhere((e) => e.displayName == 'Cat').rating, isNull);
      expect(merged.firstWhere((e) => e.displayName == 'Bob').watchedAt, isNull);
    });
  });

  group('sortFriendEntries', () {
    test('newest activity first, undated last', () {
      FriendEntry e(String name, DateTime? at) =>
          FriendEntry(source: FriendSource.trakt, key: name, displayName: name, watchedAt: at);
      final sorted = sortFriendEntries([
        e('none', null),
        e('old', DateTime(2026, 1, 1)),
        e('new', DateTime(2026, 9, 1)),
      ]);
      expect(sorted.map((x) => x.displayName), ['new', 'old', 'none']);
    });

    test('a rating date orders a friend who rated without a watch date', () {
      final sorted = sortFriendEntries([
        FriendEntry(source: FriendSource.scrob, key: '1', displayName: 'rated', ratedAt: DateTime(2026, 10, 9)),
        FriendEntry(source: FriendSource.trakt, key: 'b', displayName: 'watched', watchedAt: DateTime(2026, 10, 1)),
      ]);
      expect(sorted.first.displayName, 'rated');
    });
  });
}
