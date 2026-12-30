import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/widgets/media_detail/detail_pill_chip.dart';
import 'package:scrunchee/widgets/collapsible_text.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/focusable_action_bar.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/models/scrob/scrob_rating.dart';
import 'package:scrunchee/models/scrob/scrob_watcher.dart';
import 'package:scrunchee/providers/scrob_profile_provider.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';
import 'package:scrunchee/providers/scrob_recommendations_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/providers/trakt_comments_provider.dart';
import 'package:scrunchee/providers/trakt_recommendations_provider.dart';
import 'package:scrunchee/screens/discovery/request_detail_screen.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/widgets/fitting_title_text.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';
import 'package:scrunchee/widgets/tv_spotlight_background.dart';

import '../../test_helpers/prefs.dart';

/// BACKLOG-Y9 phase 2 (2026-09-20) dropped `RequestDetailScreen`'s separate
/// TV layout entirely, rendering the exact same build path as phone/desktop
/// — the right call at the time, since no shared spotlight-hero-+-rail
/// engine existed yet to build a real TV screen on without duplicating the
/// old `TvBrowseRail`. BACKLOG-Y11 (2026-09-23) reinstated a real TV screen
/// now that one does (`TvSpotlightBackground`/`HubRowList`, the same shared
/// engine Library/Home's TV screens use) — these tests now pin down the
/// opposite of what they used to: TV renders that shared spotlight/rail
/// engine, non-TV does not.
/// A connected Scrob with nothing rated, so the Friends rail shows just your Rate tile.
class _ConnectedScrobRatings extends ScrobRatingsProvider {
  @override
  bool get isAvailable => false;

  @override
  bool get isConnected => true;

  @override
  Future<ScrobRatingsForTitle> ratingsFor({required int tmdbId, required bool isShow, int? seasonNumber}) async =>
      const ScrobRatingsForTitle();

  @override
  Future<ScrobRating?> ownRatingFor({required int tmdbId, required bool isShow, int? seasonNumber}) async => null;

