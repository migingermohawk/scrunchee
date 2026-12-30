import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/profile_avatar.dart';
import 'package:scrunchee/screens/profile/profile_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/scrob/scrob_friend_profile.dart';
import 'package:scrunchee/models/scrob/scrob_profile.dart';
import 'package:scrunchee/navigation/tab_navigator.dart';
import 'package:scrunchee/providers/scrob_profile_provider.dart';
import 'package:scrunchee/screens/profile/profile_screen.dart';
import 'package:scrunchee/screens/social/social_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';

import '../../test_helpers/prefs.dart';

class _FakeScrobProfileProvider extends ScrobProfileProvider {
  final SocialSnapshot snapshot;

  _FakeScrobProfileProvider(this.snapshot);

  @override
  bool get isAvailable => true;

  @override
  Future<SocialSnapshot> socialSnapshot({bool force = false}) async => snapshot;

  @override
  Future<ScrobProfileEntry> profileFor(int userId, {bool force = false}) async => ScrobProfileEntry(
    profile: userId == snapshot.own?.id ? snapshot.own : snapshot.profiles[userId],
    cachedAt: DateTime(2026),
  );
}

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  _FakeActiveProfile(this._active);

  Profile? _active;

  @override
  Profile? get active => _active;
  set active(Profile? value) {
    _active = value;
    notifyListeners();
  }

  @override
  String? get activeId => _active?.id;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Pushes extends NavigatorObserver {
  Route<dynamic>? last;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => last = route;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  testWidgets('without scrob set up it says so instead of loading', (tester) async {
    final provider = ScrobProfileProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ScrobProfileProvider>.value(
          value: provider,
          child: MaterialApp(theme: monoTheme(dark: true), home: const SocialScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(t.social.notConnected), findsOneWidget);
    expect(find.text(t.social.title), findsOneWidget);
  });

  testWidgets('with friends it draws the people, watched and comments rows', (tester) async {
    tester.view.physicalSize = const Size(1400, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    const ann = ScrobFriendProfile(id: 2, displayName: 'Ann');
    final provider = _FakeScrobProfileProvider(
      SocialSnapshot(
        own: ScrobProfile(id: 1, username: 'me', displayName: 'Me', createdAt: DateTime(2026), following: const [ann]),
        friends: const [ann],
        profiles: {
          2: ScrobProfile(
            id: 2,
            username: 'ann',
            displayName: 'Ann',
            createdAt: DateTime(2026),
            recentlyWatchedMovies: [
              ScrobProfileMediaEntry(
                tmdbId: 10,
                mediaType: 'movie',
                title: 'Coraline',
                watchedAt: now.subtract(const Duration(hours: 2)),
                userRating: 9,
              ),
            ],
            recentlyWatchedShows: [
              ScrobProfileMediaEntry(
                tmdbId: 20,
                mediaType: 'series',
                title: 'Bluey',
                watchedAt: now.subtract(const Duration(hours: 3)),
              ),
            ],
            recentComments: [
              ScrobProfileComment(
                id: 5,
                content: 'Brilliantly creepy',
                mediaType: 'movie',
                tmdbId: 10,
                title: 'Coraline',
                createdAt: now.subtract(const Duration(hours: 1)),
              ),
            ],
          ),
        },
      ),
    );
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ScrobProfileProvider>.value(
          value: provider,
          child: MaterialApp(theme: monoTheme(dark: true), home: const SocialScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.social.following), findsOneWidget);
    // UI-26: you aren't on the row of people you follow; your profile is the header's action, on
    // the title's line, and the title is the same bold app-bar title as Settings and Search.
    expect(find.text('Me'), findsNothing);
    final yourProfile = find.byTooltip(t.social.yourProfile);
    expect(yourProfile, findsOneWidget);
    final title = find.text(t.social.title);
    expect(tester.getCenter(title).dy, closeTo(tester.getCenter(yourProfile).dy, 1));
    expect(DefaultTextStyle.of(tester.element(title)).style.fontWeight, FontWeight.w700);
    // Watches are split into a movie row and a TV row, each only when it has something.
    expect(find.text(t.social.watchedMovies), findsOneWidget);
    expect(find.text(t.social.watchedShows), findsOneWidget);
    expect(find.text('Bluey'), findsOneWidget);
    expect(find.text('Coraline'), findsOneWidget);
    // The shared poster card's second line says who watched it and when.
    expect(find.text('Ann · 2h ago'), findsOneWidget);
    expect(find.text(t.social.comments), findsOneWidget);
    expect(find.text('Brilliantly creepy'), findsOneWidget);

    // Tapping a comment opens it in full in a sheet/popup, not the title's page.
    await tester.tap(find.text('Brilliantly creepy'));
    await tester.pumpAndSettle();
    expect(find.text(t.social.openTitle), findsOneWidget);
  });

  testWidgets('UI-26: "Your profile" in the header opens your own profile', (tester) async {
    final provider = _FakeScrobProfileProvider(
      SocialSnapshot(
        own: ScrobProfile(id: 1, username: 'me', displayName: 'Me', createdAt: DateTime(2026)),
      ),
    );
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ScrobProfileProvider>.value(
          value: provider,
          child: MaterialApp(theme: monoTheme(dark: true), home: const SocialScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Following nobody: the page says so, and your profile is still one tap away.
    expect(find.text(t.scrobProfile.friendsEmpty), findsOneWidget);
    await tester.tap(find.byTooltip(t.social.yourProfile));
    await tester.pumpAndSettle();
    final profile = tester.widget<ProfileScreen>(find.byType(ProfileScreen));
    expect(profile.userId, 1);
  });

  testWidgets('"Your profile" shows your picture, and links to My profile and back', (tester) async {
    final provider = _FakeScrobProfileProvider(
      SocialSnapshot(
        own: ScrobProfile(id: 1, username: 'me', displayName: 'Me', createdAt: DateTime(2026)),
      ),
    );
    addTearDown(provider.dispose);
    Profile profile({String? picture}) =>
        Profile.local(id: 'p1', displayName: 'Me', avatarThumbUrl: picture, createdAt: DateTime(2026));
    final active = _FakeActiveProfile(profile());
    final pushes = _Pushes();
    addTearDown(active.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<ScrobProfileProvider>.value(value: provider),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: active),
          ],
          child: MaterialApp(theme: monoTheme(dark: true), navigatorObservers: [pushes], home: const SocialScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final yourProfile = find.byTooltip(t.social.yourProfile);
    // No picture: the plain icon.
    expect(find.descendant(of: yourProfile, matching: find.byType(ProfileAvatar)), findsNothing);
    active.active = profile(picture: 'http://server.invalid/me.jpg');
    await tester.pump();
    expect(find.descendant(of: yourProfile, matching: find.byType(ProfileAvatar)), findsOneWidget);

    await tester.tap(yourProfile);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final link = find.byTooltip(t.profiles.myProfile);
    expect(link, findsOneWidget);
    final page = tester.widget<ProfileScreen>(find.byType(ProfileScreen));
    expect(page.showMyProfileLink, isTrue);
    // Its other end is hidden, so the two pages can't pile up on each other.
    await tester.tap(link);
    final context = tester.element(find.byType(ProfileScreen));
    final opened = (pushes.last! as MaterialPageRoute).builder(context) as ProfileDetailScreen;
    expect(opened.profile.id, 'p1');
    expect(opened.showSocialLink, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  /// Feature 76: Social sits in its tab's page stack; a profile opens there (the sidebar or bottom
  /// bar stays) while Keep navigation on content pages is on, and over the navigation while it is off.
  for (final keepNav in [true, false]) {
    testWidgets('a profile opens ${keepNav ? 'in the tab' : 'over the navigation'} with the setting '
        '${keepNav ? 'on' : 'off'}; Back returns to Social', (tester) async {
      TvDetectionService.debugSetTVOverride(true);
      addTearDown(() => TvDetectionService.debugSetTVOverride(null));
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await SettingsService.instance.write(SettingsService.keepNavOnContentPages, keepNav);
      const ann = ScrobFriendProfile(id: 2, displayName: 'Ann');
      final provider = _FakeScrobProfileProvider(
        SocialSnapshot(
          own: ScrobProfile(
            id: 1,
            username: 'me',
            displayName: 'Me',
            createdAt: DateTime(2026),
            following: const [ann],
          ),
          friends: const [ann],
          profiles: {2: ScrobProfile(id: 2, username: 'ann', displayName: 'Ann', createdAt: DateTime(2026))},
        ),
      );
      addTearDown(provider.dispose);
      final outer = _PushCounter();
      final inTab = _PushCounter();
      await tester.pumpWidget(
        TranslationProvider(
          child: ChangeNotifierProvider<ScrobProfileProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: monoTheme(dark: true),
              navigatorObservers: [outer],
              home: TabNavigator(
                observers: [inTab],
                onGenerateRoute: (settings) =>
                    MaterialPageRoute(settings: settings, builder: (_) => const SocialScreen()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final outerBefore = outer.pushes;
      final inTabBefore = inTab.pushes;

      await tester.tap(find.text('Ann'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(inTab.pushes, inTabBefore + (keepNav ? 1 : 0));
      expect(outer.pushes, outerBefore + (keepNav ? 0 : 1));

      // The back arrow returns to Social.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsNothing);
      expect(find.text(t.social.following), findsOneWidget);
    });
  }
}

class _PushCounter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushes++;
}
