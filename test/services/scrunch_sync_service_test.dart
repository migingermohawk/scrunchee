import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/connection/request_service_connection.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/navigation/navigation_tabs.dart';
import 'package:scrunchee/profiles/profile_request_service_connection.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/comments_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/trackers/default_tracker.dart';
import 'package:scrunchee/services/hide_watched_scope.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/plugin_services_route.dart';
import 'package:scrunchee/services/scrunch_sync_service.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/services/seasonal/seasons.dart';
import 'package:scrunchee/services/scrob/scrob_picture_mode.dart';
import 'package:scrunchee/focus/focus_pop_out_size.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/navigation/content_pages.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_settings.dart';
import 'package:scrunchee/services/update_channel.dart';

import '../test_helpers/prefs.dart';

class _FakeJellyfinClient implements JellyfinClient {
  @override
  final JellyfinConnection connection;
  _FakeJellyfinClient(this.connection);

  @override
  ServerId get serverId => ServerId(connection.serverMachineId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

JellyfinClient _fakeClient() => _FakeJellyfinClient(
  JellyfinConnection(
    id: 'server-1',
    baseUrl: 'http://jellyfin.example.com',
    serverName: 'Test Server',
    serverMachineId: 'machine-1',
    userId: 'user-1',
    userName: 'tester',
    accessToken: 'test-token',
    deviceId: 'test-device',
    createdAt: DateTime(2026),
  ),
);

/// `runScrunchSync`'s connect/revoke branches both call
/// `SeerrProvider.reloadConnection()`, which would otherwise make a real
/// `SeerrClient` network call (even against a mocked plugin response) —
/// this file only cares about the `ProfileRequestServiceConnection` row
/// lifecycle `runScrunchSync` itself owns, not `SeerrProvider`'s own auth
/// behavior (covered elsewhere), so the reload is a no-op here.
class _NoopReloadSeerrProvider extends SeerrProvider {
  _NoopReloadSeerrProvider({required super.registry, required super.profileRegistry});

  @override
  Future<void> reloadConnection() async {}
}

/// Real, in-memory-DB-backed registries by default — needed even when no
/// Seerr fields are populated, since `runScrunchSync`'s revoke branch reads
/// `RequestServiceRegistry`/`ProfileRequestServiceRegistry`/`SeerrProvider`
/// whenever a profile is active and the plugin *doesn't* supply enough to
/// (re)connect Seerr (the normal case for most of this file's fixtures).
/// A caller that wants to inspect/pre-populate the registries across
/// multiple sync calls (the revoke tests) passes its own. Uses
/// [_NoopReloadSeerrProvider] — see its own doc comment for why.
Future<ScrunchSyncOutcome> _run(
  WidgetTester tester, {
  required Map<String, dynamic> pluginResponse,
  int statusCode = 200,
  required String? profileId,
  RequestServiceRegistry? registry,
  ProfileRequestServiceRegistry? profileRegistry,
}) async {
  final db = (registry == null && profileRegistry == null) ? AppDatabase.forTesting(NativeDatabase.memory()) : null;
  final effectiveRegistry = registry ?? RequestServiceRegistry(db!);
  final effectiveProfileRegistry = profileRegistry ?? ProfileRequestServiceRegistry(db!);

  final contextKey = GlobalKey();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CommentsProvider()),
        Provider<RequestServiceRegistry>.value(value: effectiveRegistry),
        Provider<ProfileRequestServiceRegistry>.value(value: effectiveProfileRegistry),
        ChangeNotifierProvider<SeerrProvider>(
          create: (_) =>
              _NoopReloadSeerrProvider(registry: effectiveRegistry, profileRegistry: effectiveProfileRegistry),
        ),
      ],
      child: SizedBox(key: contextKey),
    ),
  );

  // NOTE: none of this file's fixtures populate real Seerr fields with a
  // real apiKey that would reach RequestServiceRegistry.upsert's
  // CredentialVault.protect() call — that call hangs forever under
  // testWidgets()'s FakeAsync zone (confirmed via a standalone repro; same
  // root-cause class BACKLOG-S1 found). The revoke tests below establish
  // their "already connected" precondition via direct registry calls
  // instead of routing through runScrunchSync's own connect branch, so
  // this call never exercises that path.
  final result = await runScrunchSync(
    contextKey.currentContext!,
    jellyfinClient: _fakeClient(),
    profileId: profileId,
    debugHttpClient: MockClient((request) async => http.Response(jsonEncode(pluginResponse), statusCode)),
  );
  await tester.pumpAndSettle();
  return result;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('runScrunchSync outcomes', () {
    testWidgets('not found when the server has no plugin (404)', (tester) async {
      final outcome = await _run(tester, pluginResponse: const {}, statusCode: 404, profileId: 'profile-1');
      expect(outcome, isA<ScrunchSyncNotFound>());
    });

    testWidgets('a refused sign-in or a server error is "couldn\'t reach", not "not found" (CON-02)', (tester) async {
      final signIn = await _run(tester, pluginResponse: const {}, statusCode: 401, profileId: 'profile-1');
      expect(signIn, isA<ScrunchSyncUnreachable>().having((o) => o.failure, 'failure', ScrunchSyncFailure.signIn));
      final server = await _run(tester, pluginResponse: const {}, statusCode: 500, profileId: 'profile-1');
      expect(
        server,
        isA<ScrunchSyncUnreachable>()
            .having((o) => o.failure, 'failure', ScrunchSyncFailure.server)
            .having((o) => o.status, 'status', 500),
      );
    });

    testWidgets('found nothing managed once every always-on field is overridden', (tester) async {
      // Media source badges, splash screen, Trakt/Simkl visibility,
      // auto-skip, content defaults, and comments/recommendations all
      // have no isNotEmpty signal to gate on (see ScrunchManagedField's
      // own doc) — they're "managed" the moment any sync succeeds at
      // all, unless overridden, so all seven have to be overridden too
      // for a genuinely empty managed set.
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.mediaSourceBadges,
        ScrunchManagedField.splashScreen,
        ScrunchManagedField.showTraktIntegration,
        ScrunchManagedField.showSimklIntegration,
        ScrunchManagedField.autoSkip,
        ScrunchManagedField.contentDefaults,
        ScrunchManagedField.commentsAndRecommendations,
      ]);
      final outcome = await _run(tester, pluginResponse: const {}, profileId: 'profile-1');
      expect(outcome, isA<ScrunchSyncFoundNothingManaged>());
      expect(SettingsService.instance.read(SettingsService.scrunchSyncPluginFoundForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')), isEmpty);
    });

    testWidgets('every always-on field is managed the moment any sync succeeds, even with nothing else configured', (
      tester,
    ) async {
      final outcome = await _run(tester, pluginResponse: const {}, profileId: 'profile-1');
      expect(outcome, isA<ScrunchSyncFoundManaging>());
      expect((outcome as ScrunchSyncFoundManaging).fields, {
        ScrunchManagedField.mediaSourceBadges,
        ScrunchManagedField.splashScreen,
        ScrunchManagedField.showTraktIntegration,
        ScrunchManagedField.showSimklIntegration,
        ScrunchManagedField.autoSkip,
        ScrunchManagedField.contentDefaults,
        ScrunchManagedField.commentsAndRecommendations,
      });
    });

    testWidgets('auto-skip values sync into the per-profile prefs', (tester) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {
          'AutoSkipIntro': true,
          'AutoSkipCredits': true,
          'ForceSkipMarkerFallback': true,
          'AutoSkipDelay': 10,
          'IntroPattern': 'custom-intro',
          'CreditsPattern': 'custom-credits',
        },
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.autoSkip));
      expect(SettingsService.instance.read(SettingsService.autoSkipIntroForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.autoSkipCreditsForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.forceSkipMarkerFallbackForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.autoSkipDelayForProfile('profile-1')), 10);
      expect(SettingsService.instance.read(SettingsService.introPatternForProfile('profile-1')), 'custom-intro');
      expect(SettingsService.instance.read(SettingsService.creditsPatternForProfile('profile-1')), 'custom-credits');
      // The global prefs are untouched — this is per-profile.
      expect(SettingsService.instance.read(SettingsService.autoSkipIntro), isFalse);
    });

    testWidgets('auto-skip override is respected, not overwritten by the plugin default', (tester) async {
      await SettingsService.instance.write(SettingsService.autoSkipIntroForProfile('profile-1'), true);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.autoSkip,
      ]);
      final outcome = await _run(tester, pluginResponse: const {'AutoSkipIntro': false}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.autoSkip)));
      expect(SettingsService.instance.read(SettingsService.autoSkipIntroForProfile('profile-1')), isTrue);
    });

    testWidgets('content defaults sync into the per-profile prefs', (tester) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {'LiveTvDefaultFavorites': true, 'HideSpoilers': true, 'EpisodeAction': 'details'},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.contentDefaults));
      expect(SettingsService.instance.read(SettingsService.liveTvDefaultFavoritesForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.hideSpoilersForProfile('profile-1')), isTrue);
      expect(
        SettingsService.instance.read(SettingsService.episodeActionForProfile('profile-1')),
        EpisodeAction.details,
      );
      // The global prefs are untouched — this is per-profile.
      expect(SettingsService.instance.read(SettingsService.hideSpoilers), isFalse);
    });

    testWidgets('Streaming Platforms region + picker sync into the per-profile prefs (AA2)', (tester) async {
      await _run(
        tester,
        pluginResponse: const {'DiscoveryWatchRegion': 'US', 'DiscoveryStreamingPlatforms': '8,337'},
        profileId: 'profile-1',
      );
      expect(SettingsService.instance.read(SettingsService.discoveryWatchRegionForProfile('profile-1')), 'US');
      expect(
        SettingsService.instance.read(SettingsService.discoveryStreamingPlatformsForProfile('profile-1')),
        '8,337',
      );
      expect(SettingsService.instance.read(SettingsService.discoveryWatchRegion), '');
    });

    testWidgets('content defaults override is respected, not overwritten by the plugin default', (tester) async {
      await SettingsService.instance.write(SettingsService.hideSpoilersForProfile('profile-1'), true);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.contentDefaults,
      ]);
      final outcome = await _run(tester, pluginResponse: const {'HideSpoilers': false}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.contentDefaults)));
      expect(SettingsService.instance.read(SettingsService.hideSpoilersForProfile('profile-1')), isTrue);
    });

    testWidgets('comments/recommendations visibility syncs into the per-profile prefs', (tester) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {
          'ShowTraktComments': true,
          'ShowTmdbComments': true,
          'ShowScrobComments': true,
          'ShowScrobRecommendations': true,
          'ShowScrobFriendsRatings': true,
        },
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.commentsAndRecommendations));
      expect(SettingsService.instance.read(SettingsService.showTraktCommentsForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.showTmdbCommentsForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.showScrobCommentsForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.showScrobRecommendationsForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.showScrobFriendsRatingsForProfile('profile-1')), isTrue);
      // The global prefs are untouched — this is per-profile.
      expect(SettingsService.instance.read(SettingsService.showTraktComments), isFalse);
    });

    testWidgets('comments/recommendations override is respected, not overwritten by the plugin default', (
      tester,
    ) async {
      await SettingsService.instance.write(SettingsService.showTraktCommentsForProfile('profile-1'), true);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.commentsAndRecommendations,
      ]);
      final outcome = await _run(tester, pluginResponse: const {'ShowTraktComments': false}, profileId: 'profile-1');
      expect(
        (outcome as ScrunchSyncFoundManaging).fields,
        isNot(contains(ScrunchManagedField.commentsAndRecommendations)),
      );
      expect(SettingsService.instance.read(SettingsService.showTraktCommentsForProfile('profile-1')), isTrue);
    });

    testWidgets('found managing writes values and records the managed set', (tester) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {'ScrobApiKey': 'key-123', 'TmdbViaProxy': true},
        profileId: 'profile-1',
      );
      expect(outcome, isA<ScrunchSyncFoundManaging>());
      final fields = (outcome as ScrunchSyncFoundManaging).fields;
      expect(fields, containsAll([ScrunchManagedField.scrobApiKey, ScrunchManagedField.tmdbApiKey]));
      // BACKLOG-Z2: scrob credentials are per-profile prefs now.
      expect(SettingsService.instance.read(SettingsService.scrobApiKeyForProfile('profile-1')), 'key-123');
      // TMDB goes through the plugin: no key on the device.
      expect(SettingsService.instance.read(SettingsService.tmdbApiKey), isEmpty);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        containsAll([ScrunchManagedField.scrobApiKey, ScrunchManagedField.tmdbApiKey]),
      );
    });

    testWidgets(
      'showSeerrRowsOnHome is never managed without a real Seerr connection, even if the plugin sends a value',
      (tester) async {
        // Real positive-path coverage (a genuine SeerrUserId present, so
        // canConnectSeerr is true) isn't safely testable here —
        // runScrunchSync's connect branch calls SeerrAutoConnectService,
        // which hangs under this file's FakeAsync harness (see the
        // "Seerr revocation" group's own doc above). This test only checks
        // the gate itself: SeerrShowTrending alone, with no base URL/API
        // key/user id, must not be enough to manage the field.
        final outcome = await _run(tester, pluginResponse: const {'SeerrShowTrending': false}, profileId: 'profile-1');
        expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.showSeerrRowsOnHome)));
      },
    );

    testWidgets('splash screen values sync from the plugin', (tester) async {
      await _run(
        tester,
        pluginResponse: const {'SplashScreenEnabled': false, 'SplashScreenDurationSeconds': 4},
        profileId: 'profile-1',
      );
      expect(SettingsService.instance.read(SettingsService.splashScreenEnabled), isFalse);
      expect(SettingsService.instance.read(SettingsService.splashScreenDurationSeconds), 4);
    });

    testWidgets('splash screen override is respected, not overwritten by the plugin default', (tester) async {
      await SettingsService.instance.write(SettingsService.splashScreenEnabled, true);
      await SettingsService.instance.write(SettingsService.splashScreenDurationSeconds, 1);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.splashScreen,
      ]);
      final outcome = await _run(
        tester,
        pluginResponse: const {'SplashScreenEnabled': false, 'SplashScreenDurationSeconds': 5},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.splashScreen)));
      expect(SettingsService.instance.read(SettingsService.splashScreenEnabled), isTrue);
      expect(SettingsService.instance.read(SettingsService.splashScreenDurationSeconds), 1);
    });

    testWidgets('main nav tab order syncs into the per-profile pref', (tester) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {'MainNavTabOrder': 'search,libraries,liveTv,discovery,downloads'},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.mainNavTabOrder));
      expect(SettingsService.instance.read(SettingsService.mainNavTabOrderForProfile('profile-1')), [
        NavigationTabId.search.name,
        NavigationTabId.libraries.name,
        NavigationTabId.liveTv.name,
        NavigationTabId.discovery.name,
        NavigationTabId.downloads.name,
        // An older plugin order has no Social; the app appends it.
        NavigationTabId.social.name,
      ]);
      // The global pref is untouched — this is per-profile.
      expect(
        SettingsService.instance.read(SettingsService.mainNavTabOrder),
        reorderableNavigationTabIds.map((t) => t.name).toList(),
      );
    });

    testWidgets('main nav tab order override is respected, not overwritten by the plugin default', (tester) async {
      await SettingsService.instance.write(SettingsService.mainNavTabOrderForProfile('profile-1'), [
        NavigationTabId.downloads.name,
        NavigationTabId.search.name,
      ]);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.mainNavTabOrder,
      ]);
      final outcome = await _run(
        tester,
        pluginResponse: const {'MainNavTabOrder': 'search,libraries,liveTv,discovery,downloads'},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.mainNavTabOrder)));
      expect(SettingsService.instance.read(SettingsService.mainNavTabOrderForProfile('profile-1')), [
        NavigationTabId.downloads.name,
        NavigationTabId.search.name,
      ]);
    });

    testWidgets('Trakt/Simkl visibility sync into their per-profile prefs', (tester) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {'ShowTraktIntegration': false, 'ShowSimklIntegration': false},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.showTraktIntegration));
      expect((outcome).fields, contains(ScrunchManagedField.showSimklIntegration));
      expect(SettingsService.instance.read(SettingsService.showTraktIntegrationForProfile('profile-1')), isFalse);
      expect(SettingsService.instance.read(SettingsService.showSimklIntegrationForProfile('profile-1')), isFalse);
      // The global prefs are untouched — this is per-profile.
      expect(SettingsService.instance.read(SettingsService.showTraktIntegration), isTrue);
      expect(SettingsService.instance.read(SettingsService.showSimklIntegration), isTrue);
    });

    testWidgets('Trakt visibility override is respected, not overwritten by the plugin default', (tester) async {
      await SettingsService.instance.write(SettingsService.showTraktIntegrationForProfile('profile-1'), false);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.showTraktIntegration,
      ]);
      final outcome = await _run(tester, pluginResponse: const {'ShowTraktIntegration': true}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.showTraktIntegration)));
      expect(SettingsService.instance.read(SettingsService.showTraktIntegrationForProfile('profile-1')), isFalse);
    });

    testWidgets('Locked by admin: a manual override is ignored, not cleared (Feature 42 / AA29)', (tester) async {
      await SettingsService.instance.write(SettingsService.showTraktIntegrationForProfile('profile-1'), false);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.showTraktIntegration,
      ]);
      final outcome = await _run(
        tester,
        pluginResponse: const {'ShowTraktIntegration': true, 'LockedByAdmin': true},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.showTraktIntegration));
      expect(SettingsService.instance.read(SettingsService.showTraktIntegrationForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.scrunchLockedByAdminForProfile('profile-1')), isTrue);
      // Kept for when the admin unlocks.
      expect(SettingsService.instance.read(SettingsService.scrunchFieldOverridesForProfile('profile-1')), [
        ScrunchManagedField.showTraktIntegration,
      ]);

      // Unlocked again: the override is back in charge.
      await SettingsService.instance.write(SettingsService.showTraktIntegrationForProfile('profile-1'), false);
      final unlocked = await _run(tester, pluginResponse: const {'ShowTraktIntegration': true}, profileId: 'profile-1');
      expect((unlocked as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.showTraktIntegration)));
      expect(SettingsService.instance.read(SettingsService.showTraktIntegrationForProfile('profile-1')), isFalse);
      expect(SettingsService.instance.read(SettingsService.scrunchLockedByAdminForProfile('profile-1')), isFalse);
    });

    testWidgets('a managed default tracker is chosen, with Discovery in its scope (Feature 42 / AA34)', (tester) async {
      final outcome = await _run(tester, pluginResponse: const {'DefaultTracker': 'trakt'}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.defaultTracker));
      expect(DefaultTracker.chosen('profile-1'), TrackerService.trakt);
      expect(
        SettingsService.instance.read(TrackerSettings.watchScopePref(TrackerService.trakt, profileId: 'profile-1')),
        isIn([WatchStateScope.discovery, WatchStateScope.both]),
      );

      // Empty = the user chooses: nothing managed, their pick kept.
      final unmanaged = await _run(tester, pluginResponse: const {'DefaultTracker': ''}, profileId: 'profile-1');
      expect(
        unmanaged,
        isNot(
          isA<ScrunchSyncFoundManaging>().having(
            (o) => o.fields,
            'fields',
            contains(ScrunchManagedField.defaultTracker),
          ),
        ),
      );
      expect(DefaultTracker.chosen('profile-1'), TrackerService.trakt);
    });

    testWidgets('a managed titles-per-row value is written per profile; 0 leaves it to the user (AA39)', (
      tester,
    ) async {
      final outcome = await _run(tester, pluginResponse: const {'RowItemLimit': 20}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.rowItemLimit));
      expect(SettingsService.instance.read(SettingsService.rowItemLimitForProfile('profile-1')), 20);

      final unmanaged = await _run(tester, pluginResponse: const {'RowItemLimit': 0}, profileId: 'profile-1');
      expect(
        unmanaged,
        isNot(
          isA<ScrunchSyncFoundManaging>().having((o) => o.fields, 'fields', contains(ScrunchManagedField.rowItemLimit)),
        ),
      );
      expect(SettingsService.instance.read(SettingsService.rowItemLimitForProfile('profile-1')), 20);
    });

    testWidgets('a managed navigation style is written per profile; empty leaves it to the user (AA53)', (
      tester,
    ) async {
      final outcome = await _run(tester, pluginResponse: const {'NavigationStyle': 'solid'}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.navigationStyle));
      expect(
        SettingsService.instance.read(SettingsService.navigationStyleForProfile('profile-1')),
        NavigationStyle.solid,
      );

      final unmanaged = await _run(tester, pluginResponse: const {'NavigationStyle': ''}, profileId: 'profile-1');
      expect(
        unmanaged,
        isNot(
          isA<ScrunchSyncFoundManaging>().having(
            (o) => o.fields,
            'fields',
            contains(ScrunchManagedField.navigationStyle),
          ),
        ),
      );
      expect(
        SettingsService.instance.read(SettingsService.navigationStyleForProfile('profile-1')),
        NavigationStyle.solid,
      );
    });

    testWidgets('the empty Search page is written per profile; off clears recent searches; empty leaves it (AB30)', (
      tester,
    ) async {
      final settings = SettingsService.instance;
      final rows = SettingsService.emptySearchRowsForProfile('profile-1');
      final keep = SettingsService.keepRecentSearchesForProfile('profile-1');
      final recent = SettingsService.recentSearchesForProfile('profile-1');
      await settings.write(recent, ['dune']);

      await _run(tester, pluginResponse: const {'SearchRows': '', 'RecentSearches': ''}, profileId: 'profile-1');
      expect(settings.read(rows), EmptySearchRows.both);
      expect(settings.read(keep), isTrue);
      expect(settings.read(recent), ['dune']);

      final outcome = await _run(
        tester,
        pluginResponse: const {'SearchRows': 'library', 'RecentSearches': 'off'},
        profileId: 'profile-1',
      );
      expect(
        (outcome as ScrunchSyncFoundManaging).fields,
        containsAll([ScrunchManagedField.searchRows, ScrunchManagedField.recentSearches]),
      );
      expect(settings.read(rows), EmptySearchRows.library);
      expect(settings.read(keep), isFalse);
      expect(settings.read(recent), isEmpty);
    });

    testWidgets('a managed Companion Remote switch is written per profile; empty leaves it to the user (AA61)', (
      tester,
    ) async {
      // On by default again (Send to, Feature 57); the plugin can turn it off.
      expect(SettingsService.instance.read(SettingsService.showCompanionRemoteForProfile('profile-1')), isTrue);
      final outcome = await _run(tester, pluginResponse: const {'ShowCompanionRemote': 'off'}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.showCompanionRemote));
      expect(SettingsService.instance.read(SettingsService.showCompanionRemoteForProfile('profile-1')), isFalse);

      final unmanaged = await _run(tester, pluginResponse: const {'ShowCompanionRemote': ''}, profileId: 'profile-1');
      expect(
        unmanaged,
        isNot(
          isA<ScrunchSyncFoundManaging>().having(
            (o) => o.fields,
            'fields',
            contains(ScrunchManagedField.showCompanionRemote),
          ),
        ),
      );
      expect(SettingsService.instance.read(SettingsService.showCompanionRemoteForProfile('profile-1')), isFalse);
      expect(SettingsService.instance.read(SettingsService.showCompanionRemote), isTrue);
    });

    testWidgets('the receiving switch is managed per profile by the plugin; empty leaves it to the user (Feature 57)', (
      tester,
    ) async {
      final outcome = await _run(tester, pluginResponse: const {'CompanionRemoteHost': 'off'}, profileId: 'profile-1');
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.companionRemoteHost));
      expect(
        SettingsService.instance.read(SettingsService.enableCompanionRemoteServerForProfile('profile-1')),
        isFalse,
      );

      final unmanaged = await _run(tester, pluginResponse: const {'CompanionRemoteHost': ''}, profileId: 'profile-1');
      expect(
        unmanaged,
        isNot(
          isA<ScrunchSyncFoundManaging>().having(
            (o) => o.fields,
            'fields',
            contains(ScrunchManagedField.companionRemoteHost),
          ),
        ),
      );
      // Another profile's receiving switch is its own.
      expect(
        SettingsService.instance.read(SettingsService.enableCompanionRemoteServerForProfile('profile-2')),
        SettingsService.instance.read(SettingsService.enableCompanionRemoteServer),
      );
    });

    testWidgets('the TV clock on/off and 12/24-hour come from the plugin; empty leaves them to the user (AA62)', (
      tester,
    ) async {
      final outcome = await _run(
        tester,
        pluginResponse: const {'ClockEnabled': 'off', 'ClockFormat': '12'},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.clock));
      expect(SettingsService.instance.read(SettingsService.clockEnabled), isFalse);
      expect(SettingsService.instance.read(SettingsService.clockUse24Hour), isFalse);

      final unmanaged = await _run(
        tester,
        pluginResponse: const {'ClockEnabled': '', 'ClockFormat': ''},
        profileId: 'profile-1',
      );
      expect(
        unmanaged,
        isNot(isA<ScrunchSyncFoundManaging>().having((o) => o.fields, 'fields', contains(ScrunchManagedField.clock))),
      );
      expect(SettingsService.instance.read(SettingsService.clockEnabled), isFalse);
    });

    testWidgets('the library refresh permission syncs per profile (Feature 42 / AA18)', (tester) async {
      await _run(tester, pluginResponse: const {'AllowLibraryRefresh': true}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.allowLibraryRefreshForProfile('profile-1')), isTrue);
      await _run(tester, pluginResponse: const {'ScrobApiKey': 'k'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.allowLibraryRefreshForProfile('profile-1')), isFalse);
    });

    testWidgets('permissions still sync when the person has Content switched to manual', (tester) async {
      await _run(
        tester,
        pluginResponse: const {'AllowLibraryRefresh': true, 'AllowFixVersion': true, 'ProfileManagement': 'all'},
        profileId: 'profile-1',
      );
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.contentDefaults,
      ]);
      await _run(tester, pluginResponse: const {'ProfileManagement': 'none'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.allowLibraryRefreshForProfile('profile-1')), isFalse);
      expect(SettingsService.instance.read(SettingsService.allowFixVersionForProfile('profile-1')), isFalse);
      expect(SettingsService.instance.read(SettingsService.profileManagementForProfile('profile-1')), 'none');
    });

    testWidgets(
      'home row order/hidden rows sync into the per-profile prefs, composed with the connection\'s serverId',
      (tester) async {
        final outcome = await _run(
          tester,
          pluginResponse: const {
            'HomeRowOrder': 'continue_watching,library-1,library-2',
            'HomeHiddenRows': 'library-3',
          },
          profileId: 'profile-1',
        );
        expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.homeRowOrder));
        // continue_watching is the fixed sentinel (never prefixed); the two
        // bare native-hub ids get composed into the real MediaHub.homeRowId
        // shape ('<serverId>:<rawId>') using the fake client's own
        // serverMachineId ('machine-1') — the plugin itself never sees or
        // supplies this prefix.
        expect(SettingsService.instance.read(SettingsService.homeRowOrderForProfile('profile-1')), [
          'continue_watching',
          'machine-1:library-1',
          'machine-1:library-2',
        ]);
        expect(SettingsService.instance.read(SettingsService.homeHiddenRowsForProfile('profile-1')), [
          'machine-1:library-3',
        ]);
      },
    );

    testWidgets(
      'Seerr/scrob, seasonal and tagged-rows ids sync as Home knows them, not server-prefixed (user, 2026-10-16)',
      (tester) async {
        await _run(
          tester,
          pluginResponse: const {
            'HomeRowOrder':
                'continue_watching,seasonal_library_halloween,seasonal_request_halloween,taggedRows,library-1,seerrTrendingMovies,scrobRecommendations',
            'HomeHiddenRows': 'seerrMyRequests',
          },
          profileId: 'profile-1',
        );
        expect(SettingsService.instance.read(SettingsService.homeRowOrderForProfile('profile-1')), [
          'continue_watching',
          ':seasonal_library_halloween',
          'seasonal_request_halloween',
          'taggedRows',
          'machine-1:library-1',
          'seerrTrendingMovies',
          'scrobRecommendations',
        ]);
        expect(SettingsService.instance.read(SettingsService.homeHiddenRowsForProfile('profile-1')), [
          'seerrMyRequests',
        ]);
      },
    );

    testWidgets('home row order override is respected, not overwritten by the plugin default', (tester) async {
      await SettingsService.instance.write(SettingsService.homeRowOrderForProfile('profile-1'), ['my-own-order']);
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.homeRowOrder,
      ]);
      final outcome = await _run(
        tester,
        pluginResponse: const {'HomeRowOrder': 'continue_watching,library-1'},
        profileId: 'profile-1',
      );
      expect((outcome as ScrunchSyncFoundManaging).fields, isNot(contains(ScrunchManagedField.homeRowOrder)));
      expect(SettingsService.instance.read(SettingsService.homeRowOrderForProfile('profile-1')), ['my-own-order']);
    });

    testWidgets('managed set is replaced, not merged, across syncs', (tester) async {
      await _run(
        tester,
        pluginResponse: const {'ScrobApiKey': 'key-123', 'TmdbViaProxy': true},
        profileId: 'profile-1',
      );
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        containsAll([ScrunchManagedField.scrobApiKey, ScrunchManagedField.tmdbApiKey]),
      );

      // A later sync where the admin has cleared the TMDB key server-side.
      await _run(tester, pluginResponse: const {'ScrobApiKey': 'key-123'}, profileId: 'profile-1');
      final managed = SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1'));
      expect(managed, contains(ScrunchManagedField.scrobApiKey));
      expect(managed, isNot(contains(ScrunchManagedField.tmdbApiKey)));
    });
  });

  // 2026-10-12 (plugin v1.37+): Pre-release channel access is the plugin's
  // per-user allow list; the channel itself is device-wide.
  group('runScrunchSync pre-release access', () {
    testWidgets('a non-allowed profile drops a device on Pre-release to Beta', (tester) async {
      await SettingsService.instance.write(SettingsService.updateChannel, UpdateChannel.prerelease);
      await _run(tester, pluginResponse: const {'AllowPrereleaseUpdates': false}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.allowPrereleaseUpdatesForProfile('profile-1')), isFalse);
      expect(SettingsService.instance.read(SettingsService.updateChannel), UpdateChannel.beta);
    });

    testWidgets('an allowed profile keeps Pre-release', (tester) async {
      await SettingsService.instance.write(SettingsService.updateChannel, UpdateChannel.prerelease);
      await _run(tester, pluginResponse: const {'AllowPrereleaseUpdates': true}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.allowPrereleaseUpdatesForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.updateChannel), UpdateChannel.prerelease);
    });

    testWidgets('an older plugin that omits the key leaves everyone unrestricted', (tester) async {
      await SettingsService.instance.write(SettingsService.updateChannel, UpdateChannel.prerelease);
      await _run(tester, pluginResponse: const {}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.allowPrereleaseUpdatesForProfile('profile-1')), isTrue);
      expect(SettingsService.instance.read(SettingsService.updateChannel), UpdateChannel.prerelease);
    });

    testWidgets('Beta and Stable are never touched', (tester) async {
      await SettingsService.instance.write(SettingsService.updateChannel, UpdateChannel.beta);
      await _run(tester, pluginResponse: const {'AllowPrereleaseUpdates': false}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.updateChannel), UpdateChannel.beta);
    });
  });

  group('Jellyfin pictures for Scrob (plugin v1.66)', () {
    ScrobPictureMode mode() => SettingsService.instance.read(SettingsService.scrobPictureModeForProfile('profile-1'));

    testWidgets('a mode from the plugin is written per profile and managed', (tester) async {
      await _run(tester, pluginResponse: const {'JellyfinPicturesForScrob': 'missing'}, profileId: 'profile-1');
      expect(mode(), ScrobPictureMode.missing);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        contains(ScrunchManagedField.jellyfinPicturesForScrob),
      );

      await _run(tester, pluginResponse: const {'JellyfinPicturesForScrob': 'off'}, profileId: 'profile-1');
      expect(mode(), ScrobPictureMode.off);
    });

    testWidgets('"let each person choose" (empty) leaves it to the person, Always by default', (tester) async {
      await _run(tester, pluginResponse: const {'JellyfinPicturesForScrob': ''}, profileId: 'profile-1');
      expect(mode(), ScrobPictureMode.always);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        isNot(contains(ScrunchManagedField.jellyfinPicturesForScrob)),
      );
    });
  });

  group('Keep navigation on content pages (plugin v1.69)', () {
    tearDown(() => TvDetectionService.debugSetTVOverride(null));

    testWidgets("this kind of device's value is written for the profile and managed", (tester) async {
      TvDetectionService.debugSetTVOverride(true);
      await _run(
        tester,
        pluginResponse: const {'KeepNavTv': 'off', 'KeepNavMobile': 'on', 'KeepNavDesktop': 'on'},
        profileId: 'profile-1',
      );
      expect(SettingsService.instance.read(ContentPagesInTab.prefFor('profile-1')), isFalse);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        contains(ScrunchManagedField.keepNavOnContentPages),
      );
    });

    testWidgets('empty for this kind of device leaves it to the person (on by default)', (tester) async {
      TvDetectionService.debugSetTVOverride(true);
      await _run(tester, pluginResponse: const {'KeepNavMobile': 'off'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(ContentPagesInTab.prefFor('profile-1')), isTrue);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        isNot(contains(ScrunchManagedField.keepNavOnContentPages)),
      );
    });
  });

  group('Focus Glow (plugin v1.68)', () {
    testWidgets('on and off set the switch and manage it', (tester) async {
      await _run(tester, pluginResponse: const {'FocusGlow': 'off'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.focusGlow), isFalse);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        contains(ScrunchManagedField.focusGlow),
      );

      await _run(tester, pluginResponse: const {'FocusGlow': 'on'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.focusGlow), isTrue);
    });

    testWidgets('"let each person choose" (empty) leaves the switch to the person', (tester) async {
      await SettingsService.instance.write(SettingsService.focusGlow, false);
      await _run(tester, pluginResponse: const {'FocusGlow': ''}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.focusGlow), isFalse);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        isNot(contains(ScrunchManagedField.focusGlow)),
      );
    });
  });

  group('Focus pop-out (plugin v1.67)', () {
    testWidgets('a size turns pop-out on at that size; off turns it off; both managed', (tester) async {
      await _run(tester, pluginResponse: const {'FocusPopOut': 'large'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.focusPopOut), isTrue);
      expect(SettingsService.instance.read(SettingsService.focusPopOutSize), FocusPopOutSize.large);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        contains(ScrunchManagedField.focusPopOut),
      );

      await _run(tester, pluginResponse: const {'FocusPopOut': 'off'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.focusPopOut), isFalse);
    });

    testWidgets('"let each person choose" (empty) leaves it to the person: on, Small', (tester) async {
      await _run(tester, pluginResponse: const {'FocusPopOut': ''}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.focusPopOut), isTrue);
      expect(SettingsService.instance.read(SettingsService.focusPopOutSize), FocusPopOutSize.small);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        isNot(contains(ScrunchManagedField.focusPopOut)),
      );
    });
  });

  group('hide-watched scope and Not interested everywhere (BACKLOG-AA28)', () {
    testWidgets('a v1.40 plugin writes the per-profile scope and option', (tester) async {
      await _run(
        tester,
        pluginResponse: const {
          'HideWatchedScope': 'discovery',
          'HideWatchedContent': true,
          'HideNotInterestedEverywhere': true,
        },
        profileId: 'profile-1',
      );
      expect(SettingsService.instance.read(hideWatchedScopePref('profile-1')), WatchStateScope.discovery);
      expect(SettingsService.instance.read(hideNotInterestedEverywherePref('profile-1')), isTrue);
      expect(SettingsService.instance.read(hideWatchedScopePref('profile-2')), WatchStateScope.off);
    });

    testWidgets("an older plugin's on/off maps to Both / Off", (tester) async {
      await _run(tester, pluginResponse: const {'HideWatchedContent': true}, profileId: 'profile-1');
      expect(SettingsService.instance.read(hideWatchedScopePref('profile-1')), WatchStateScope.both);
      expect(SettingsService.instance.read(hideNotInterestedEverywherePref('profile-1')), isFalse);

      await _run(tester, pluginResponse: const {'HideWatchedContent': false}, profileId: 'profile-1');
      expect(SettingsService.instance.read(hideWatchedScopePref('profile-1')), WatchStateScope.off);
    });
  });

  group('seasonal content (Feature 48)', () {
    testWidgets('a v1.41 plugin writes the switches and season list, and manages them', (tester) async {
      await _run(
        tester,
        pluginResponse: const {
          'SeasonalRows': false,
          'SeasonalRequestRows': false,
          'SeasonalEffects': true,
          'Seasons': [
            {'Season': 'christmas', 'StartMonth': 11, 'StartDay': 20, 'EndMonth': 12, 'EndDay': 26},
          ],
        },
        profileId: 'profile-1',
      );
      expect(SettingsService.instance.read(seasonalRowsPref('profile-1')), isFalse);
      expect(SettingsService.instance.read(seasonalRequestRowsPref('profile-1')), isFalse);
      expect(SettingsService.instance.read(seasonalEffectsPref('profile-1')), isTrue);
      expect(decodeSeasonWindows(SettingsService.instance.read(seasonWindowsPref('profile-1'))), const [
        SeasonWindow(Season.christmas, startMonth: 11, startDay: 20, endMonth: 12, endDay: 26),
      ]);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        contains(ScrunchManagedField.seasonal),
      );
    });

    testWidgets('an older plugin leaves the app\'s own seasonal settings alone', (tester) async {
      await SettingsService.instance.write(seasonalRowsPref('profile-1'), false);
      await _run(tester, pluginResponse: const {'HideWatchedContent': true}, profileId: 'profile-1');
      expect(SettingsService.instance.read(seasonalRowsPref('profile-1')), isFalse);
      expect(
        SettingsService.instance.read(SettingsService.scrunchManagedFieldsForProfile('profile-1')),
        isNot(contains(ScrunchManagedField.seasonal)),
      );
    });
  });

  group('runScrunchSync tracker capabilities (Feature 41)', () {
    testWidgets('a listed tracker is written and managed; unlisted ones are left alone', (tester) async {
      await SettingsService.instance.write(
        TrackerSettings.capabilityPref(TrackerService.simkl, TrackerCapability.rate, profileId: 'profile-1'),
        false,
      );
      final outcome = await _run(
        tester,
        pluginResponse: const {
          'TrackerCapabilities': [
            {
              'Service': 'scrob',
              'Scrobble': true,
              'WatchScope': 'discovery',
              'Rate': true,
              'ReadComments': true,
              'WriteComments': false,
            },
            {'Service': 'floppy', 'WatchScope': 'both'},
          ],
        },
        profileId: 'profile-1',
      );

      final svc = SettingsService.instance;
      expect(
        svc.read(TrackerSettings.watchScopePref(TrackerService.scrob, profileId: 'profile-1')),
        WatchStateScope.discovery,
      );
      expect(
        svc.read(
          TrackerSettings.capabilityPref(TrackerService.scrob, TrackerCapability.scrobble, profileId: 'profile-1'),
        ),
        isTrue,
      );
      expect(
        svc.read(
          TrackerSettings.capabilityPref(TrackerService.scrob, TrackerCapability.writeComments, profileId: 'profile-1'),
        ),
        isFalse,
      );
      // Read comments for scrob is the Comments section's own pref.
      expect(svc.read(SettingsService.showScrobCommentsForProfile('profile-1')), isTrue);
      expect(
        svc.read(TrackerSettings.capabilityPref(TrackerService.simkl, TrackerCapability.rate, profileId: 'profile-1')),
        isFalse,
      );
      final fields = (outcome as ScrunchSyncFoundManaging).fields;
      expect(fields, contains(ScrunchManagedField.trackerCapabilities(TrackerService.scrob)));
      expect(fields, isNot(contains(ScrunchManagedField.trackerCapabilities(TrackerService.simkl))));
    });

    testWidgets('an overridden tracker keeps the user\'s own values', (tester) async {
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.trackerCapabilities(TrackerService.scrob),
      ]);
      await _run(
        tester,
        pluginResponse: const {
          'TrackerCapabilities': [
            {'Service': 'scrob', 'WatchScope': 'both'},
          ],
        },
        profileId: 'profile-1',
      );
      expect(
        SettingsService.instance.read(TrackerSettings.watchScopePref(TrackerService.scrob, profileId: 'profile-1')),
        WatchStateScope.off,
      );
    });
  });

  group('runScrunchSync field overrides', () {
    testWidgets('an overridden field is skipped on write and excluded from the managed set', (tester) async {
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.scrobApiKey,
      ]);
      // BACKLOG-Z2: scrob credentials are per-profile prefs now.
      await SettingsService.instance.write(SettingsService.scrobApiKeyForProfile('profile-1'), 'manually-set-value');

      final outcome = await _run(
        tester,
        pluginResponse: const {'ScrobApiKey': 'plugin-value', 'TmdbViaProxy': true},
        profileId: 'profile-1',
      );

      // The overridden field's value is untouched...
      expect(SettingsService.instance.read(SettingsService.scrobApiKeyForProfile('profile-1')), 'manually-set-value');
      // ...and excluded from the managed set, even though the plugin supplied it.
      final fields = (outcome as ScrunchSyncFoundManaging).fields;
      expect(fields, isNot(contains(ScrunchManagedField.scrobApiKey)));
      expect(fields, contains(ScrunchManagedField.tmdbApiKey));
    });

    testWidgets('turning the override back off lets the next sync refresh the value', (tester) async {
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.scrobApiKey,
      ]);
      await _run(tester, pluginResponse: const {'ScrobApiKey': 'plugin-value'}, profileId: 'profile-1');
      expect(SettingsService.instance.read(SettingsService.scrobApiKeyForProfile('profile-1')), isNot('plugin-value'));

      await SettingsService.instance.write(
        SettingsService.scrunchFieldOverridesForProfile('profile-1'),
        const <String>[],
      );
      final outcome = await _run(tester, pluginResponse: const {'ScrobApiKey': 'plugin-value'}, profileId: 'profile-1');

      expect(SettingsService.instance.read(SettingsService.scrobApiKeyForProfile('profile-1')), 'plugin-value');
      expect((outcome as ScrunchSyncFoundManaging).fields, contains(ScrunchManagedField.scrobApiKey));
    });
  });

  group('runScrunchSync with no active profile', () {
    testWidgets('writes global values but skips managed/override bookkeeping', (tester) async {
      final outcome = await _run(tester, pluginResponse: const {'ScrobApiKey': 'key-123'}, profileId: null);
      expect(outcome, isA<ScrunchSyncFoundManaging>());
      expect(SettingsService.instance.read(SettingsService.scrobApiKey), 'key-123');
    });
  });

  group('runScrunchSync Seerr revocation (2026-09-14 bug report)', () {
    // Seerr removed from a profile in the plugin and refreshed, yet that
    // profile could still browse Discovery — a prior sync's
    // ProfileRequestServiceConnection row was never cleaned up once the
    // plugin stopped supplying a SeerrUserId for a profile.
    //
    // Each test's "already connected" precondition is set up via direct
    // registry calls rather than a real _run() through runScrunchSync's
    // own connect branch — RequestServiceRegistry.upsert (with a non-null
    // apiKey) calls CredentialVault.protect(), which hangs forever under
    // testWidgets()'s FakeAsync zone (confirmed via a standalone repro;
    // same root-cause class BACKLOG-S1 found for
    // StorageService.getInstance() — no per-call caching to route around
    // it the way that fix had, since AesGcm.encrypt needs a fresh random
    // nonce every call). The revoke path itself never touches
    // CredentialVault (just profileRegistry.get/remove), so only the
    // *setup* needs to avoid a real upsert with a real apiKey.
    Future<RequestServiceConnection> seedConnectedProfile(
      RequestServiceRegistry registry,
      ProfileRequestServiceRegistry profileRegistry,
      String profileId,
    ) async {
      final connection = RequestServiceConnection(
        id: 'seerr-conn-1',
        kind: RequestServiceKind.seerr,
        displayName: 'Test Seerr',
        baseUrl: 'https://seerr.example.invalid',
        // No apiKey — CredentialVault.protect() is only called when
        // non-null (see RequestServiceRegistry.upsert), and this test's
        // assertions never depend on it being set.
        isDefault: true,
        createdAt: DateTime(2026),
      );
      await registry.upsert(connection);
      await profileRegistry.upsert(
        ProfileRequestServiceConnection(
          profileId: profileId,
          requestServiceConnectionId: connection.id,
          seerrUserId: 7,
        ),
      );
      return connection;
    }

    testWidgets("revokes a profile's existing Seerr connection once the plugin stops supplying it", (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);
      final connection = await seedConnectedProfile(registry, profileRegistry, 'profile-1');
      expect(await profileRegistry.get('profile-1', connection.id), isNotNull);

      // The admin removed this profile's mapping in the plugin — no Seerr
      // fields in the response at all now.
      await _run(
        tester,
        pluginResponse: const {},
        profileId: 'profile-1',
        registry: registry,
        profileRegistry: profileRegistry,
      );

      expect(await profileRegistry.get('profile-1', connection.id), isNull);
    });

    testWidgets('does not revoke when the seerrConnection field is overridden', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);
      final connection = await seedConnectedProfile(registry, profileRegistry, 'profile-1');
      expect(await profileRegistry.get('profile-1', connection.id), isNotNull);

      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.seerrConnection,
      ]);
      await _run(
        tester,
        pluginResponse: const {},
        profileId: 'profile-1',
        registry: registry,
        profileRegistry: profileRegistry,
      );

      // Overriding this field means the plugin no longer controls it for
      // this profile at all — connecting or revoking.
      expect(await profileRegistry.get('profile-1', connection.id), isNotNull);
    });

    testWidgets('is a no-op when the profile was never connected to Seerr', (tester) async {
      final outcome = await _run(tester, pluginResponse: const {}, profileId: 'profile-1');
      // No exception thrown reaching for a nonexistent connection/base row.
      expect(outcome, isA<ScrunchSyncOutcome>());
    });
  });

  group('runScrunchSync Seerr through the plugin proxy (V1 security)', () {
    testWidgets('connects through the Jellyfin server and stores no Seerr key', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);

      await _run(
        tester,
        pluginResponse: const {
          'SeerrViaProxy': true,
          'SeerrUserId': 7,
          'SeerrBaseUrl': 'https://seerr.example.invalid',
        },
        profileId: 'profile-1',
        registry: registry,
        profileRegistry: profileRegistry,
      );

      final connections = await registry.list();
      expect(connections, hasLength(1));
      expect(connections.single.apiKey, isNull);
      expect(connections.single.linkedConnectionId, 'server-1');
      expect(connections.single.baseUrl, 'http://jellyfin.example.com/ScrunchSync/v1/seerr');
      expect((await profileRegistry.get('profile-1', connections.single.id))?.seerrUserId, 7);
    });

    testWidgets('an older plugin that still sends a Seerr key, but no proxy flag, does not connect', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final registry = RequestServiceRegistry(db);
      final profileRegistry = ProfileRequestServiceRegistry(db);

      await _run(
        tester,
        pluginResponse: const {
          'SeerrApiKey': 'admin-key',
          'SeerrUserId': 7,
          'SeerrBaseUrl': 'https://seerr.example.invalid',
        },
        profileId: 'profile-1',
        registry: registry,
        profileRegistry: profileRegistry,
      );

      expect(await registry.list(), isEmpty);
    });
  });

  group('runScrunchSync TMDB and Forgejo through the plugin proxy (V1 security)', () {
    setUp(() => PluginServicesRoute.instance.resetForTesting());
    tearDown(() => PluginServicesRoute.instance.resetForTesting());

    testWidgets('clears keys an older plugin left on the device and routes through the Jellyfin server', (
      tester,
    ) async {
      await SettingsService.instance.write(SettingsService.tmdbApiKey, 'old-tmdb-key');
      await SettingsService.instance.write(SettingsService.forgejoUpdateToken, 'old-protected-token');

      final outcome = await _run(
        tester,
        pluginResponse: const {
          'TmdbViaProxy': true,
          'TmdbImagesViaProxy': true,
          'ForgejoViaProxy': true,
          'ForgejoBaseUrl': 'https://git.example.invalid',
        },
        profileId: 'profile-1',
      );

      expect(SettingsService.instance.read(SettingsService.tmdbApiKey), isEmpty);
      expect(SettingsService.instance.read(SettingsService.forgejoUpdateToken), isEmpty);
      final fields = (outcome as ScrunchSyncFoundManaging).fields;
      expect(fields, containsAll([ScrunchManagedField.tmdbApiKey, ScrunchManagedField.forgejoApiKey]));

      final route = PluginServicesRoute.instance;
      expect(route.tmdb, isTrue);
      expect(route.tmdbImages, isTrue);
      expect(route.forgejo, isTrue);
      expect(route.tmdbApiBase, 'http://jellyfin.example.com/ScrunchSync/v1/tmdb/3');
      expect(route.forgejoBase, 'http://jellyfin.example.com/ScrunchSync/v1/forgejo');
      expect(route.headers['X-Emby-Token'], isNotEmpty);
    });

    testWidgets('a TMDB key typed in by hand (an override) is kept and used directly', (tester) async {
      await SettingsService.instance.write(SettingsService.scrunchFieldOverridesForProfile('profile-1'), [
        ScrunchManagedField.tmdbApiKey,
      ]);
      await SettingsService.instance.write(SettingsService.tmdbApiKey, 'my-own-key');

      await _run(tester, pluginResponse: const {'TmdbViaProxy': true}, profileId: 'profile-1');

      expect(SettingsService.instance.read(SettingsService.tmdbApiKey), 'my-own-key');
      expect(PluginServicesRoute.instance.tmdb, isFalse);
    });

    testWidgets('an older plugin that still sends the keys, but no proxy flags, stores neither', (tester) async {
      await _run(
        tester,
        pluginResponse: const {'TmdbApiKey': 'server-tmdb-key', 'ForgejoApiKey': 'server-pat'},
        profileId: 'profile-1',
      );

      expect(SettingsService.instance.read(SettingsService.tmdbApiKey), isEmpty);
      expect(SettingsService.instance.read(SettingsService.forgejoUpdateToken), isEmpty);
      expect(PluginServicesRoute.instance.tmdb, isFalse);
      expect(PluginServicesRoute.instance.forgejo, isFalse);
    });
  });
}
