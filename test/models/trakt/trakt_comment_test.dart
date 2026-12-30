import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/trakt/trakt_comment.dart';

TraktComment _comment(int id, {String? language}) => TraktComment(
  id: id,
  parentId: 0,
  createdAt: '2026-01-0${id}T00:00:00.000Z',
  comment: 'comment $id',
  spoiler: false,
  review: false,
  replies: 0,
  likes: 0,
  language: language,
  user: const TraktCommentUser(username: 'user', ids: TraktCommentUserIds()),
);

void main() {
  group('TraktCommentListPrioritization (BACKLOG-U4 follow-up)', () {
    test('moves non-English comments after English ones, preserving relative order', () {
      final comments = [
        _comment(1, language: 'fr'),
        _comment(2, language: 'en'),
        _comment(3, language: 'de'),
        _comment(4, language: 'en'),
      ];

      final result = comments.prioritizingEnglish();

      expect(result.map((c) => c.id).toList(), [2, 4, 1, 3]);
    });

    test('treats untagged (null language) comments as English rather than pushing them back', () {
      final comments = [_comment(1, language: 'fr'), _comment(2), _comment(3, language: 'en')];

      final result = comments.prioritizingEnglish();

      expect(result.map((c) => c.id).toList(), [2, 3, 1]);
    });

    test('is a no-op when every comment is already English or untagged', () {
      final comments = [_comment(1, language: 'en'), _comment(2)];

      final result = comments.prioritizingEnglish();

      expect(result.map((c) => c.id).toList(), [1, 2]);
    });

    test('handles an empty list', () {
      expect(<TraktComment>[].prioritizingEnglish(), isEmpty);
    });
  });
}
