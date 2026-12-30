import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/landing_context.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/screens/context_landing_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';
import 'package:scrunchee/widgets/discovery_hero_banner.dart';
import 'package:scrunchee/widgets/tv_spotlight_background.dart';

import '../test_helpers/prefs.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';
import 'package:scrunchee/media/media_item.dart';

/// Canned Seerr answers: each landing row gets titles named after it.
class _FakeSeerr extends SeerrProvider {
  _FakeSeerr(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  final List<(DiscoverMediaKind, LandingRow)> asked = [];
  SeerrPersonCredits credits = const SeerrPersonCredits();

  static DiscoverMediaItem item(int id, String title, {DiscoverMediaKind kind = DiscoverMediaKind.movie}) =>
      DiscoverMediaItem(tmdbId: id, title: title, mediaType: kind);

  int rowSize = 1;

  /// New releases' size when the row asks for the wider (one year) window.
  int? widenedNewReleases;
  final List<bool> newReleasesWidened = [];

  /// Rows held back until their completer finishes — rows arriving out of
  /// order, as on a real server.
  final Map<LandingRow, Completer<void>> gates = {};

  @override
  Future<List<DiscoverMediaItem>> fetchLandingRow(
    CatalogLanding landing,
    LandingRow row, {
    int? page,
    bool widened = false,
  }) async {
    asked.add((landing.kind, row));
    await gates[row]?.future;
    if (row == LandingRow.newReleases) newReleasesWidened.add(widened);
    final size = row == LandingRow.newReleases && widened && widenedNewReleases != null ? widenedNewReleases! : rowSize;
    if (page != null && page > 1) return const [];
    return [
      for (var i = 0; i < size; i++)
        item(row.index * 100 + i, '${row.name} ${landing.kind.name} $i', kind: landing.kind),
    ];
  }

  @override
  Future<List<SeerrCastMember>> searchPeople(String query) async => [
    const SeerrCastMember(id: 70, name: 'Someone Else'),
    SeerrCastMember(id: 7, name: query),
  ];

  @override
  Future<SeerrPersonDetail?> getPerson(int personId) async =>
      SeerrPersonDetail(id: personId, name: 'Jane Doe', biography: 'An actor.');

  @override
  Future<SeerrPersonCredits> fetchPersonCombinedCredits(int personId) async => credits;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  _FakeSeerr build() => _FakeSeerr(AppDatabase.forTesting(NativeDatabase.memory()));

  Widget wrap(Widget child, SeerrProvider seerr) => InputModeTracker(
    child: TranslationProvider(
      child: ChangeNotifierProvider<SeerrProvider>.value(
        value: seerr,
        child: MaterialApp(theme: monoTheme(dark: true), home: child),
      ),
    ),
  );

  /// The row holding D-pad focus (a row keeps focus itself and highlights
  /// its remembered poster — the first, on a fresh page).
  String? focusedRow() => FocusManager.instance.primaryFocus?.debugLabel;

  List<String> hubIds(WidgetTester tester) =>
      tester.widget<HubRowList>(find.byType(HubRowList)).hubs.map((MediaHub h) => h.id).toList();

  const genre = CatalogLanding(title: 'Action', kind: DiscoverMediaKind.movie, genreId: 28);

  testWidgets('a genre page shows its four catalog rows in order, with the blurb', (tester) async {
    final seerr = build();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();

    expect(hubIds(tester), ['landing:popular', 'landing:topRated', 'landing:newReleases', 'landing:comingSoon']);
    expect(find.text('Action'), findsWidgets);
  });

  testWidgets('TV renders exactly the same rows as phone/desktop (BACKLOG-Y40)', (tester) async {
    final phone = build();
    addTearDown(phone.dispose);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), phone));
    await tester.pumpAndSettle();
    final phoneRows = hubIds(tester);

    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    final tv = build();
    addTearDown(tv.dispose);
    await tester.pumpWidget(wrap(const ContextLandingScreen(key: ValueKey('tv'), landing: genre), tv));
    await tester.pumpAndSettle();

