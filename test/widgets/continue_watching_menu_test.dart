import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/services/download_storage_service.dart';
import 'package:scrunchee/services/download_manager_service.dart';
import 'package:scrunchee/providers/download_provider.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/connection/connection_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/metadata_edit/metadata_edit_adapters.dart';
import 'package:scrunchee/models/plex/plex_home_user.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/jellyfin_public_users_service.dart';
import 'package:scrunchee/profiles/plex_home_service.dart';
import 'package:scrunchee/profiles/profile_connection_registry.dart';
import 'package:scrunchee/profiles/profile_registry.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/media_context_menu.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/services/hide_watched_scope.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_settings.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';

import '../test_helpers/prefs.dart';

/// Feature 73: Continue Watching's long-press menu leads with the title's own page.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openMenu(WidgetTester tester, MediaItem item) async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final manager = MultiServerManager();
    final multiServerProvider = MultiServerProvider(manager, DataAggregationService(manager));
    final connections = ConnectionRegistry(db);
    final profileConnections = ProfileConnectionRegistry(db);
    final plexHome = PlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      plexHomeUserFetcher: (_) async => const [],
    );
    final activeProfileProvider = ActiveProfileProvider(
      registry: ProfileRegistry(db),
      plexHome: plexHome,
      connections: connections,
      profileConnections: profileConnections,
      jellyfinPublicUsers: JellyfinPublicUsersService(
        connections: connections,
        publicUserFetcher: (_) async => const [],
      ),
    );
    // Android TV lists download actions in this menu, which read the
    // DownloadProvider.
    final downloadManager = DownloadManagerService(
      database: db,
      storageService: DownloadStorageService.instance,
      clientResolver: (serverId, {clientScopeId}) => null,
    );
    downloadManager.recoveryFuture = Future<void>.value();
    final downloadProvider = DownloadProvider.forTesting(downloadManager: downloadManager, database: db);
    await downloadProvider.ensureInitialized();
    addTearDown(() async {
      downloadProvider.dispose();
      downloadManager.dispose();
      activeProfileProvider.dispose();
      await plexHome.dispose();
      multiServerProvider.dispose();
      manager.dispose();
      await db.close();
    });

    final menuKey = GlobalKey<MediaContextMenuState>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
            ChangeNotifierProvider<DownloadProvider>.value(value: downloadProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: Center(
                child: MediaContextMenu(
                  key: menuKey,
                  item: item,
                  isInContinueWatching: true,
                  child: const SizedBox(width: 120, height: 80, child: Text('target')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    menuKey.currentState!.showContextMenu(tester.element(find.text('target')));
    await tester.pumpAndSettle();
  }

  double topOf(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).last).dy;

  testWidgets('an episode offers Go to TV show, first in the menu', (tester) async {
    await openMenu(
      tester,
      MediaItem(
        id: 'ep-1',
        backend: MediaBackend.jellyfin,
        kind: MediaKind.episode,
        title: 'Pilot',
        grandparentId: 'show-1',
        grandparentTitle: 'Show',
        serverId: 'missing-server',
        viewOffsetMs: 60000,
        durationMs: 1200000,
      ),
    );
    expect(find.text('Go to TV show'), findsOneWidget);
    expect(find.text('View details'), findsNothing);
    expect(topOf(tester, 'Go to TV show'), lessThan(topOf(tester, t.mediaMenu.rate)));
  });

  testWidgets('a movie offers Go to movie details, first in the menu', (tester) async {
    await openMenu(
      tester,
      MediaItem(
        id: 'movie-1',
        backend: MediaBackend.jellyfin,
        kind: MediaKind.movie,
        title: 'Movie',
        serverId: 'missing-server',
        viewOffsetMs: 60000,
        durationMs: 6000000,
      ),
    );
    expect(find.text('Go to movie details'), findsOneWidget);
    expect(topOf(tester, 'Go to movie details'), lessThan(topOf(tester, t.mediaMenu.rate)));
  });
}
