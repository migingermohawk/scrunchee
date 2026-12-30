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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('isAdminActionAllowedForMediaItem', () {
    test('blocks non-admin Plex Home users on Plex items', () {
      final profile = Profile.virtualPlexHome(connectionId: 'plex-1', homeUser: _homeUser(admin: false));

      expect(
        isAdminActionAllowedForMediaItem(isOwnerOrAdmin: true, itemBackend: MediaBackend.plex, activeProfile: profile),
        isFalse,
      );
    });

    test('does not apply Plex Home role to Jellyfin items', () {
      final profile = Profile.virtualPlexHome(connectionId: 'plex-1', homeUser: _homeUser(admin: false));

      expect(
        isAdminActionAllowedForMediaItem(
          isOwnerOrAdmin: true,
          itemBackend: MediaBackend.jellyfin,
          activeProfile: profile,
        ),
        isTrue,
      );
    });

    test('allows Plex admin Home users on Plex items', () {
      final profile = Profile.virtualPlexHome(connectionId: 'plex-1', homeUser: _homeUser(admin: true));

      expect(
        isAdminActionAllowedForMediaItem(isOwnerOrAdmin: true, itemBackend: MediaBackend.plex, activeProfile: profile),
        isTrue,
      );
    });
  });

  group('supportsMetadataEdit', () {
    test('allows Jellyfin video metadata edit through capability gate', () {
      final client = JellyfinClient.forTesting(
        connection: _jellyfinConnection(),
        httpClient: MockClient((_) async => http.Response('', 204)),
      );
      addTearDown(client.close);

      expect(supportsMetadataEdit(client, MediaKind.movie), isTrue);
      expect(supportsMetadataEdit(client, MediaKind.show), isTrue);
      expect(supportsMetadataEdit(client, MediaKind.track), isFalse);
    });
  });

  group('MediaContextMenu actions', () {
    testWidgets('file info client resolution failure shows an error without popping another route', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      TvDetectionService.debugSetTVOverride(true);
      addTearDown(() => TvDetectionService.debugSetTVOverride(null));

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
      final item = MediaItem(
        id: 'movie-1',
        backend: MediaBackend.jellyfin,
        kind: MediaKind.movie,
        title: 'Movie',
        serverId: 'missing-server',
      );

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

      await tester.tap(find.text(t.mediaMenu.fileInfo));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('target'), findsOneWidget);
    });

    // Feature 40: Discovery stand-ins get their own menu (watched/rate via
    // scrob or the Jellyfin copy, Cancel Request on My Requests) — never the
    // library's server actions. No scrob, no library copy and outside My
    // Requests there's nothing to offer, so no menu opens at all.
    // Feature 41: Discovery rails (DiscoveryHubSection) get the same menu as
    // the grids, and Mark as Watched / Rate appear once a tracker's watch
    // state covers Discovery and its Ratings are on.
    testWidgets('long-press on a Discovery rail card offers Mark as Watched and Rate', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      resetSharedPreferencesForTest();
      SettingsService.resetForTesting();
      await tester.runAsync(SettingsService.getInstance);
      TrackerSettings.activeProfileId = null;
      addTearDown(() {
        resetSharedPreferencesForTest();
        SettingsService.resetForTesting();
      });
      final settings = SettingsService.instance;
      await tester.runAsync(() async {
        await settings.write(SettingsService.scrobBaseUrl, 'http://scrob');
        await settings.write(SettingsService.scrobApiKey, 'k');
        await settings.write(TrackerSettings.watchScopePref(TrackerService.scrob), WatchStateScope.discovery);
        await settings.write(TrackerSettings.capabilityPref(TrackerService.scrob, TrackerCapability.rate), true);
      });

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
      final seerr = SeerrProvider(
        registry: RequestServiceRegistry(db),
        profileRegistry: ProfileRequestServiceRegistry(db),
      );
      addTearDown(() async {
        seerr.dispose();
        activeProfileProvider.dispose();
        await plexHome.dispose();
        multiServerProvider.dispose();
        manager.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
              ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
              ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
            ],
            child: MaterialApp(
              theme: monoTheme(dark: true),
              home: Scaffold(
                body: HubRowList(
                  hubs: [
                    MediaHub(
                      id: 'trending',
                      title: 'Trending',
                      type: 'movie',
                      items: [
                        const DiscoverMediaItem(
                          tmdbId: 603,
                          title: 'The Matrix',
                          mediaType: DiscoverMediaKind.movie,
                        ).toMediaItem(),
                      ],
                    ),
                  ],
                  iconForHub: (_, _) => Icons.star,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.longPress(find.text('The Matrix'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(t.mediaMenu.markAsWatched), findsOneWidget);
      expect(find.text(t.mediaMenu.rate), findsOneWidget);
    });

    // Feature 46: "Not interested" hides the title through the shared
    // DiscoverWatchedCache, with an Undo snackbar.
    testWidgets('Not interested hides the title and Undo brings it back', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      resetSharedPreferencesForTest();
      SettingsService.resetForTesting();
      await tester.runAsync(SettingsService.getInstance);
      TrackerSettings.activeProfileId = null;
      addTearDown(() {
        resetSharedPreferencesForTest();
        SettingsService.resetForTesting();
      });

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
      final seerr = SeerrProvider(
        registry: RequestServiceRegistry(db),
        profileRegistry: ProfileRequestServiceRegistry(db),
      );
      final watchedCache = DiscoverWatchedCache(multiServerProvider);
      addTearDown(() async {
        watchedCache.dispose();
        seerr.dispose();
        activeProfileProvider.dispose();
        await plexHome.dispose();
        multiServerProvider.dispose();
        manager.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
              ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
              ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
              ChangeNotifierProvider<DiscoverWatchedCache>.value(value: watchedCache),
            ],
            child: MaterialApp(
              theme: monoTheme(dark: true),
              home: Scaffold(
                body: HubRowList(
                  hubs: [
                    MediaHub(
                      id: 'trending',
                      title: 'Trending',
                      type: 'movie',
                      items: [
                        const DiscoverMediaItem(
                          tmdbId: 603,
                          title: 'The Matrix',
                          mediaType: DiscoverMediaKind.movie,
                        ).toMediaItem(),
                      ],
                    ),
                  ],
                  iconForHub: (_, _) => Icons.star,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.longPress(find.text('The Matrix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.mediaMenu.notInterested));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(watchedCache.isNotInterested(603, isShow: false), isTrue);
      expect(find.text(t.discover.hiddenNotInterested), findsOneWidget);

      await tester.tap(find.text(t.common.undo));
      await tester.pumpAndSettle();
      expect(watchedCache.isNotInterested(603, isShow: false), isFalse);

      // BACKLOG-AA28: hidden everywhere = still markable, but no Undo and no
      // "Interested again" — the way back is the admin's.
      await SettingsService.instance.write(hideNotInterestedEverywherePref(null), true);
      await tester.longPress(find.text('The Matrix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.mediaMenu.notInterested));
      await tester.pumpAndSettle();
      expect(watchedCache.isNotInterested(603, isShow: false), isTrue);
      expect(find.text(t.common.undo), findsNothing);

      await tester.longPress(find.text('The Matrix'));
      await tester.pumpAndSettle();
      expect(find.text(t.mediaMenu.interestedAgain), findsNothing);
    });

    testWidgets('Discovery item with no scrob, library copy or request scope opens no menu', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      TvDetectionService.debugSetTVOverride(true);
      addTearDown(() => TvDetectionService.debugSetTVOverride(null));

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
      final seerr = SeerrProvider(
        registry: RequestServiceRegistry(db),
        profileRegistry: ProfileRequestServiceRegistry(db),
      );
      addTearDown(() async {
        seerr.dispose();
        activeProfileProvider.dispose();
        await plexHome.dispose();
        multiServerProvider.dispose();
        manager.dispose();
        await db.close();
      });

      final menuKey = GlobalKey<MediaContextMenuState>();
      final item = const DiscoverMediaItem(
        tmdbId: 42,
        title: 'Requested Movie',
        mediaType: DiscoverMediaKind.movie,
        requestStatus: RequestStatus.pending,
      ).toMediaItem();

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
              ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
              ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
            ],
            child: MaterialApp(
              theme: monoTheme(dark: true),
              home: Scaffold(
                body: Center(
                  child: MediaContextMenu(
                    key: menuKey,
                    item: item,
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

      expect(tester.takeException(), isNull);
      expect(menuKey.currentState!.isContextMenuOpen, isFalse);
      expect(find.text(t.mediaMenu.markAsWatched), findsNothing);
      expect(find.text(t.mediaMenu.rate), findsNothing);
      expect(find.text(t.mediaMenu.fileInfo), findsNothing);
    });
  });
}

PlexHomeUser _homeUser({required bool admin}) {
  return PlexHomeUser(
    id: 0,
    uuid: 'home-user',
    title: 'Home User',
    username: null,
    email: null,
    friendlyName: null,
    thumb: 'https://plex.tv/users/home-user/avatar',
    hasPassword: false,
    restricted: false,
    updatedAt: null,
    admin: admin,
    guest: false,
    protected: false,
  );
}

JellyfinConnection _jellyfinConnection() {
  return JellyfinConnection(
    id: 'srv-1/user-1',
    baseUrl: 'https://jf.example.com',
    serverName: 'Home',
    serverMachineId: 'srv-1',
    userId: 'user-1',
    userName: 'edde',
    accessToken: 'tok',
    deviceId: 'dev',
    isAdministrator: true,
    createdAt: DateTime.fromMillisecondsSinceEpoch(0),
  );
}
