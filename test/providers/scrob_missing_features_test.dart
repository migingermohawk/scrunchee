import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/request_service_connection.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/profile_request_service_connection.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/scrob_profile_provider.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';
import 'package:scrunchee/providers/scrob_recommendations_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/scrob/scrob_capabilities.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/scrob_missing_features_notice.dart';

import '../test_helpers/prefs.dart';

const _url = 'http://scrob.example.invalid';
const _notFound = '{"detail":"Not Found"}';
const _notAuthenticated = '{"detail":"Not authenticated"}';

Future<SeerrProvider> _configuredSeerr({required String profileId}) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final registry = RequestServiceRegistry(db);
  final profileRegistry = ProfileRequestServiceRegistry(db);
  await registry.upsert(
    RequestServiceConnection(
      id: 'conn-1',
      kind: RequestServiceKind.seerr,
      displayName: 'Test Seerr',
      baseUrl: 'http://seerr.example.invalid',
      apiKey: 'admin-key',
      isDefault: true,
      createdAt: DateTime.now(),
    ),
  );
  await profileRegistry.upsert(
    ProfileRequestServiceConnection(profileId: profileId, requestServiceConnectionId: 'conn-1', seerrUserId: 1),
  );
  final seerr = SeerrProvider(registry: registry, profileRegistry: profileRegistry);
  await seerr.onActiveProfileChanged(profileId);
  return seerr;
}

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// A stock Scrob has none of the Scrunchee fork's endpoints. Once the app has seen that, each feature that needs
// one is hidden instead of showing an empty row or an error (BACKLOG-AA95 phase 7).
void main() {
  late String stored;
  late ScrobCapabilities caps;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.scrobBaseUrl, _url);
    await settings.write(SettingsService.scrobApiKey, 'k');
    stored = '';
    caps = ScrobCapabilities(read: () => stored, write: (v) => stored = v);
    ScrobCapabilities.instance.forget(_url);
  });

  group('Picked for you', () {
    test('is hidden once the server is seen to have no /media/recommended, and comes back when forgotten', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.showScrobRecommendations, true);
      final provider = ScrobRecommendationsProvider(capabilities: caps);
      provider.onDependenciesChanged(await _configuredSeerr(profileId: 'p'));
      expect(provider.isAvailable, isTrue);

      var told = 0;
      provider.addListener(() => told++);
      caps.observe(_url, ScrobFeature.recommendations, 404, _notFound);
      expect(provider.isAvailable, isFalse);
      expect(told, greaterThan(0), reason: 'the row must be told to go');

      caps.forget(_url);
      expect(provider.isAvailable, isTrue);
      provider.dispose();
    });

    test('another feature going missing does not hide it', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.showScrobRecommendations, true);
      final provider = ScrobRecommendationsProvider(capabilities: caps);
      provider.onDependenciesChanged(await _configuredSeerr(profileId: 'p'));
      caps.observe(_url, ScrobFeature.watchers, 404, _notFound);
      expect(provider.isAvailable, isTrue);
      provider.dispose();
    });
  });

  group('friends: ratings and "watched by"', () {
    Future<ScrobRatingsProvider> available() async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.showScrobFriendsRatings, true);
      return ScrobRatingsProvider(capabilities: caps);
    }

    test('are skipped without a network call once the server has shown it lacks them', () async {
      final provider = await available();
      caps.observe(_url, ScrobFeature.watchers, 404, _notFound);
      caps.observe(_url, ScrobFeature.friendRatings, 404, _notFound);
      // The address does not exist; returning at once, rather than after a failed lookup, is the point.
      expect(await provider.watchersFor(tmdbId: 550, isShow: false), isEmpty);
      expect((await provider.ratingsFor(tmdbId: 550, isShow: false)).isEmpty, isTrue);
    });
  });

  group('the note in Scrob settings', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ActiveProfileProvider>(create: (_) => _FakeActiveProfile()),
            ChangeNotifierProvider(create: (_) => ScrobRecommendationsProvider()),
            ChangeNotifierProvider(create: (_) => ScrobRatingsProvider()),
            ChangeNotifierProvider(create: (_) => ScrobProfileProvider()),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: const Scaffold(body: SingleChildScrollView(child: ScrobMissingFeaturesNotice())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows nothing while the server has every feature', (tester) async {
      await pump(tester);
      expect(find.text('Not on this Scrob server'), findsNothing);
    });

    testWidgets('lists what the server lacks, and offers to check again', (tester) async {
      await pump(tester);
      ScrobCapabilities.instance.observe(_url, ScrobFeature.recommendations, 404, _notFound);
      ScrobCapabilities.instance.observe(_url, ScrobFeature.commentWrite, 401, _notAuthenticated);
      await tester.pumpAndSettle();

      expect(find.text('Not on this Scrob server'), findsOneWidget);
      expect(find.text('Picked for you'), findsOneWidget);
      expect(find.text('Posting comments to Scrob'), findsOneWidget);
      expect(find.text('Watched by'), findsNothing, reason: 'only what is actually missing is listed');
      expect(find.text('Get the Scrunchee fork of Scrob'), findsOneWidget);

      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.text('Not on this Scrob server'), findsNothing);
      expect(ScrobCapabilities.instance.missing(_url), isEmpty);
    });

    testWidgets('shows nothing when no server address is set', (tester) async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, '');
      await pump(tester);
      ScrobCapabilities.instance.observe(_url, ScrobFeature.recommendations, 404, _notFound);
      await tester.pumpAndSettle();
      expect(find.text('Not on this Scrob server'), findsNothing);
    });
  });
}
