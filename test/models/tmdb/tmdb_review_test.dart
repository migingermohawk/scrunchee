import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/tmdb/tmdb_review.dart';

void main() {
  group('TmdbReview.fromJson avatar URL resolution', () {
    // Real bug (2026-09-08): the raw author_details.avatar_path was passed
    // straight through as if already a loadable URL - neither of TMDB's two
    // real shapes for this field is one on its own.
    test('prefixes a plain TMDB-relative avatar path with the image CDN base', () {
      final review = TmdbReview.fromJson({
        'id': '1',
        'author': 'Alex',
        'author_details': {'avatar_path': '/abc123.jpg'},
        'content': 'Great movie',
        'created_at': '2026-08-04T00:00:00.000Z',
      });

      expect(review.authorAvatarUrl, 'https://image.tmdb.org/t/p/w80/abc123.jpg');
    });

    test('strips the stray leading slash from a Gravatar-backed avatar URL', () {
      final review = TmdbReview.fromJson({
        'id': '2',
        'author': 'Alex',
        'author_details': {'avatar_path': '/https://secure.gravatar.com/avatar/xyz.jpg'},
        'content': 'Great movie',
        'created_at': '2026-08-04T00:00:00.000Z',
      });

      expect(review.authorAvatarUrl, 'https://secure.gravatar.com/avatar/xyz.jpg');
    });

    test('is null when TMDB has no avatar_path at all', () {
      final review = TmdbReview.fromJson({
        'id': '3',
        'author': 'Alex',
        'author_details': <String, dynamic>{},
        'content': 'Great movie',
        'created_at': '2026-08-04T00:00:00.000Z',
      });

      expect(review.authorAvatarUrl, isNull);
    });

    test('is null when avatar_path is an empty string', () {
      final review = TmdbReview.fromJson({
        'id': '4',
        'author': 'Alex',
        'author_details': {'avatar_path': ''},
        'content': 'Great movie',
        'created_at': '2026-08-04T00:00:00.000Z',
      });

      expect(review.authorAvatarUrl, isNull);
    });
  });
}
