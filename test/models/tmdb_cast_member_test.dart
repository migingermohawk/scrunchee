import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/tmdb/tmdb_cast_member.dart';

void main() {
  group('TmdbCastMember.fromJson', () {
    test('parses id/name/character and resolves a profile image URL', () {
      final member = TmdbCastMember.fromJson({
        'id': 123,
        'name': 'Jane Doe',
        'character': 'The Hero',
        'profile_path': '/abc123.jpg',
      });
      expect(member.id, 123);
      expect(member.name, 'Jane Doe');
      expect(member.character, 'The Hero');
      expect(member.profileImageUrl, 'https://image.tmdb.org/t/p/w185/abc123.jpg');
    });

    test('null profile_path yields a null profileImageUrl', () {
      final member = TmdbCastMember.fromJson({'id': 1, 'name': 'No Photo', 'character': null, 'profile_path': null});
      expect(member.profileImageUrl, isNull);
    });

    test('missing name falls back to empty string', () {
      final member = TmdbCastMember.fromJson({'id': 1, 'profile_path': null});
      expect(member.name, '');
    });
  });
}
