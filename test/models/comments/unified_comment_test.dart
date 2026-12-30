import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/models/scrob/scrob_comment.dart';
import 'package:scrunchee/models/tmdb/tmdb_review.dart';
import 'package:scrunchee/models/trakt/trakt_comment.dart';

TraktComment _trakt({required int id, required String createdAt, int? userRating, String? language}) => TraktComment(
  id: id,
  parentId: 0,
  createdAt: createdAt,
  comment: 'trakt $id',
  spoiler: false,
  review: false,
  replies: 0,
  likes: 0,
  userRating: userRating,
  language: language,
  user: const TraktCommentUser(username: 'traktuser', ids: TraktCommentUserIds()),
);

void main() {
  group('UnifiedComment.fromTrakt', () {
    test('maps a rated comment to a 0-10 scale', () {
      final c = UnifiedComment.fromTrakt(_trakt(id: 1, createdAt: '2026-01-01T00:00:00.000Z', userRating: 6));
      expect(c.source, CommentSource.trakt);
      expect(c.ratingLabel, '6/10');
    });

    test('no rating when the commenter left none', () {
      final c = UnifiedComment.fromTrakt(_trakt(id: 1, createdAt: '2026-01-01T00:00:00.000Z'));
      expect(c.ratingLabel, isNull);
    });
  });

  group('UnifiedComment.fromTmdb', () {
    test('maps a fractional rating, trimmed when whole', () {
      final r = TmdbReview(
        id: 'r1',
        authorDisplayName: 'Reviewer',
        rating: 8.0,
        content: 'good',
        createdAt: DateTime.parse('2026-01-02T00:00:00.000Z'),
      );
      final c = UnifiedComment.fromTmdb(r);
      expect(c.source, CommentSource.tmdb);
      expect(c.ratingLabel, '8/10');
    });

    test('keeps one decimal for a non-whole rating', () {
      final r = TmdbReview(
        id: 'r2',
        authorDisplayName: 'Reviewer',
        rating: 7.5,
        content: 'ok',
        createdAt: DateTime.parse('2026-01-02T00:00:00.000Z'),
      );
      expect(UnifiedComment.fromTmdb(r).ratingLabel, '7.5/10');
    });
  });

  group('UnifiedComment.fromScrob', () {
    final scrobComment = ScrobComment(
      id: 1,
      userId: 2,
      username: 'u',
      displayName: 'U',
      userIsPublic: true,
      content: 'hi',
      isSpoiler: false,
      createdAt: DateTime.parse('2026-01-01T00:00:00.000Z'),
    );

    test('has no rating at construction - CommentsProvider attaches it separately', () {
      final c = UnifiedComment.fromScrob(scrobComment);
      expect(c.source, CommentSource.scrob);
      expect(c.rating, isNull);
      expect(c.ratingLabel, isNull);
      expect(c.rawScrob, same(scrobComment));
    });

    // 2026-09-10 user request: "hook up the scrob comment with a rating
    // too" - CommentsProvider._withScrobRatings calls this after a
    // separate per-author lookup (scrob keeps ratings and comments in
    // different tables, unlike Trakt).
    test('copyWithRating attaches a rating without losing rawScrob/isFriend', () {
      final c = UnifiedComment.fromScrob(scrobComment).copyWithFriend(true).copyWithRating(rating: 7, ratingMax: 10);
      expect(c.rating, 7);
      expect(c.ratingMax, 10);
      expect(c.ratingLabel, '7/10');
      expect(c.isFriend, isTrue);
      expect(c.rawScrob, same(scrobComment));
    });
  });

  group('sortedByDateDesc / groupedBySource', () {
    late List<UnifiedComment> mixed;

    setUp(() {
      mixed = [
        UnifiedComment.fromTrakt(_trakt(id: 1, createdAt: '2026-01-01T00:00:00.000Z')),
        UnifiedComment.fromScrob(
          ScrobComment(
            id: 1,
            userId: 1,
            username: 'a',
            displayName: 'A',
            userIsPublic: true,
            content: 'newest',
            isSpoiler: false,
            createdAt: DateTime.parse('2026-01-03T00:00:00.000Z'),
          ),
        ),
        UnifiedComment.fromTmdb(
          TmdbReview(
            id: 'r1',
            authorDisplayName: 'B',
            content: 'middle',
            createdAt: DateTime.parse('2026-01-02T00:00:00.000Z'),
          ),
        ),
      ];
    });

    test('sortedByDateDesc interleaves by date regardless of source', () {
      final sorted = mixed.sortedByDateDesc();
      expect(sorted.map((c) => c.source), [CommentSource.scrob, CommentSource.tmdb, CommentSource.trakt]);
    });

    test('groupedBySource clusters by source in enum order, newest-first within each', () {
      final grouped = mixed.groupedBySource();
      expect(grouped.map((c) => c.source), [CommentSource.trakt, CommentSource.tmdb, CommentSource.scrob]);
    });
  });

  group('englishFirst', () {
    UnifiedComment trakt(int id, {String? language}) =>
        UnifiedComment.fromTrakt(_trakt(id: id, createdAt: '2026-01-01T00:00:00.000Z', language: language));
    List<String> ids(List<UnifiedComment> comments) => comments.map((c) => c.id).toList();

    test('puts other languages after English, keeping the order within each', () {
      final comments = [
        trakt(1, language: 'fr'),
        trakt(2, language: 'en'),
        trakt(3, language: 'de'),
        trakt(4, language: 'en'),
      ];
      expect(ids(comments.englishFirst()), ['2', '4', '1', '3']);
    });

    test('a comment without a language counts as English, whatever its source', () {
      final review = UnifiedComment.fromTmdb(
        TmdbReview(id: 'r1', authorDisplayName: 'B', content: 'ok', createdAt: DateTime.utc(2026)),
      );
      expect(ids([trakt(1, language: 'fr'), trakt(2), review, trakt(3, language: 'en')].englishFirst()), [
        '2',
        'r1',
        '3',
        '1',
      ]);
    });

    test('handles an empty list', () => expect(<UnifiedComment>[].englishFirst(), isEmpty));
  });
}