    expect(tester.widget<HubRowList>(find.byType(HubRowList)).spotlight, isTrue);
    expect(hubIds(tester), phoneRows);
  });

  // Feature 44 TV (2026-10-17): the hero is the page's own info and doesn't
  // follow the focused card.
  testWidgets('TV: the hero is the page itself, no row reports focus to it, posters carry titles', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    final seerr = build();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();

    expect(tester.widget<TvSpotlightBackground>(find.byType(TvSpotlightBackground)).item?.title, 'Action');
    expect(tester.widget<HubRowList>(find.byType(HubRowList)).onFocusedItemChanged, isNull);
    expect(tester.widget<HubRowList>(find.byType(HubRowList)).showsCaption, isTrue);
  });

  // Feature 49 TV (2026-10-17): rows land one by one; focus went to
  // whichever landed first and was lost when an earlier row arrived above it.
  // BACKLOG-AA50: desktop scrolls but looks like TV — the page's own info
  // top-left over a fixed backdrop, with no extra Popular banner.
  testWidgets('desktop: scrolling page with the TV-style header, no extra Popular banner', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(2560, 1440);
    addTearDown(tester.view.reset);
    final seerr = build();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      InputModeTracker(
        child: TranslationProvider(
          child: ChangeNotifierProvider<SeerrProvider>.value(
            value: seerr,
            child: MaterialApp(
              theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.windows),
              home: const ContextLandingScreen(landing: genre),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backdrop = tester.widget<TvSpotlightBackground>(find.byType(TvSpotlightBackground));
    expect(backdrop.item?.title, 'Action');
    expect(backdrop.showInfo, isFalse);
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.byType(DiscoveryHeroBanner), findsNothing);
  });

  testWidgets('TV: the first poster of the first row has focus even when a later row lands first', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    final popular = Completer<void>();
    final seerr = build()
      ..rowSize = 3
      ..gates[LandingRow.popular] = popular;
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const SizedBox.shrink(), seerr));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();
    popular.complete();
    await tester.pumpAndSettle();

    expect(focusedRow(), 'generic_hub_row_landing:popular');
  });

  // Feature 49 TV (2026-10-17, real Shield log #142): focus landed on the
  // first row, then a later row arriving rebuilt every row (row keys were
  // by position) and focus vanished — no highlight until two presses.
  testWidgets('TV: focus stays on the first row when later rows arrive after it', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    final topRated = Completer<void>();
    final comingSoon = Completer<void>();
    final seerr = build()
      ..rowSize = 3
      ..gates[LandingRow.topRated] = topRated
      ..gates[LandingRow.comingSoon] = comingSoon;
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const SizedBox.shrink(), seerr));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();
    expect(focusedRow(), 'generic_hub_row_landing:popular');

    topRated.complete();
    await tester.pumpAndSettle();
    comingSoon.complete();
    await tester.pumpAndSettle();

    expect(hubIds(tester), ['landing:popular', 'landing:topRated', 'landing:newReleases', 'landing:comingSoon']);
    expect(focusedRow(), 'generic_hub_row_landing:popular');
  });

  testWidgets('TV: the first poster of the first row has focus once rows load', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    final seerr = build()..rowSize = 3;
    addTearDown(seerr.dispose);
    // The remote is already in use when the page opens.
    await tester.pumpWidget(wrap(const SizedBox.shrink(), seerr));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();

    expect(focusedRow(), 'generic_hub_row_landing:popular');
  });

  testWidgets('a streaming platform has no Coming soon row', (tester) async {
    final seerr = build();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        const ContextLandingScreen(
          landing: CatalogLanding(title: 'Netflix', kind: DiscoverMediaKind.tv, watchProviderId: 8),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    expect(hubIds(tester), ['landing:popular', 'landing:topRated', 'landing:newReleases']);
  });

  testWidgets('a person page ranks Known for by votes and splits movies, TV and crew', (tester) async {
    final seerr = build()
      ..credits = SeerrPersonCredits(
        cast: [
          SeerrPersonCredit(item: _FakeSeerr.item(1, 'Small film'), voteCount: 10),
          SeerrPersonCredit(item: _FakeSeerr.item(2, 'Big film'), voteCount: 9000),
          SeerrPersonCredit(item: _FakeSeerr.item(3, 'A show', kind: DiscoverMediaKind.tv), voteCount: 500),
        ],
        crew: [SeerrPersonCredit(item: _FakeSeerr.item(4, 'Directed film'), voteCount: 50, job: 'Director')],
      );
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(const ContextLandingScreen(landing: PersonLanding(title: 'Jane Doe', tmdbPersonId: 7)), seerr),
    );
    await tester.pumpAndSettle();

    expect(hubIds(tester), ['landing:knownFor', 'landing:movies', 'landing:tv', 'landing:crew']);
    final knownFor = tester.widget<HubRowList>(find.byType(HubRowList)).hubs.first.items.map((i) => i.title);
    expect(knownFor.first, 'Big film');
    expect(find.text('An actor.'), findsOneWidget);
  });

  testWidgets('a Library chip with no TMDB match and no library slice says so', (tester) async {
    final seerr = build();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        const ContextLandingScreen(
          landing: CatalogLanding(title: 'Obscure', kind: DiscoverMediaKind.movie),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(t.landing.empty), findsOneWidget);
    expect(seerr.asked, isEmpty);
  });

  // BACKLOG-AA39: the page hands each row everything it loaded; the row
  // itself stops at the row length (default 10) and keeps View All.
  testWidgets('rows show the row length of titles and keep View All', (tester) async {
    final seerr = build()..rowSize = 20;
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();
    final list = tester.widget<HubRowList>(find.byType(HubRowList));
    expect(list.hubs.first.items, hasLength(20));
    expect(tester.state<GenericHubRowState<MediaItem>>(find.byType(GenericHubRow<MediaItem>).first).itemCount, 11);
    expect(list.onViewAllForHub!(list.hubs.first), isNotNull);
  });

  // Real-device report 2026-10-17: a Library cast tap showed only "In your
  // library" — the Discovery rows were dropped before the TMDB id resolved.
  testWidgets('a Library person gets the Discovery rows once their TMDB id resolves', (tester) async {
    final seerr = build()
      ..credits = SeerrPersonCredits(cast: [SeerrPersonCredit(item: _FakeSeerr.item(2, 'Big film'), voteCount: 9000)]);
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        const ContextLandingScreen(
          landing: PersonLanding(title: 'Jane Doe', libraryPersonId: 'jf-person-1', serverId: 'server-1'),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    expect(hubIds(tester), containsAllInOrder(['landing:knownFor', 'landing:movies']));
  });

  testWidgets('a New releases row with few titles in 120 days looks back a year', (tester) async {
    final seerr = build()
      ..rowSize = 1
      ..widenedNewReleases = 8;
    addTearDown(seerr.dispose);
    await tester.pumpWidget(wrap(const ContextLandingScreen(landing: genre), seerr));
    await tester.pumpAndSettle();

    expect(seerr.newReleasesWidened, containsAllInOrder([false, true]));
    final hub = tester
        .widget<HubRowList>(find.byType(HubRowList))
        .hubs
        .firstWhere((h) => h.id == 'landing:newReleases');
    expect(hub.items.length, 8);
  });
}
