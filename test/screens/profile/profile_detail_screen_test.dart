import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/connection/connection_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/plex_home_service.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/profile_connection.dart';
import 'package:scrunchee/profiles/profile_connection_registry.dart';
import 'package:scrunchee/profiles/profile_registry.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/scrob_profile_provider.dart';
import 'package:scrunchee/screens/profile/profile_detail_screen.dart';
import 'package:scrunchee/screens/profile/profile_screen.dart';
import 'package:scrunchee/services/storage_service.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:provider/provider.dart';

import '../../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    TvDetectionService.debugSetTVOverride(null);
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  testWidgets('remote back pops the manage profile page', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    // Simulated TV device, not desktop force-TV: keep locked keyboard mode.
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final profile = Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1));
    final profiles = _FakeProfileRegistry(db, [profile]);
    final connections = _FakeConnectionRegistry(db);
    final profileConnections = _FakeProfileConnectionRegistry(db);
    final storage = await StorageService.getInstance();
    final plexHome = PlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      storage: storage,
      plexHomeUserFetcher: (_) async => const [],
    );
    addTearDown(() async {
      await plexHome.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            Provider<ProfileRegistry>.value(value: profiles),
            Provider<ProfileConnectionRegistry>.value(value: profileConnections),
            Provider<ConnectionRegistry>.value(value: connections),
            Provider<PlexHomeService>.value(value: plexHome),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(
                          context,
                        ).push(MaterialPageRoute(builder: (_) => ProfileDetailScreen(profile: profile)));
                      },
                      child: const Text('Open profile'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open profile'));
    await tester.pumpAndSettle();
    expect(find.text(t.profiles.connectionsLabel), findsOneWidget);
    // The name is read-only now, so there is no text field (and no on-screen
    // keyboard panel) to close first: one Back leaves the page.

    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
    await tester.pumpAndSettle();

    expect(find.text('Open profile'), findsOneWidget);
    expect(find.text(t.profiles.connectionsLabel), findsNothing);
  });

  testWidgets('links to the Social profile only for your own profile with Scrob set up', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final profile = Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1));
    final connections = _FakeConnectionRegistry(db);
    final profileConnections = _FakeProfileConnectionRegistry(db);
    final plexHome = PlexHomeService(
      connections: connections,
      profileConnections: profileConnections,
      storage: await StorageService.getInstance(),
      plexHomeUserFetcher: (_) async => const [],
    );
    addTearDown(() async {
      await plexHome.dispose();
      await db.close();
    });

    Future<void> pump({required String activeId, required bool scrob, bool link = true}) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              Provider<ProfileRegistry>.value(value: _FakeProfileRegistry(db, [profile])),
              Provider<ProfileConnectionRegistry>.value(value: profileConnections),
              Provider<ConnectionRegistry>.value(value: connections),
              Provider<PlexHomeService>.value(value: plexHome),
              ChangeNotifierProvider<ActiveProfileProvider>(create: (_) => _FakeActiveProfile(activeId)),
              ChangeNotifierProvider<MultiServerProvider>(create: (_) => _NoServers()),
              ChangeNotifierProvider<ScrobProfileProvider>(create: (_) => _FakeScrob(scrob)),
            ],
            child: InputModeTracker(
              child: MaterialApp(
                home: ProfileDetailScreen(profile: profile, showSocialLink: link),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final button = find.text(t.social.socialProfile);
    await pump(activeId: 'someone-else', scrob: true);
    expect(button, findsNothing);
    await pump(activeId: profile.id, scrob: false);
    expect(button, findsNothing);
    await pump(activeId: profile.id, scrob: true, link: false);
    expect(button, findsNothing);

    await pump(activeId: profile.id, scrob: true);
    await tester.tap(button);
    await tester.pumpAndSettle();
    final page = tester.widget<ProfileScreen>(find.byType(ProfileScreen));
    expect(page.userId, 7);
    expect(page.showMyProfileLink, isFalse);
  });
}

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  _FakeActiveProfile(this.activeId);

  @override
  final String? activeId;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoServers extends ChangeNotifier implements MultiServerProvider {
  @override
  List<String> get onlineServerIds => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeScrob extends ScrobProfileProvider {
  _FakeScrob(this.isAvailable);

  @override
  final bool isAvailable;

  @override
  Future<int?> resolveOwnUserId() async => 7;

  @override
  Future<ScrobProfileEntry> profileFor(int userId, {bool force = false}) async =>
      ScrobProfileEntry(cachedAt: DateTime(2026));
}

class _FakeConnectionRegistry extends ConnectionRegistry {
  _FakeConnectionRegistry(super.db);

  @override
  Future<List<Connection>> list() async => const [];

  // Synthetic stream: a real drift watch leaves the stream store's
  // keep-alive timer pending when the test ends.
  @override
  Stream<List<Connection>> watchConnections() => Stream.value(const []);
}

class _FakeProfileRegistry extends ProfileRegistry {
  _FakeProfileRegistry(super.db, this._profiles);

  final List<Profile> _profiles;

  @override
  Stream<List<Profile>> watchProfiles() => Stream.value(_profiles);
}

class _FakeProfileConnectionRegistry extends ProfileConnectionRegistry {
  _FakeProfileConnectionRegistry(super.db);

  @override
  Stream<List<ProfileConnection>> watchForProfile(String profileId) => Stream.value(const []);
}
