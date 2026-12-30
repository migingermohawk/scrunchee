import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/models/scrob/scrob_comment.dart';
import 'package:scrunchee/models/tmdb/tmdb_review.dart';
import 'package:scrunchee/models/trakt/trakt_comment.dart';
import 'package:scrunchee/screens/trakt_comments_screen.dart';

TraktComment _trakt({required int id, required String createdAt, int? userRating}) => TraktComment(
  id: id,
  parentId: 0,
  createdAt: createdAt,
  comment: 'trakt $id',
  spoiler: false,
  review: false,
  replies: 0,
  likes: 0,
  userRating: userRating,
  user: const TraktCommentUser(username: 'u', ids: TraktCommentUserIds()),
);

void main() {
  group('CommentSortMode.apply', () {
    late List<UnifiedComment> mixed;

    setUp(() {
      mixed = [
        UnifiedComment.fromTrakt(_trakt(id: 1, createdAt: '2026-01-02T00:00:00.000Z', userRating: 4)),
        UnifiedComment.fromScrob(
          ScrobComment(
            id: 1,
            userId: 1,
            username: 'a',
            displayName: 'A',
            userIsPublic: true,
            content: 'no rating',
            isSpoiler: false,
            createdAt: DateTime.parse('2026-01-03T00:00:00.000Z'),
          ),
        ),
        UnifiedComment.fromTmdb(
          TmdbReview(
            id: 'r1',
            authorDisplayName: 'B',
            rating: 9,
            content: 'high rating',
            createdAt: DateTime.parse('2026-01-01T00:00:00.000Z'),
          ),
        ),
      ];
    });

    test('newest sorts by date descending', () {
      final sorted = CommentSortMode.newest.apply(mixed);
      expect(sorted.map((c) => c.source), [CommentSource.scrob, CommentSource.trakt, CommentSource.tmdb]);
    });

    test('oldest sorts by date ascending', () {
      final sorted = CommentSortMode.oldest.apply(mixed);
      expect(sorted.map((c) => c.source), [CommentSource.tmdb, CommentSource.trakt, CommentSource.scrob]);
    });

    test('highest puts the highest rating first, unrated last', () {
      final sorted = CommentSortMode.highest.apply(mixed);
      expect(sorted.map((c) => c.rating), [9.0, 4.0, null]);
    });

    test('lowest puts the lowest rating first, unrated last', () {
      final sorted = CommentSortMode.lowest.apply(mixed);
      expect(sorted.map((c) => c.rating), [4.0, 9.0, null]);
    });

    test('bySource clusters by CommentSource enum order', () {
      final sorted = CommentSortMode.bySource.apply(mixed);
      expect(sorted.map((c) => c.source), [CommentSource.trakt, CommentSource.tmdb, CommentSource.scrob]);
    });
  });
}
