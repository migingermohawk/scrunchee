import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/media/studio_or_network.dart';

/// BACKLOG-Y2: the shared Studio/Network entity design — library metadata
/// gives a plain name only, Jellyseerr/TMDB gives a real logo + browsable
/// id. See the class doc for the full reasoning.
void main() {
  group('StudioOrNetwork.fromSeerrCompany', () {
    test('carries the TMDB id, name, and logo path through, and is browsable', () {
      const company = SeerrCompany(id: 420, name: 'Marvel Studios', logoPath: '/logo.png');
      final entry = StudioOrNetwork.fromSeerrCompany(company);

      expect(entry.tmdbCompanyId, 420);
      expect(entry.name, 'Marvel Studios');
      expect(entry.logoPath, '/logo.png');
      expect(entry.isBrowsable, isTrue);
    });

    test('a company with no logo still carries through correctly (falls back to text, not a broken image)', () {
      const company = SeerrCompany(id: 1, name: 'Some Indie Studio');
      final entry = StudioOrNetwork.fromSeerrCompany(company);

      expect(entry.logoPath, isNull);
      expect(entry.isBrowsable, isTrue);
    });
  });

  group('StudioOrNetwork.fromLibraryStudioName', () {
    test('a real name produces a non-browsable, logo-less entry', () {
      final entry = StudioOrNetwork.fromLibraryStudioName('Warner Bros.');

      expect(entry, isNotNull);
      expect(entry!.name, 'Warner Bros.');
      expect(entry.tmdbCompanyId, isNull);
      expect(entry.logoPath, isNull);
      expect(entry.isBrowsable, isFalse);
    });

    test('trims surrounding whitespace', () {
      final entry = StudioOrNetwork.fromLibraryStudioName('  Warner Bros.  ');
      expect(entry!.name, 'Warner Bros.');
    });

    // "Gracefully do not show" starts at construction: a null/blank studio
    // name produces no entry at all, so a caller's `if (entry != null)`
    // naturally skips rendering the row/chip for that title.
    test('null returns null', () {
      expect(StudioOrNetwork.fromLibraryStudioName(null), isNull);
    });

    test('empty string returns null', () {
      expect(StudioOrNetwork.fromLibraryStudioName(''), isNull);
    });

    test('whitespace-only string returns null', () {
      expect(StudioOrNetwork.fromLibraryStudioName('   '), isNull);
    });
  });

  group('StudioOrNetwork equality', () {
    test('two entries with the same fields are equal', () {
      const a = StudioOrNetwork(name: 'Marvel Studios', tmdbCompanyId: 420, logoPath: '/logo.png');
      const b = StudioOrNetwork(name: 'Marvel Studios', tmdbCompanyId: 420, logoPath: '/logo.png');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('a browsable and a library-only entry with the same name are not equal', () {
      const browsable = StudioOrNetwork(name: 'Marvel Studios', tmdbCompanyId: 420);
      const libraryOnly = StudioOrNetwork(name: 'Marvel Studios');
      expect(browsable, isNot(libraryOnly));
    });
  });
}