  @override
  Future<List<ScrobWatcher>> watchersFor({required int tmdbId, required bool isShow}) async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });

  SeerrProvider buildTestSeerrProvider() {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    return SeerrProvider(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));
  }

  Widget wrap(
    Widget child,
    SeerrProvider seerr, {
    DiscoverWatchedCache? watchedCache,
    ScrobRatingsProvider? scrobRatings,
    TargetPlatform? platform,
  }) {
    return MultiProvider(
      providers: [
        if (scrobRatings != null) ChangeNotifierProvider<ScrobRatingsProvider?>.value(value: scrobRatings),
        if (watchedCache != null) ChangeNotifierProvider<DiscoverWatchedCache>.value(value: watchedCache),
        ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
        ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
        ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
        ChangeNotifierProvider<TraktCommentsProvider>.value(value: TraktCommentsProvider()),
        ChangeNotifierProvider<ScrobProfileProvider>.value(value: ScrobProfileProvider()),
      ],
      child: MaterialApp(
        theme: monoTheme(dark: true).copyWith(platform: platform),
        home: child,
      ),
    );
  }

  const item = DiscoverMediaItem(tmdbId: 42, title: 'A Movie', mediaType: DiscoverMediaKind.movie);

  testWidgets('on TV, renders the shared TvSpotlightBackground/HubRowList screen, not the phone/desktop layout', (
    tester,
  ) async {
    TvDetectionService.debugSetTVOverride(true);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr));
    await tester.pumpAndSettle();

    expect(find.text('A Movie'), findsOneWidget);
    // BACKLOG-Y11: the real TV-only spotlight hero — the same shared widget
    // Library/Home's TV screens use, not a bespoke Discovery-only hero.
    expect(find.byType(TvSpotlightBackground), findsOneWidget);
    // No hubs on a bare item with no detail/similar fetched yet (this test
    // doesn't wait for the async detail load) — the rail itself only
    // mounts once a hub exists, so its absence here isn't assertable;
    // CustomScrollView (the non-TV scaffold) not existing is what actually
    // distinguishes the two screens.
    expect(find.byType(CustomScrollView), findsNothing);
  });

  testWidgets('TV: with Scrob connected, a Friends star in the button row, as on Library (2026-11-07)', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final scrob = _ConnectedScrobRatings();
    addTearDown(scrob.dispose);

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr, scrobRatings: scrob));
    await tester.pumpAndSettle();

    final friends = find.descendant(
      of: find.byType(FocusableActionBar),
      matching: find.byTooltip(t.trakt.friendsActivitySectionTitle),
    );
    expect(friends, findsOneWidget);
    expect(
      find.descendant(
        of: friends,
        matching: find.byWidgetPredicate((w) => w is AppIcon && w.icon == Symbols.star_rounded),
      ),
      findsOneWidget,
    );

    // Without Scrob (and no Trakt friends) there is no Friends row to jump to, so no star.
    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr));
    await tester.pumpAndSettle();
    expect(find.byTooltip(t.trakt.friendsActivitySectionTitle), findsNothing);
  });

  testWidgets('desktop: with Scrob connected, the Friends star is in the button row, as on TV (2026-11-07)', (
    tester,
  ) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final scrob = _ConnectedScrobRatings();
    addTearDown(scrob.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ScrobRatingsProvider?>.value(value: scrob),
          ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
          ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
          ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
          ChangeNotifierProvider<TraktCommentsProvider>.value(value: TraktCommentsProvider()),
          ChangeNotifierProvider<ScrobProfileProvider>.value(value: ScrobProfileProvider()),
        ],
        child: MaterialApp(
          theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.windows),
          home: const RequestDetailScreen(item: item),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final friends = find.descendant(
      of: find.byType(FocusableActionBar),
      matching: find.byTooltip(t.trakt.friendsActivitySectionTitle),
    );
    expect(friends, findsOneWidget);
    expect(
      find.descendant(
        of: friends,
        matching: find.byWidgetPredicate((w) => w is AppIcon && w.icon == Symbols.star_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('phone: with Scrob connected, the Friends star is in the ⋮ menu, like Comments (2026-11-07)', (
    tester,
  ) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final scrob = _ConnectedScrobRatings();
    addTearDown(scrob.dispose);

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr, scrobRatings: scrob));
    await tester.pumpAndSettle();

    // Not one of the row's own buttons on a phone…
    expect(
      find.descendant(
        of: find.byType(FocusableActionBar),
        matching: find.byWidgetPredicate((w) => w is AppIcon && w.icon == Symbols.star_rounded),
      ),
      findsNothing,
    );
    // …but listed in the ⋮ menu (the rail's own "Friends" heading is the other match).
    final before = find.text(t.trakt.friendsActivitySectionTitle).evaluate().length;
    await tester.tap(find.byTooltip(t.tooltips.moreOptions));
    await tester.pumpAndSettle();
    expect(find.text(t.trakt.friendsActivitySectionTitle), findsNWidgets(before + 1));

    // Without Scrob (and no Trakt friends) there is no Friends rail, so no entry.
    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr));
    await tester.pumpAndSettle();
    expect(find.byTooltip(t.tooltips.moreOptions), findsNothing);
  });

  // Feature 45 step 2: Cast, More Like This, Genre and Studio are built
  // once — phone/desktop's row list and TV's rail show the same rows in the
  // same order (TV only adds the social rows after them).
  testWidgets('phone/desktop and TV build the same detail rows, in order', (tester) async {
    Future<List<String>> rowIds({required bool tv}) async {
      TvDetectionService.debugSetTVOverride(tv);
      final seerr = _DetailSeerr(AppDatabase.forTesting(NativeDatabase.memory()));
      addTearDown(seerr.dispose);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(wrap(RequestDetailScreen(key: ValueKey(tv), item: item), seerr));
      await tester.pumpAndSettle();
      final list = tester.widget<HubRowList>(find.byType(HubRowList));
      expect(list.spotlight, tv);
      return list.hubs.map((h) => h.id).toList();
    }

    final phone = await rowIds(tv: false);
    expect(phone, hasLength(4));
    expect(phone.first, 'discover-tv-cast');
    expect(phone[1], startsWith('discover-related:'));

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    expect((await rowIds(tv: true)).take(phone.length).toList(), phone);
  });

  // UI-03: Discovery's facts are Library's pills ("2h 11min"), not a grey
  // "1946 • 131 min • Released" line; the overview folds like Library's.
  testWidgets('phone: the same fact pills and folded overview as Library', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = _FactsSeerr(AppDatabase.forTesting(NativeDatabase.memory()));
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const RequestDetailScreen(item: _FactsSeerr.film), seerr));
    await tester.pumpAndSettle();

    for (final pill in ['1946', 'U', '2h 11min', 'Drama']) {
      expect(find.widgetWithText(DetailPillChip, pill), findsOneWidget, reason: pill);
    }
    expect(find.textContaining(' • '), findsNothing);
    expect(find.textContaining('Released'), findsNothing);
    expect(find.byType(CollapsibleText), findsOneWidget);
  });

  testWidgets('off TV, renders the phone/desktop CustomScrollView layout, not the TV spotlight screen', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr));
    await tester.pumpAndSettle();

    expect(find.text('A Movie'), findsOneWidget);
    expect(find.byType(FocusableActionBar), findsOneWidget);
    expect(find.byType(TvSpotlightBackground), findsNothing);
    expect(find.byType(HubRowList), findsNothing);
    expect(find.byType(CustomScrollView), findsOneWidget);
  });

  // UI-13: as on Library, the mouse shows a label below a button and moves nothing.
  testWidgets('desktop: hovering a button of the row moves none of them', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    tester.view.physicalSize = const Size(2560, 1440);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final manager = MultiServerManager();
    final cache = DiscoverWatchedCache(MultiServerProvider(manager, DataAggregationService(manager)));
    final scrob = _ConnectedScrobRatings();
    addTearDown(scrob.dispose);

    await tester.pumpWidget(
      wrap(
        const RequestDetailScreen(item: item),
        seerr,
        watchedCache: cache,
        scrobRatings: scrob,
        platform: TargetPlatform.windows,
      ),
    );
    await tester.pumpAndSettle();

    final icons = [Symbols.add_rounded, Symbols.visibility_off_rounded, Symbols.star_rounded];
    final labels = [t.seerr.request, t.mediaMenu.notInterested, t.trakt.friendsActivitySectionTitle];
    final bar = find.byType(FocusableActionBar);
    List<Rect> places() => [
      for (final data in icons) tester.getRect(find.descendant(of: bar, matching: find.byIcon(data))),
    ];
    final resting = places();
    final rowSize = tester.getSize(bar);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    for (var i = 0; i < icons.length; i++) {
      await mouse.moveTo(resting[i].center);
      await tester.pumpAndSettle();
      expect(places(), resting, reason: 'hovering ${labels[i]}');
      expect(tester.getSize(bar), rowSize);
      final shown = tester.widgetList<Text>(find.descendant(of: bar, matching: find.byType(Text)));
      expect(shown.map((text) => text.data ?? text.textSpan!.toPlainText()), [labels[i]]);
    }
  });

  // UI-23: Request gets its own line on an upright phone, as Play does on Library.
  for (final (name, size, stacked) in [
    ('upright puts Request on its own line', const Size(360, 800), true),
    ('on its side keeps one line', const Size(800, 360), false),
  ]) {
    testWidgets('phone $name', (tester) async {
      TvDetectionService.debugSetTVOverride(false);
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      addTearDown(() => PlatformDetector.debugSetIsDesktopOSOverride(null));
      tester.view.physicalSize = size * 2.75;
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final seerr = buildTestSeerrProvider();
      addTearDown(seerr.dispose);
      final manager = MultiServerManager();
      final cache = DiscoverWatchedCache(MultiServerProvider(manager, DataAggregationService(manager)));

      await tester.pumpWidget(
        wrap(
          const RequestDetailScreen(
            item: DiscoverMediaItem(
              tmdbId: 43,
              title: 'Posterful',
              posterPath: '/p.jpg',
              mediaType: DiscoverMediaKind.movie,
            ),
          ),
          seerr,
          watchedCache: cache,
        ),
      );
      await tester.pumpAndSettle();

      final request = tester.getCenter(find.text(t.seerr.request));
      final other = tester.getCenter(find.byIcon(Symbols.visibility_off_rounded));
      if (stacked) {
        expect(other.dy, greaterThan(request.dy + 40));
      } else {
        expect(other.dy, moreOrLessEquals(request.dy, epsilon: 1));
      }
    });
  }

  // Feature 53 test feedback (2026-10-19): on phone the hero's title is
  // centred like Library's; on desktop it is left-aligned (TV-style).
  const posterItem = DiscoverMediaItem(
    tmdbId: 43,
    title: 'Posterful',
    posterPath: '/p.jpg',
    mediaType: DiscoverMediaKind.movie,
  );

  FittingTitleText titleOf(WidgetTester tester) => tester.widget<FittingTitleText>(
    find.ancestor(of: find.text('Posterful'), matching: find.byType(FittingTitleText)),
  );

  testWidgets('phone: the hero title is centred', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: posterItem), seerr));
    await tester.pumpAndSettle();

    expect(titleOf(tester).alignment, Alignment.center);
    expect(titleOf(tester).textAlign, TextAlign.center);
  });

  testWidgets('desktop: the hero title is left-aligned', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
          ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
          ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
          ChangeNotifierProvider<TraktCommentsProvider>.value(value: TraktCommentsProvider()),
          ChangeNotifierProvider<ScrobProfileProvider>.value(value: ScrobProfileProvider()),
        ],
        child: MaterialApp(
          theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.windows),
          home: const RequestDetailScreen(item: posterItem),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(titleOf(tester).alignment, Alignment.centerLeft);
  });

  testWidgets('BACKLOG-Y4 phase 4: the non-TV action row renders via the shared FocusableActionBar, '
      'and D-pad SELECT on the Request button activates it', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr));
    await tester.pumpAndSettle();

    // Only one inline action (Request) is possible from this bare item —
    // no library match, no trailer, not a Trakt recommendation — but that's
    // enough to confirm the row now renders through FocusableActionBar
    // instead of the old hand-chained Row of FocusableButtons.
    expect(find.byType(FocusableActionBar), findsOneWidget);
    final requestButton = find.byTooltip(t.seerr.request);
    expect(requestButton, findsOneWidget);

    final focusNode = Focus.of(tester.element(requestButton));
    focusNode.requestFocus();
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    // Not asserting the request actually completed (needs a live Seerr
    // connection this bare provider doesn't have) — just that SELECT was
    // actually delivered to the button through FocusableActionBar's own
    // key handling, not swallowed.
    expect(tester.takeException(), isNull);
  });

  testWidgets('Feature 46: Not interested on the detail page hides it and flips to Interested again', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final manager = MultiServerManager();
    final cache = DiscoverWatchedCache(MultiServerProvider(manager, DataAggregationService(manager)));

    await tester.pumpWidget(wrap(const RequestDetailScreen(item: item), seerr, watchedCache: cache));
    await tester.pumpAndSettle();

    // Icon-only row buttons: found by their focus node, not a Tooltip.
    final button = find.byWidgetPredicate((w) => w is Focus && w.focusNode?.debugLabel == 'not_interested_button');
    expect(button, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(cache.isNotInterested(42, isShow: false), isTrue);
    expect(find.text(t.discover.hiddenNotInterested), findsOneWidget);
    expect(find.byIcon(Symbols.visibility_rounded), findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(cache.isNotInterested(42, isShow: false), isFalse);
  });
}

