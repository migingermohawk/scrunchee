import 'dart:async';

import 'package:drift/native.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/connection/connection_registry.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/focusable_action_bar.dart';
import 'package:scrunchee/services/companion_remote/companion_remote_visibility.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/widgets/tv_clock.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/mixins/refreshable.dart';
import 'package:scrunchee/mixins/tab_visibility_aware.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/jellyfin_public_users_service.dart';
import 'package:scrunchee/profiles/plex_home_service.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/profile_connection.dart';
import 'package:scrunchee/profiles/profile_connection_registry.dart';
import 'package:scrunchee/profiles/profile_registry.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/companion_remote_provider.dart';
import 'package:scrunchee/providers/discover_provider.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/hidden_libraries_provider.dart';
import 'package:scrunchee/providers/libraries_provider.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/scrob_recommendations_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/providers/trakt_recommendations_provider.dart';
import 'package:scrunchee/screens/discover_screen.dart';
import 'package:scrunchee/screens/main_screen.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/services/seasonal/seasonal_content_provider.dart';
import 'package:scrunchee/services/seasonal/seasons.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/storage_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/layout_constants.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';
import 'package:scrunchee/services/home_row_order.dart';
import 'package:scrunchee/widgets/side_navigation_rail.dart';
import 'package:scrunchee/widgets/tv_spotlight_background.dart';
import 'package:provider/provider.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    TvDetectionService.debugSetTVOverride(true);
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });

  testWidgets('TV tab focus returns to discover browse rail instead of reload action', (tester) async {
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.libraryDensity, LibraryDensity.max);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 720);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    final item = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Movie 1',
      serverId: 'server_1',
      serverName: 'Server',
    );
    final hub = MediaHub(id: 'hub_1', title: 'Recommended', type: 'movie', items: [item], size: 1);
    final hub2 = MediaHub(
      id: 'hub_2',
      title: 'Recently Added',
      type: 'movie',
      items: [
        for (var i = 2; i <= 3; i++)
          MediaItem(
            id: 'movie_$i',
            backend: MediaBackend.plex,
            kind: MediaKind.movie,
            title: 'Movie $i',
            serverId: 'server_1',
            serverName: 'Server',
          ),
      ],
      size: 2,
    );
    final client = _FakeMediaServerClient(hubs: [hub, hub2]);
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final multiServerProvider = MultiServerProvider(manager, DataAggregationService(manager));
    final hiddenLibrariesProvider = HiddenLibrariesProvider();
    final librariesProvider = LibrariesProvider();
    final companionRemoteProvider = CompanionRemoteProvider();

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final profileRegistry = _FakeProfileRegistry(db);
    final connectionRegistry = _FakeConnectionRegistry(db);
    final profileConnectionRegistry = _FakeProfileConnectionRegistry(db);
    final storage = await StorageService.getInstance();
    final plexHome = PlexHomeService(
      connections: connectionRegistry,
      profileConnections: profileConnectionRegistry,
      storage: storage,
      plexHomeUserFetcher: (_) async => const [],
    );
    final activeProfileProvider = ActiveProfileProvider(
      registry: profileRegistry,
      plexHome: plexHome,
      connections: connectionRegistry,
      profileConnections: profileConnectionRegistry,
      jellyfinPublicUsers: JellyfinPublicUsersService(
        connections: connectionRegistry,
        storage: storage,
        publicUserFetcher: (_) async => const [],
      ),
      storage: storage,
    );
    final discoverProvider = DiscoverProvider(
      multiServerProvider,
      hiddenLibrariesProvider,
      librariesProvider,
      isProfileBinding: () => activeProfileProvider.isBinding,
    );
    final seerrProvider = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    final discoverKey = GlobalKey<State<DiscoverScreen>>();
    const targetSidebarOffset = SideNavigationRailState.expandedWidth;
    const currentForegroundLeft = 120.0;
    const foregroundWidth = 1280 - SideNavigationRailState.tvCollapsedWidth;

    addTearDown(() async {
      discoverProvider.dispose();
      seerrProvider.dispose();
      activeProfileProvider.dispose();
      companionRemoteProvider.dispose();
      librariesProvider.dispose();
      hiddenLibrariesProvider.dispose();
      multiServerProvider.dispose();
      await plexHome.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
            ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibrariesProvider),
            ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
            ChangeNotifierProvider<CompanionRemoteProvider>.value(value: companionRemoteProvider),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
            ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
            ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
            ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
            ChangeNotifierProvider<DiscoverWatchedCache>.value(value: DiscoverWatchedCache(multiServerProvider)),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: MainScreenFocusScope(
              focusSidebar: () {},
              focusContent: () {},
              isSidebarFocused: false,
              sideNavigationWidth: targetSidebarOffset,
              reservedSideNavigationWidth: SideNavigationRailState.tvCollapsedWidth,
              foregroundLeft: currentForegroundLeft,
              foregroundWidth: foregroundWidth,
              viewportWidth: 1280,
              child: Align(
                alignment: Alignment.centerLeft,
                child: SizedBox(
                  width: foregroundWidth,
                  height: 720,
                  child: DiscoverScreen(key: discoverKey),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.byType(HubRowList), findsOneWidget);

    final scale = TvLayoutConstants.scaleForSize(const Size(1280, 720));
    final spotlightLeft = (24 * scale).clamp(18.0, 40.0).toDouble();
    final spotlightBackground = tester.widget<TvSpotlightBackground>(find.byType(TvSpotlightBackground));
    expect(spotlightBackground.contentLeft, closeTo(spotlightLeft + currentForegroundLeft, 0.001));

    // BACKLOG-Y9 phase 3.3: content is now pinned a small fixed distance
    // below the top chrome (see discover_screen.dart's own doc on this
    // formula) instead of bottom-anchored against a box sized off the
    // rail's height — no Seerr rows are configured in this fixture, so the
    // rail sits directly below the hero content with no gap in between.
    //
    // BACKLOG-Y24/Y26 follow-up (2026-09-26): the hero's content height is
    // now live-measured (see TvSpotlightBackground.onContentHeightChanged),
    // not a fixed estimate — read the rail's own real `Positioned.top` back
    // (rather than re-deriving it from a hardcoded guess) so this stays an
    // internal-consistency check instead of a brittle magic number that
    // breaks every time the measured hero height legitimately changes.
    const spotlightTop = 64.0;
    final railPositioned = tester.widget<Positioned>(
      find.ancestor(of: find.byType(HubRowList), matching: find.byType(Positioned)).first,
    );
    final afterHeroTop = railPositioned.top!;
    expect(spotlightBackground.contentTop, closeTo(spotlightTop * scale, 0.001));
    expect(spotlightBackground.contentBottom, closeTo(720 - afterHeroTop, 0.001));
    expect(spotlightBackground.contentAlignment, Alignment.topLeft);

    final backgroundPosition = tester.widget<Positioned>(
      find.ancestor(of: find.byType(TvSpotlightBackground), matching: find.byType(Positioned)).first,
    );
    expect(backgroundPosition.left, -currentForegroundLeft);
    expect(backgroundPosition.width, 1280);

    tester.state<FocusableActionBarState>(find.byType(FocusableActionBar)).requestFocusOnFirst();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ActionBar[0]');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'generic_hub_row_hub_1');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    tester.state<FocusableActionBarState>(find.byType(FocusableActionBar)).requestFocusOnFirst();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ActionBar[0]');

    (discoverKey.currentState! as FocusableTab).focusActiveTabIfReady();
    (discoverKey.currentState! as TabVisibilityAware).onTabHidden();
    await tester.pump();
    await tester.pump();

    expect(FocusManager.instance.primaryFocus?.debugLabel, 'ActionBar[0]');

    (discoverKey.currentState! as TabVisibilityAware).onTabShown();
    (discoverKey.currentState! as FocusableTab).focusActiveTabIfReady();
    // addPostFrameCallback alone doesn't make TestWidgetsFlutterBinding.pump()
    // actually draw a frame — pump() only runs pending post-frame callbacks
    // when a frame is already scheduled, and nothing else in this branch
    // (unlike the onTabHidden branch above, which piggybacks on a frame
    // already in flight from the preceding requestFocusOnFirst() call)
    // triggers one on its own.
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();

    expect(FocusManager.instance.primaryFocus?.debugLabel, 'generic_hub_row_hub_1');

    // BACKLOG-AA44 (2026-10-17, user decision): landing back on Home on TV
    // (Back from a title, Right from the sidebar, picking the tab again)
    // starts over at the top row, not the row that was left.
    expect((discoverKey.currentState! as FocusableTab).resetsFocusOnReturn, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'generic_hub_row_hub_2');

    (discoverKey.currentState! as FocusableTab).focusActiveTabIfReady();
    tester.binding.scheduleFrame();
    await tester.pump();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'generic_hub_row_hub_1');
  });

  testWidgets('non-TV hero keeps indicators visible in keyboard mode and fades to solid bg', (tester) async {
    await _pumpNonTvHero(tester);

    // Bounded pumps only: the hero runs periodic auto-scroll/indicator timers,
    // so pumpAndSettle would never settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(PageView), findsOneWidget);
    expect(find.byIcon(Symbols.pause_rounded), findsOneWidget, reason: 'hero indicators render in pointer mode');

    // Entering keyboard mode must not hide the indicators on non-TV devices
    // (regression: back-key/BT-keyboard events left them permanently hidden).
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      find.byIcon(Symbols.pause_rounded),
      findsOneWidget,
      reason: 'hero indicators stay visible in keyboard mode on non-TV',
    );

    // The bottom fade must end in solid scaffold background before the hero
    // edge so the artwork cannot ghost through at the hero/content boundary.
    final scaffoldBg = Theme.of(tester.element(find.byType(DiscoverScreen))).scaffoldBackgroundColor;
    final heroFades = tester
        .widgetList<Container>(
          find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).gradient is LinearGradient,
          ),
        )
        .map((c) => (c.decoration! as BoxDecoration).gradient! as LinearGradient)
        .where((g) => g.begin == Alignment.topCenter && g.end == Alignment.bottomCenter && g.colors.length == 4)
        .toList();
    expect(heroFades, isNotEmpty, reason: 'hero bottom fade overlay renders');
    for (final fade in heroFades) {
      expect(fade.stops, const [0.5, 0.85, 0.94, 1.0]);
      expect(fade.colors[2], scaffoldBg, reason: 'fade reaches full bg at 94%');
      expect(fade.colors[3], scaffoldBg);
    }

    // Dispose the screen so the hero's periodic timers are cancelled before
    // the binding's pending-timer check.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a page over Home stops the hero carousel until Home shows again (SP-19)', (tester) async {
    final navigator = await _pumpNonTvHero(tester);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final progress = tester
        .widgetList<ValueListenableBuilder<double>>(
          find.byWidgetPredicate((w) => w is ValueListenableBuilder<double>, skipOffstage: false),
        )
        .map((w) => w.valueListenable)
        .toSet()
        .single;
    expect(progress.value, greaterThan(0), reason: 'the carousel runs while Home is seen');

    // What the main screen does when a title page or the player opens.
    final home = tester.state(find.byType(DiscoverScreen)) as TabVisibilityAware;
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
    home.onTabHidden();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Continue Watching refreshing under the page moves the carousel to
    // another slide; that used to set its timers going again.
    tester.widget<PageView>(find.byType(PageView, skipOffstage: false)).controller!.jumpToPage(2);
    final covered = progress.value;
    await tester.pump(const Duration(seconds: 9));
    expect(progress.value, covered, reason: 'nothing ticks under the page');

    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    home.onTabShown();
    await tester.pump(const Duration(milliseconds: 200));
    final shown = progress.value;
    await tester.pump(const Duration(seconds: 1));
    expect(progress.value, greaterThan(shown), reason: 'back on Home, the carousel runs again');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TV rail follows Home Row Order, seasonal "to request" row included (Feature 48)', (tester) async {
    await SettingsService.getInstance();
    // The request row is in the rail even with Seerr rows on Home off.
    await SettingsService.instance.write(SettingsService.showSeerrRowsOnHome, false);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });
    MediaHub hub(String id, String title) => MediaHub(
      id: id,
      title: title,
      type: 'movie',
      serverId: 'server_1',
      size: 1,
      items: [
        MediaItem(
          id: '$id-1',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: '$title 1',
          serverId: 'server_1',
        ),
      ],
    );
    await SettingsService.instance.write(SettingsService.homeRowOrder, [
      'server_1:hub_b',
      seasonalLibraryRowId('halloween'),
      seasonalRequestRowId('halloween'),
      'server_1:hub_a',
    ]);

    await _pumpSeasonalHome(tester, hubs: [hub('hub_a', 'Tag A'), hub('hub_b', 'Tag B')]);

    final rail = tester.widget<HubRowList>(find.byType(HubRowList));
    expect(rail.hubs.map((h) => h.title), ['Tag B', 'Halloween in your library', 'Halloween to request', 'Tag A']);
    // The request row's titles open the request page (Discover items).
    expect(rail.hubs[2].items.single.isDiscoverItem, isTrue);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TV top bar: every button fills the same circle, a connected cast icon turns white on it, '
      'and the clock is part of the row (2026-11-07)', (tester) async {
    await SettingsService.getInstance();
    await SettingsService.instance.write(CompanionRemoteVisibility.prefFor(null), true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    await _pumpSeasonalHome(tester, companionRemote: _ConnectedCompanionRemote());
    final colorScheme = Theme.of(tester.element(find.byType(DiscoverScreen))).colorScheme;
    final bar = find.byType(FocusableActionBar);
    final state = tester.state<FocusableActionBarState>(bar);

    Color? castColor() =>
        tester.widget<AppIcon>(find.byWidgetPredicate((w) => w is AppIcon && w.icon == Symbols.cast_rounded)).color;
    expect(castColor(), colorScheme.primary);

    // Every top-bar button fills the same accent circle when focused (2026-11-07).
    BorderRadiusGeometry? focusedFillRadius() => tester
        .widgetList<AnimatedContainer>(find.descendant(of: bar, matching: find.byType(AnimatedContainer)))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.color == colorScheme.primary)
        .singleOrNull
        ?.borderRadius;

    // Refresh, cast, then the profile picture.
    state.requestFocusOnFirst();
    await tester.pumpAndSettle();
    expect(focusedFillRadius(), BorderRadius.circular(999));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(castColor(), colorScheme.onPrimary);
    expect(focusedFillRadius(), BorderRadius.circular(999));

    // The profile picture sits on the same circle as the bell.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(castColor(), colorScheme.primary);
    expect(focusedFillRadius(), BorderRadius.circular(999));

    expect(
      find.descendant(
        of: find.ancestor(of: bar, matching: find.byType(Row)).first,
        matching: find.byType(TvClock),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox());
  });

  // Feature 45 step 3 / BACKLOG-Z6: Discovery rows are Home rows like any
  // other — placed anywhere in Home Row Order, in the one row list phone/
  // desktop and TV both render (Trending used to be a block after every
  // Home row on phone, and capped above the rail on TV).
  testWidgets('a Discovery row sits where Home Row Order puts it, on phone and TV alike', (tester) async {
    MediaHub hub(String id, String title) => MediaHub(
      id: id,
      title: title,
      type: 'movie',
      serverId: 'server_1',
      size: 1,
      items: [
        MediaItem(
          id: '$id-1',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: '$title 1',
          serverId: 'server_1',
        ),
      ],
    );
    Future<List<String>> rowTitles({required bool tv}) async {
      TvDetectionService.debugSetTVOverride(tv);
      await SettingsService.getInstance();
      await SettingsService.instance.write(SettingsService.showSeerrRowsOnHome, true);
      await SettingsService.instance.write(SettingsService.homeRowOrder, [
        'server_1:hub_a',
        seerrTrendingMoviesRowId,
        'server_1:hub_b',
      ]);
      await tester.pumpWidget(const SizedBox());
      await _pumpSeasonalHome(tester, hubs: [hub('hub_a', 'Tag A'), hub('hub_b', 'Tag B')]);
      final list = tester.widget<HubRowList>(find.byType(HubRowList));
      expect(list.spotlight, tv);
      const named = {'Tag A', 'Trending movies', 'Tag B'};
      return list.hubs.map((h) => h.title).where(named.contains).toList();
    }

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    final phone = await rowTitles(tv: false);
    expect(phone, ['Tag A', 'Trending movies', 'Tag B']);
    expect(await rowTitles(tv: true), phone);

    await tester.pumpWidget(const SizedBox());
  });

  for (final seerrRowsOn in [false, true])
    testWidgets('seasonal to-request row shows with Seerr rows on Home ${seerrRowsOn ? 'on' : 'off'} (Feature 48)', (
      tester,
    ) async {
      TvDetectionService.debugSetTVOverride(false);
      await SettingsService.getInstance();
      await SettingsService.instance.write(SettingsService.showSeerrRowsOnHome, seerrRowsOn);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 2400);
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      await _pumpSeasonalHome(tester);

      expect(find.text('Halloween to request'), findsOneWidget);
      expect(find.text('Trending movies'), seerrRowsOn ? findsOneWidget : findsNothing);
      if (seerrRowsOn) {
        // Off TV it sits with the Home rows, above the Discover rows at the
        // bottom (user report 2026-10-16: nobody scrolled that far).
        expect(
          tester.getTopLeft(find.text('Halloween to request')).dy,
          lessThan(tester.getTopLeft(find.text('Trending movies')).dy),
        );
      }

      await tester.pumpWidget(const SizedBox());
    });
}

