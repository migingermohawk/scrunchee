import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/scrob/scrob_comment.dart';

void main() {
  group('ScrobComment.fromJson avatar URL resolution (BACKLOG-U6/2026-09-09 bug fix)', () {
    // Real bug: scrob's own avatar_url is always a relative
    // /profile/avatar/{id} path (confirmed against the real backend's
    // list_comments/get_public_profile responses) - it was previously
    // passed straight through to CachedNetworkImageProvider as-is, so no
    // scrob avatar (comments or friend-rating cards) ever actually loaded.
    test('prefixes a relative avatar path with the base URL when baseUrl is passed', () {
      final comment = ScrobComment.fromJson({
        'id': 1,
        'user_id': 2,
        'username': 'ginger',
        'display_name': 'Alex',
        'avatar_url': '/profile/avatar/2',
        'user_is_public': true,
        'content': 'Great movie',
        'is_spoiler': false,
        'created_at': '2026-09-01T00:00:00.000Z',
      }, baseUrl: 'http://scrob.example.com');

      expect(comment.avatarUrl, 'http://scrob.example.com/api/proxy/profile/avatar/2');
    });

    test('is null when avatar_url is null, regardless of baseUrl', () {
      final comment = ScrobComment.fromJson({
        'id': 1,
        'user_id': 2,
        'username': 'ginger',
        'display_name': 'Alex',
        'avatar_url': null,
        'user_is_public': true,
        'content': 'Great movie',
        'is_spoiler': false,
        'created_at': '2026-09-01T00:00:00.000Z',
      }, baseUrl: 'http://scrob.example.com');

      expect(comment.avatarUrl, isNull);
    });

    test('leaves the raw path untouched when no baseUrl is passed (test-only escape hatch)', () {
      final comment = ScrobComment.fromJson({
        'id': 1,
        'user_id': 2,
        'username': 'ginger',
        'display_name': 'Alex',
        'avatar_url': '/profile/avatar/2',
        'user_is_public': true,
        'content': 'Great movie',
        'is_spoiler': false,
        'created_at': '2026-09-01T00:00:00.000Z',
      });

      expect(comment.avatarUrl, '/profile/avatar/2');
    });
  });
}