/// Canned Seerr answers: a detail with cast, a genre and a studio, plus one
/// similar title.
/// A film with every fact Library would show.
class _FactsSeerr extends SeerrProvider {
  _FactsSeerr(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  static const film = DiscoverMediaItem(
    tmdbId: 1585,
    title: 'A Film',
    mediaType: DiscoverMediaKind.movie,
    year: 1946,
    overview: 'A long overview.',
  );

  @override
  Future<SeerrMediaDetail?> getMovieDetail(int tmdbId) async => const SeerrMediaDetail(
    item: film,
    runtimeMinutes: 131,
    certification: 'U',
    statusLabel: 'Released',
    genres: [SeerrGenre(id: 18, name: 'Drama')],
  );
}

class _DetailSeerr extends SeerrProvider {
  _DetailSeerr(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  static const _item = DiscoverMediaItem(tmdbId: 42, title: 'A Movie', mediaType: DiscoverMediaKind.movie);

  @override
  Future<SeerrMediaDetail?> getMovieDetail(int tmdbId) async => const SeerrMediaDetail(
    item: _item,
    genres: [SeerrGenre(id: 28, name: 'Action')],
    studios: [SeerrCompany(id: 7, name: 'A Studio')],
    cast: [SeerrCastMember(id: 1, name: 'Jane Doe', character: 'Lead')],
  );

  @override
  Future<List<DiscoverMediaItem>> fetchMovieSimilar(int tmdbId) async => const [
    DiscoverMediaItem(tmdbId: 43, title: 'Another Movie', mediaType: DiscoverMediaKind.movie),
  ];

  @override
  Future<List<DiscoverMediaItem>> fetchMovieRecommendations(int tmdbId) async => const [];
}
