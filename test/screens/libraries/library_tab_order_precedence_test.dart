import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/library_tab_type.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_library.dart';
import 'package:scrunchee/screens/libraries/libraries_screen.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../../test_helpers/prefs.dart';

// BACKLOG-Y38: resolveLibraryTabOrder's three-tier precedence (per-library
// override > per-profile plugin-synced order > global default) — added
// alongside the plugin's new LibraryTabOrder/UserLibraryTabOrder sync.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  const library = MediaLibrary(id: 'lib1', backend: MediaBackend.jellyfin, title: 'Movies', serverId: 'server1');
  const profileId = 'profile1';

  test('falls back to the global default when nothing else is set', () async {
    final order = resolveLibraryTabOrder(library, profileId: profileId);
    expect(order, LibraryTabType.values);
  });

  test('a profile-scoped synced order overrides the global default', () async {
    await SettingsService.instance.write(SettingsService.libraryTabOrderForProfile(profileId), [
      'browse',
      'recommended',
      'genres',
      'collections',
      'playlists',
    ]);
    final order = resolveLibraryTabOrder(library, profileId: profileId);
    expect(order.first, LibraryTabType.browse);
    expect(order[1], LibraryTabType.recommended);
  });

  test('a per-library override wins over the profile-scoped synced order', () async {
    await SettingsService.instance.write(SettingsService.libraryTabOrderForProfile(profileId), [
      'browse',
      'recommended',
      'genres',
      'collections',
      'playlists',
    ]);
    await SettingsService.instance.write(SettingsService.libraryTabOrderOverridePref(library.globalKey), [
      'playlists',
      'collections',
      'genres',
      'browse',
      'recommended',
    ]);
    final order = resolveLibraryTabOrder(library, profileId: profileId);
    expect(order.first, LibraryTabType.playlists);
  });

  test('with no active profile (profileId null), only the global default applies', () async {
    await SettingsService.instance.write(SettingsService.libraryTabOrder, [
      'collections',
      'recommended',
      'browse',
      'genres',
      'playlists',
    ]);
    final order = resolveLibraryTabOrder(library, profileId: null);
    expect(order.first, LibraryTabType.collections);
  });
}