/// Home with Seerr configured and Halloween's two seasonal rows, on [hubs]
/// from one server.
/// Phone/desktop Home with three Continue Watching titles in the hero, as
/// the app's first page. Returns the app's navigator, to push pages over it.
Future<GlobalKey<NavigatorState>> _pumpNonTvHero(WidgetTester tester) async {
  final navigator = GlobalKey<NavigatorState>();
  TvDetectionService.debugSetTVOverride(false);
  await SettingsService.getInstance();
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(1280, 720);
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  final onDeck = [
    for (var i = 0; i < 3; i++)
      MediaItem(
        id: 'movie_$i',
        backend: MediaBackend.plex,
        kind: MediaKind.movie,
        title: 'Movie $i',
        serverId: 'server_1',
        serverName: 'Server',
      ),
  ];
  final client = _FakeMediaServerClient(hubs: const [], continueWatching: onDeck);
  final manager = MultiServerManager()..debugRegisterClientForTesting(client);
  final multiServerProvider = MultiServerProvider(manager, DataAggregationService(manager));
  final hiddenLibrariesProvider = HiddenLibrariesProvider();
  final librariesProvider = LibrariesProvider();
  final companionRemoteProvider = CompanionRemoteProvider();

  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final profileRegistry = _FakeProfileRegistry(db);
  final connectionRegistry = _FakeConnectionRegistry(db);
  final profileConnectionRegistry = _FakeProfileConnectionRegistry(db);
  final storage = await StorageService.getInstance();
  final plexHome = PlexHomeService(
    connections: connectionRegistry,
    profileConnections: profileConnectionRegistry,
    storage: storage,
    plexHomeUserFetcher: (_) async => const [],
  );
  final activeProfileProvider = ActiveProfileProvider(
    registry: profileRegistry,
    plexHome: plexHome,
    connections: connectionRegistry,
    profileConnections: profileConnectionRegistry,
    jellyfinPublicUsers: JellyfinPublicUsersService(
      connections: connectionRegistry,
      storage: storage,
      publicUserFetcher: (_) async => const [],
    ),
    storage: storage,
  );
  final discoverProvider = DiscoverProvider(
    multiServerProvider,
    hiddenLibrariesProvider,
    librariesProvider,
    isProfileBinding: () => activeProfileProvider.isBinding,
  );
  final seerrProvider = SeerrProvider(
    registry: RequestServiceRegistry(db),
    profileRegistry: ProfileRequestServiceRegistry(db),
  );

  addTearDown(() async {
    discoverProvider.dispose();
    seerrProvider.dispose();
    activeProfileProvider.dispose();
    companionRemoteProvider.dispose();
    librariesProvider.dispose();
    hiddenLibrariesProvider.dispose();
    multiServerProvider.dispose();
    await plexHome.dispose();
    await db.close();
  });

  await tester.pumpWidget(
    TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
          ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibrariesProvider),
          ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
          ChangeNotifierProvider<CompanionRemoteProvider>.value(value: companionRemoteProvider),
          ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
          ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
          ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
          ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
          ChangeNotifierProvider<DiscoverWatchedCache>.value(value: DiscoverWatchedCache(multiServerProvider)),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            navigatorKey: navigator,
            theme: monoTheme(dark: true),
            home: MainScreenFocusScope(
              focusSidebar: () {},
              focusContent: () {},
              isSidebarFocused: false,
              sideNavigationWidth: SideNavigationRailState.expandedWidth,
              reservedSideNavigationWidth: SideNavigationRailState.tvCollapsedWidth,
              foregroundLeft: 0,
              foregroundWidth: 1280,
              viewportWidth: 1280,
              child: const DiscoverScreen(),
            ),
          ),
        ),
      ),
    ),
  );

  return navigator;
}

