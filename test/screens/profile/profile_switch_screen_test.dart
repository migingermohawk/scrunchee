import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/connection/connection_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/jellyfin_public_users_service.dart';
import 'package:scrunchee/profiles/plex_home_service.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/profile_connection.dart';
import 'package:scrunchee/profiles/profile_connection_registry.dart';
import 'package:scrunchee/profiles/profile_registry.dart';
import 'package:scrunchee/screens/profile/profile_switch_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/storage_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/profiles/profile_avatar.dart';

import '../../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  testWidgets('D-pad can focus profile actions and open the manage menu', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final profile = Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1));
    final profiles = _FakeProfileRegistry(db, [profile]);
    final connections = _FakeConnectionRegistry(db);
    final profileConnections = _FakeProfileConnectionRegistry(db);
    // BACKLOG-S1: this exact setup sequence (StorageService.getInstance()'s
    // multi-level async chain, ending in a package:stack_trace zone-wrapped
    // continuation) hangs forever under testWidgets()'s FakeAsync zone --
    // confirmed via VM-service breakpoint tracing it never resumes, and
    // confirmed NOT an app bug by running the identical sequence under a
    // plain (non-FakeAsync) test(), where it completes instantly.
    // tester.runAsync is Flutter's own sanctioned escape hatch for real
    // async work FakeAsync can't drive — see TestWidgetsFlutterBinding.pump
    // (binding.dart)'s "Resolve interplay between fake async and real async
    // calls" comment.
    late final StorageService storage;
    late final PlexHomeService plexHome;
    late final JellyfinPublicUsersService jellyfinPublicUsers;
    late final ActiveProfileProvider activeProfile;
    await tester.runAsync(() async {
      storage = await StorageService.getInstance();
      plexHome = PlexHomeService(
        connections: connections,
        profileConnections: profileConnections,
        storage: storage,
        plexHomeUserFetcher: (_) async => const [],
      );
      jellyfinPublicUsers = JellyfinPublicUsersService(
        connections: connections,
        storage: storage,
        publicUserFetcher: (_) async => const [],
      );
      activeProfile = ActiveProfileProvider(
        registry: profiles,
        plexHome: plexHome,
        connections: connections,
        profileConnections: profileConnections,
        jellyfinPublicUsers: jellyfinPublicUsers,
        storage: storage,
      );
    });
    addTearDown(() async {
      activeProfile.dispose();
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
            Provider<JellyfinPublicUsersService>.value(value: jellyfinPublicUsers),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
          ],
          child: MaterialApp(theme: monoTheme(dark: true), home: const ProfileSwitchScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Owner'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ProfileTile:local-owner');

    // BACKLOG-Z1: `flutter test` defaults TargetPlatform to android, so this
    // renders `_MobileProfileTile` (`ProfileSwitchScreen.build()`'s
    // `isMobile` branch), not the desktop/TV `_ProfileTile` — confirmed via
    // a temporary debug print in FocusableWrapper._handleKeyEvent showing
    // `onNavigateDown=false` here. That's correct, not a bug: on
    // `_MobileProfileTile`, Down moves to the *next profile row*
    // (`onNavigateToNextProfile`, matching the vertical list layout,
    // "#29 follow-up" comment in `_buildProfileTile`) — with only one
    // profile in this test there's no next row, so `onNavigateDown` is
    // legitimately null and the key event falls through to Flutter's own
    // default directional-focus traversal instead (landing on an unrelated
    // widget, which is what the earlier `debugDumpFocusTree()` investigation
    // saw and originally mistook for a real navigation gap). The desktop/TV
    // `_ProfileTile` is the one where Down reaches the actions menu — see
    // its own call site's comment: "DOWN still reaches the menu for
    // keyboard-only input". On mobile the menu is keyboard/remote-reachable
    // via a Select/Enter **long press** instead (`enableLongPress: hasMenu`
    // on `_MobileProfileTile`'s own `FocusableWrapper`) — exercised below.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 600)); // > FocusableWrapper's default 500ms longPressDuration
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text(t.profiles.manage), findsOneWidget);
    expect(find.text(t.profiles.delete), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  group('UI-30: the desktop and TV picker', () {
    Future<void> pumpPicker(WidgetTester tester, Size size) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final profiles = _FakeProfileRegistry(db, [
        Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1)),
        Profile.local(id: 'local-kids', displayName: 'Kids', createdAt: DateTime(2026, 1, 2)),
      ]);
      final connections = _FakeConnectionRegistry(db);
      final profileConnections = _FakeProfileConnectionRegistry(db);
      late final StorageService storage;
      late final PlexHomeService plexHome;
      late final JellyfinPublicUsersService jellyfinPublicUsers;
      late final ActiveProfileProvider activeProfile;
      await tester.runAsync(() async {
        storage = await StorageService.getInstance();
        plexHome = PlexHomeService(
          connections: connections,
          profileConnections: profileConnections,
          storage: storage,
          plexHomeUserFetcher: (_) async => const [],
        );
        jellyfinPublicUsers = JellyfinPublicUsersService(
          connections: connections,
          storage: storage,
          publicUserFetcher: (_) async => const [],
        );
        activeProfile = ActiveProfileProvider(
          registry: profiles,
          plexHome: plexHome,
          connections: connections,
          profileConnections: profileConnections,
          jellyfinPublicUsers: jellyfinPublicUsers,
          storage: storage,
        );
      });
      addTearDown(() async {
        activeProfile.dispose();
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
              Provider<JellyfinPublicUsersService>.value(value: jellyfinPublicUsers),
              ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
            ],
            child: MaterialApp(
              theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.linux),
              home: const ProfileSwitchScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    double avatarWidth(WidgetTester tester) => tester.getSize(find.byType(ProfileAvatar).first).width;

    testWidgets('the tiles grow with the screen: 1× at 1080 high, 4/3 at 1440, never smaller', (tester) async {
      await pumpPicker(tester, const Size(1920, 1080));
      final at1080 = avatarWidth(tester);
      await tester.pumpWidget(const SizedBox.shrink());

      await pumpPicker(tester, const Size(2560, 1440));
      expect(avatarWidth(tester), closeTo(at1080 * 1440 / 1080, 0.5));
      await tester.pumpWidget(const SizedBox.shrink());

      await pumpPicker(tester, const Size(1280, 720));
      expect(avatarWidth(tester), closeTo(at1080, 0.5));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('the add-profile button grows with the tiles', (tester) async {
      final button = find.widgetWithText(OutlinedButton, t.profiles.addScruncheeProfile);
      await pumpPicker(tester, const Size(1920, 1080));
      expect(button, findsOneWidget);
      final at1080 = tester.getSize(button).height;
      await tester.pumpWidget(const SizedBox.shrink());

      await pumpPicker(tester, const Size(3840, 2160));
      expect(tester.getSize(button).height, greaterThan(at1080 * 1.5));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('"No connections" is a muted chip with an icon, and the tiles line up', (tester) async {
      await pumpPicker(tester, const Size(2560, 1440));
      final label = find.text(t.profiles.noConnections);
      expect(label, findsNWidgets(2));
      final style = tester.widget<Text>(label.first).style!;
      final theme = Theme.of(tester.element(label.first));
      expect(style.color, theme.colorScheme.onSurfaceVariant);
      expect(style.color, isNot(theme.colorScheme.error));
      expect(find.descendant(of: find.byType(Row), matching: find.byType(AppIcon)), findsWidgets);
      final avatars = find.byType(ProfileAvatar);
      expect(tester.getTopLeft(avatars.at(0)).dy, tester.getTopLeft(avatars.at(1)).dy);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  testWidgets('orders profiles by recent usage from storage', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final profiles = _FakeProfileRegistry(db, [
      Profile.local(id: 'local-owner', displayName: 'Owner', createdAt: DateTime(2026, 1, 1)),
      Profile.local(id: 'local-kids', displayName: 'Kids', createdAt: DateTime(2026, 1, 2)),
    ]);
    final connections = _FakeConnectionRegistry(db);
    final profileConnections = _FakeProfileConnectionRegistry(db);
    // See the matching comment in the test above — tester.runAsync sidesteps
    // the FakeAsync-zone hang in StorageService.getInstance()'s async chain.
    late final StorageService storage;
    late final PlexHomeService plexHome;
    late final JellyfinPublicUsersService jellyfinPublicUsers;
    late final ActiveProfileProvider activeProfile;
    await tester.runAsync(() async {
      storage = await StorageService.getInstance();
      await storage.markProfileUsed('local-kids', DateTime(2026, 1, 3));
      plexHome = PlexHomeService(
        connections: connections,
        profileConnections: profileConnections,
        storage: storage,
        plexHomeUserFetcher: (_) async => const [],
      );
      jellyfinPublicUsers = JellyfinPublicUsersService(
        connections: connections,
        storage: storage,
        publicUserFetcher: (_) async => const [],
      );
      activeProfile = ActiveProfileProvider(
        registry: profiles,
        plexHome: plexHome,
        connections: connections,
        profileConnections: profileConnections,
        jellyfinPublicUsers: jellyfinPublicUsers,
        storage: storage,
      );
    });
    addTearDown(() async {
      activeProfile.dispose();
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
            Provider<JellyfinPublicUsersService>.value(value: jellyfinPublicUsers),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
          ],
          child: MaterialApp(theme: monoTheme(dark: true), home: const ProfileSwitchScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('Kids')).dy, lessThan(tester.getTopLeft(find.text('Owner')).dy));
  });
}

class _FakeProfileRegistry extends ProfileRegistry {
  final List<Profile> _profiles;

  _FakeProfileRegistry(super.db, this._profiles);

  @override
  Stream<List<Profile>> watchProfiles() => Stream.value(_profiles);

  @override
  Future<List<Profile>> list() async => _profiles;
}

class _FakeConnectionRegistry extends ConnectionRegistry {
  _FakeConnectionRegistry(super.db);

  @override
  Stream<List<Connection>> watchConnections() => Stream.value(const []);

  @override
  Future<List<Connection>> list() async => const [];
}

class _FakeProfileConnectionRegistry extends ProfileConnectionRegistry {
  _FakeProfileConnectionRegistry(super.db);

  @override
  Stream<List<ProfileConnection>> watchAll() => Stream.value(const []);
}
