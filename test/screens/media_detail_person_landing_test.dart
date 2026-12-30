import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/landing_context.dart';
import 'package:scrunchee/media/media_role.dart';
import 'package:scrunchee/screens/media_detail_screen.dart';

void main() {
  // Feature 53 Windows test (2026-10-20): a library title whose server had no
  // cast showed TMDB's cast, and tapping a cast member did nothing.
  group('personLandingForRole', () {
    test('a TMDB-sourced cast member opens that person by TMDB id, with the image as a relative path', () {
      final landing = personLandingForRole(
        const MediaRole(
          id: 'tmdb:12094',
          tag: 'Jennifer Saunders',
          role: 'Mrs. Rubble',
          thumbPath: 'https://image.tmdb.org/t/p/w185/abc123.jpg',
        ),
        serverId: 'server-1',
      )!;

      expect(landing.title, 'Jennifer Saunders');
      expect(landing.tmdbPersonId, 12094);
      expect(landing.libraryPersonId, isNull);
      expect(landing.profilePath, '/abc123.jpg');
    });

    test('a TMDB-sourced cast member with no photo still opens, with no profile path', () {
      final landing = personLandingForRole(const MediaRole(id: 'tmdb:7', tag: 'No Photo'))!;
      expect(landing.tmdbPersonId, 7);
      expect(landing.profilePath, isNull);
    });

    test('a library cast member opens with "In your library" first, as before', () {
      final landing = personLandingForRole(
        const MediaRole(
          id: 'abc-person-id',
          tag: 'Library Person',
          thumbPath: 'http://server/Items/abc/Images/Primary',
        ),
        serverId: 'server-1',
        serverName: 'Home',
      )!;

      expect(landing.libraryPersonId, 'abc-person-id');
      expect(landing.serverId, 'server-1');
      expect(landing.tmdbPersonId, isNull);
      expect(landing.rows, contains(LandingRow.inLibrary));
    });

    test('goes nowhere with no id, a malformed TMDB id, or a library person but no server', () {
      expect(personLandingForRole(const MediaRole(id: null, tag: 'x'), serverId: 's'), isNull);
      expect(
        personLandingForRole(
          const MediaRole(id: '  ', tag: 'x'),
          serverId: 's',
        ),
        isNull,
      );
      expect(
        personLandingForRole(
          const MediaRole(id: 'tmdb:abc', tag: 'x'),
          serverId: 's',
        ),
        isNull,
      );
      expect(personLandingForRole(const MediaRole(id: 'abc-person-id', tag: 'x')), isNull);
    });
  });
}