Future<void> _pumpSeasonalHome(
  WidgetTester tester, {
  List<MediaHub> hubs = const [],
  CompanionRemoteProvider? companionRemote,
}) async {
  final client = _FakeMediaServerClient(hubs: hubs);
  final manager = MultiServerManager()..debugRegisterClientForTesting(client);
  final multiServerProvider = MultiServerProvider(manager, DataAggregationService(manager));
  final hiddenLibrariesProvider = HiddenLibrariesProvider();
  final librariesProvider = LibrariesProvider();
  final companionRemoteProvider = companionRemote ?? CompanionRemoteProvider();
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  final connectionRegistry = _FakeConnectionRegistry(db);
  final profileConnectionRegistry = _FakeProfileConnectionRegistry(db);
  final storage = await StorageService.getInstance();
  final plexHome = PlexHomeService(
    connections: connectionRegistry,
    profileConnections: profileConnectionRegistry,
    storage: storage,
    plexHomeUserFetcher: (_) async => const [],
  );
  final activeProfileProvider = ActiveProfileProvider(
    registry: _FakeProfileRegistry(db),
    plexHome: plexHome,
    connections: connectionRegistry,
    profileConnections: profileConnectionRegistry,
    jellyfinPublicUsers: JellyfinPublicUsersService(
      connections: connectionRegistry,
      storage: storage,
      publicUserFetcher: (_) async => const [],
    ),
    storage: storage,
  );
  final discoverProvider = DiscoverProvider(
    multiServerProvider,
    hiddenLibrariesProvider,
    librariesProvider,
    isProfileBinding: () => activeProfileProvider.isBinding,
  );
  final seerrProvider = _ConfiguredSeerrProvider(
    registry: RequestServiceRegistry(db),
    profileRegistry: ProfileRequestServiceRegistry(db),
  );
  final seasonal = _FakeSeasonalContentProvider();
  final watchedCache = DiscoverWatchedCache(multiServerProvider);

  addTearDown(() async {
    discoverProvider.dispose();
    seerrProvider.dispose();
    seasonal.dispose();
    activeProfileProvider.dispose();
    companionRemoteProvider.dispose();
    librariesProvider.dispose();
    hiddenLibrariesProvider.dispose();
    multiServerProvider.dispose();
    await plexHome.dispose();
    await db.close();
  });

  await tester.pumpWidget(
    TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
          ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hiddenLibrariesProvider),
          ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
          ChangeNotifierProvider<CompanionRemoteProvider>.value(value: companionRemoteProvider),
          ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfileProvider),
          ChangeNotifierProvider<DiscoverProvider>.value(value: discoverProvider),
          ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
          ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
          ChangeNotifierProvider<DiscoverWatchedCache>.value(value: watchedCache),
          ChangeNotifierProvider<SeasonalContentProvider?>.value(value: seasonal),
        ],
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: MainScreenFocusScope(
              focusSidebar: () {},
              focusContent: () {},
              isSidebarFocused: false,
              sideNavigationWidth: SideNavigationRailState.expandedWidth,
              reservedSideNavigationWidth: SideNavigationRailState.tvCollapsedWidth,
              foregroundLeft: 0,
              foregroundWidth: 1280,
              viewportWidth: 1280,
              child: const DiscoverScreen(),
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

DiscoverMediaItem _discoverItem(int id, String title) =>
    DiscoverMediaItem(tmdbId: id, title: title, mediaType: DiscoverMediaKind.movie);

class _ConfiguredSeerrProvider extends SeerrProvider {
  _ConfiguredSeerrProvider({required super.registry, required super.profileRegistry});

  @override
  bool get isConfigured => true;

  @override
  List<DiscoverMediaItem> get trendingMovies => [_discoverItem(1, 'Trending one')];
}

class _FakeSeasonalContentProvider extends SeasonalContentProvider {
  @override
  List<SeasonalTitles> get titles => [
    SeasonalTitles(
      Season.halloween,
      library: [
        MediaItem(
          id: 'addams',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: 'The Addams Family',
          serverId: 'server_1',
        ),
      ],
      toRequest: [_discoverItem(2, 'Hocus Pocus 3')],
    ),
  ];

  @override
  void ensureFresh() {}

  @override
  Future<void> refresh() async {}
}

class _FakeMediaServerClient implements MediaServerClient {
  final List<MediaHub> hubs;
  final List<MediaItem> continueWatching;

  _FakeMediaServerClient({required this.hubs, this.continueWatching = const []});

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;

  @override
  Future<List<MediaItem>> fetchContinueWatching({int? count = 20}) async => continueWatching;

  @override
  Future<List<MediaHub>> fetchGlobalHubs({int limit = defaultHubPreviewLimit, bool includePlaybackHubs = true}) async =>
      hubs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileRegistry extends ProfileRegistry {
  _FakeProfileRegistry(super.db);

  @override
  Stream<List<Profile>> watchProfiles() => Stream.value(const []);

  @override
  Future<List<Profile>> list() async => const [];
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

class _ConnectedCompanionRemote extends CompanionRemoteProvider {
  @override
  bool get isConnected => true;
}
