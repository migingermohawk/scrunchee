import 'dart:async';
import 'package:drift/native.dart';
import 'package:scrunchee/utils/external_ids.dart';
import 'package:scrunchee/widgets/media_detail/detail_pill_chip.dart';
import 'package:scrunchee/media/ids.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/focusable_action_bar.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/library_query.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_role.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/providers/download_provider.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/watch_state_store.dart';
import 'package:scrunchee/screens/media_detail_screen.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/download_manager_service.dart';
import 'package:scrunchee/services/download_storage_service.dart';
import 'package:scrunchee/services/jellyfin_api_cache.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/plex_api_cache.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/tag_rules.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/layout_constants.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/utils/watch_state_notifier.dart';
import 'package:scrunchee/widgets/episode_card.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';
import 'package:provider/provider.dart';

import '../test_helpers/prefs.dart';
import '../test_helpers/profile_navigation.dart';

/// Android TV shows the Download action on detail screens, so every harness
/// needs a [DownloadProvider] above the screen (the Apple TV stand-in these
/// tests used until BACKLOG-AA43 hid that button).
Future<void> _pumpWithDownloads(WidgetTester tester, Widget widget) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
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
    await db.close();
  });
  await tester.pumpWidget(ChangeNotifierProvider<DownloadProvider>.value(value: downloadProvider, child: widget));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    TvDetectionService.debugSetTVOverride(true);
    LocaleSettings.setLocaleSync(AppLocale.en);
    // _loadTrailer reads Provider<SeerrProvider>, which these tests don't
    // wire up (they're not testing trailer loading) — disable trailers so
    // it never runs instead of threading a SeerrProvider through every
    // harness in this file.
    final settingsService = await SettingsService.getInstance();
    await settingsService.write(SettingsService.showTrailers, false);
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });

  testWidgets('TV detail scales fallback title to fit logo bounds', (tester) async {
    await SettingsService.getInstance();
    // Was 800x480. BACKLOG-Y9 phase 3.2: this movie has no TV rail hubs at
    // all, and the rail's own reserved height for that case dropped from a
    // synchronous placeholder (TvBrowseRailLayout's own empty-rail formula)
    // to a real 0 (HubRowList simply isn't built when there are no hubs) —
    // a deliberate improvement, not a regression (see media_detail_screen.dart's
    // own comment on rawRailHeight): the foreground title/description box
    // now correctly gets *more* room in this case instead of reserving
    // space for a rail that will never render. 480 no longer squeezes this
    // box tightly enough to need shrinking at all; 260 does, so this still
    // genuinely exercises the shrink-to-fit path it's named for.
    tester.view.physicalSize = const Size(800, 260);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const title = 'The Surprisingly Long Movie Title That Needs Two Whole Lines';
    final movie = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: title,
      summary: 'A compact viewport should make the fallback title shrink before it can overlap the detail text.',
    );

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();

    final titleText = tester.widget<Text>(find.text(title));
    final baseFontSize = 56 * TvLayoutConstants.scaleForSize(const Size(800, 260));
    expect(titleText.style?.fontSize, isNotNull);
    expect(titleText.style!.fontSize!, lessThan(baseFontSize));
  });

  // Real device report (2026-09-20): on a genuinely tight box, the
  // height-budget loop guaranteed the logo's own minimum was respected (or
  // dropped to 0) but never verified metadata + description + the action
  // row themselves actually fit — the action row (Play button, and on TV
  // the *only* entry point to comments/scrob ratings) could silently clip
  // off the bottom of the screen in a release build. This viewport is
  // small enough that even a single description line doesn't fit alongside
  // metadata + the action row once the logo is fully dropped, so it only
  // passes once description lines are allowed to shrink all the way to 0
  // to protect the row.
  testWidgets('TV detail never clips the action row off-screen, even when very tight on height', (tester) async {
    await SettingsService.getInstance();
    tester.view.physicalSize = const Size(800, 124);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final movie = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: 'Tight Box Movie',
      summary: 'A summary long enough to compete hard for the same tight vertical space budget as the action row.',
    );

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();

    final actionBar = find.byType(FocusableActionBar);
    expect(actionBar, findsOneWidget);
    final visibleHeight = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(actionBar).dy, lessThanOrEqualTo(visibleHeight));
  });

  testWidgets('TV detail reveals without waiting for directional input', (tester) async {
    await SettingsService.getInstance();

    final movie = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: 'Idle Reveal Movie',
      summary: 'The detail foreground should appear without needing a D-pad frame.',
    );

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );

    final revealGate = find.byWidgetPredicate(
      (widget) => widget is AnimatedOpacity && widget.duration == const Duration(milliseconds: 160),
      description: 'TV detail reveal AnimatedOpacity',
    );
    expect(revealGate, findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(revealGate).opacity, 0);

    await tester.pump();

    expect(tester.widget<AnimatedOpacity>(revealGate).opacity, 1);
  });

  testWidgets('TV detail shows Rotten Tomatoes rating badge in metadata line', (tester) async {
    await SettingsService.getInstance();
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const movie = MediaItem.plex(
      id: 'movie_1',
      kind: MediaKind.movie,
      title: 'Rotten Tomatoes Movie',
      summary: 'The TV detail metadata line should use the rating source badge.',
      rating: 6.2,
      ratingImage: 'rottentomatoes://image.rating.ripe',
    );

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('62%'), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.textContaining('★ 6.2', findRichText: true), findsNothing);
  });

  // UI-09: the fact line ends with "…" instead of being cut mid-word, and each genre is its own
  // chip, so a wrapped list never ends a line with a bullet.
  testWidgets('TV detail fact line is one line that ends with an ellipsis; one chip per genre', (tester) async {
    await SettingsService.getInstance();
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const movie = MediaItem.plex(
      id: 'movie_1',
      kind: MediaKind.movie,
      title: 'Long Facts Movie',
      summary: 'A movie.',
      contentRating: 'PG',
      durationMs: 5820000,
      year: 2019,
      genres: ['Family', 'Comedy', 'Animation', 'Adventure', 'Fantasy'],
    );

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final factLine = tester.widget<RichText>(
      find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('2019')).first,
    );
    expect(factLine.maxLines, 1);
    expect(factLine.overflow, TextOverflow.ellipsis);
    for (final genre in movie.genres!) {
      expect(
        find.descendant(of: find.byType(DetailPillChip), matching: find.text(genre)),
        findsOneWidget,
        reason: genre,
      );
    }
    expect(find.textContaining('Family  •', findRichText: true), findsNothing);
  });

  testWidgets('TV detail falls back to Rotten Tomatoes audience rating in metadata line', (tester) async {
    await SettingsService.getInstance();
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const movie = MediaItem.plex(
      id: 'movie_1',
      kind: MediaKind.movie,
      title: 'Audience Rating Movie',
      summary: 'The TV detail metadata line should use the available audience source badge.',
      audienceRating: 8.7,
      audienceRatingImage: 'rottentomatoes://image.rating.upright',
    );

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('87%'), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('TV detail defaults to first regular season when specials precede it', (tester) async {
    await SettingsService.getInstance();

    final show = MediaItem(
      id: 'show_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.show,
      title: 'The Show',
      serverId: 'server_1',
      serverName: 'Server',
    );
    final specials = MediaItem(
      id: 'season_0',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Specials',
      index: 0,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final season1 = MediaItem(
      id: 'season_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 1',
      index: 1,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final specialEpisode = MediaItem(
      id: 'episode_special_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Special 1',
      index: 1,
      parentId: specials.id,
      parentIndex: specials.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode1 = MediaItem(
      id: 'episode_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 1',
      index: 1,
      parentId: season1.id,
      parentIndex: season1.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );

    final descendantsCompleter = Completer<List<MediaItem>>();
    final client = _FakeMediaServerClient(
      show: show,
      childrenByParent: {
        show.id: [specials, season1],
        specials.id: [specialEpisode],
        season1.id: [episode1],
      },
      pendingPlayableDescendants: descendantsCompleter.future,
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: ChangeNotifierProvider<MultiServerProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: withProfileNavigationScope(
              child: SizedBox(width: 1280, height: 720, child: MediaDetailScreen(metadata: show)),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Season 1'), findsOneWidget);
    // Not findsNothing for 'Specials': BACKLOG-Y9 phase 3.2 migrated this
    // rail from TvBrowseRail's lazy ListView.builder (only nearby hubs
    // built) to HubRowList's plain Column (every hub built, non-active
    // ones just visually clipped) — the Specials hub's header legitimately
    // exists in the tree now, off-screen. What actually matters — season 1
    // being the *active*/focused one, not specials — is what the other two
    // assertions here (Season 1's header, S1E1's episode content) already
    // confirm.
    expect(find.text('Play S1E1'), findsOneWidget);
  });

  testWidgets('TV detail summary uses light theme foreground color', (tester) async {
    await SettingsService.getInstance();
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const summary = 'Light theme detail text should stay readable.';
    final movie = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: 'Readable Movie',
      summary: summary,
    );
    final theme = monoTheme(dark: false);

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: MaterialApp(
          theme: theme,
          home: withProfileNavigationScope(child: MediaDetailScreen(metadata: movie)),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final summaryText = tester.widget<Text>(find.text(summary));
    expect(summaryText.style?.color, theme.colorScheme.onSurface.withValues(alpha: 0.78));
  });

  testWidgets('TV detail shows every season tab and prefetches adjacent first page', (tester) async {
    await SettingsService.getInstance();

    final show = MediaItem(
      id: 'show_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.show,
      title: 'The Show',
      serverId: 'server_1',
      serverName: 'Server',
    );
    final season1 = MediaItem(
      id: 'season_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 1',
      index: 1,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final season2 = MediaItem(
      id: 'season_2',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 2',
      index: 2,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode1 = MediaItem(
      id: 'episode_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 1',
      index: 1,
      parentId: season1.id,
      parentIndex: season1.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode2 = MediaItem(
      id: 'episode_2',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 2',
      index: 1,
      parentId: season2.id,
      parentIndex: season2.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );

    final client = _FakeMediaServerClient(
      show: show,
      childrenByParent: {
        show.id: [season1, season2],
        season1.id: [episode1],
        season2.id: [episode2],
      },
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: ChangeNotifierProvider<MultiServerProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: withProfileNavigationScope(
              child: SizedBox(width: 1280, height: 720, child: MediaDetailScreen(metadata: show)),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Every season tab is derived from the season list, so both appear
    // immediately. TV warms only the selected first page plus the adjacent first
    // page; it still does not walk the whole show or load page 2+.
    expect(find.text('Season 1'), findsOneWidget);
    expect(find.text('Season 2'), findsOneWidget);
    expect(client.childrenPageCalls.map((call) => call.parentId), containsAll([season1.id, season2.id]));
    expect(client.childrenPageCalls.every((call) => call.start == 0 && call.size == 200), isTrue);
  });

  testWidgets('TV detail keeps every season tab when a season episode load fails', (tester) async {
    await SettingsService.getInstance();

    final show = MediaItem(
      id: 'show_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.show,
      title: 'The Show',
      serverId: 'server_1',
      serverName: 'Server',
    );
    final season1 = MediaItem(
      id: 'season_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 1',
      index: 1,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final season2 = MediaItem(
      id: 'season_2',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 2',
      index: 2,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode1 = MediaItem(
      id: 'episode_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 1',
      index: 1,
      parentId: season1.id,
      parentIndex: season1.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode2 = MediaItem(
      id: 'episode_2',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 2',
      index: 1,
      parentId: season2.id,
      parentIndex: season2.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );

    final client = _FakeMediaServerClient(
      show: show,
      childrenByParent: {
        show.id: [season1, season2],
        season1.id: [episode1],
        season2.id: [episode2],
      },
      childrenPageErrors: {season1.id: Exception('season cache failed')},
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: ChangeNotifierProvider<MultiServerProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: withProfileNavigationScope(
              child: SizedBox(width: 1280, height: 720, child: MediaDetailScreen(metadata: show)),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Season 1'), findsOneWidget);
    expect(find.text('Season 2'), findsOneWidget);
  });

  testWidgets('TV detail completes adjacent prefetch after focus moves to that season', (tester) async {
    await SettingsService.getInstance();

    final show = MediaItem(
      id: 'show_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.show,
      title: 'The Show',
      serverId: 'server_1',
      serverName: 'Server',
    );
    final season1 = MediaItem(
      id: 'season_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 1',
      index: 1,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final season2 = MediaItem(
      id: 'season_2',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season 2',
      index: 2,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode1 = MediaItem(
      id: 'episode_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 1',
      index: 1,
      parentId: season1.id,
      parentIndex: season1.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final episode2 = MediaItem(
      id: 'episode_2',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode 2',
      index: 1,
      parentId: season2.id,
      parentIndex: season2.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );
    final season2Completer = Completer<List<MediaItem>>();
    final client = _FakeMediaServerClient(
      show: show,
      childrenByParent: {
        show.id: [season1, season2],
        season1.id: [episode1],
      },
      childrenPageFutures: {season2.id: season2Completer.future},
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);

    await _pumpWithDownloads(
      tester,
      TranslationProvider(
        child: ChangeNotifierProvider<MultiServerProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: withProfileNavigationScope(
              child: SizedBox(width: 1280, height: 720, child: MediaDetailScreen(metadata: show)),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    tester.state<HubRowListState>(find.byType(HubRowList)).requestFocus();
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('Episode 2'), findsNothing);

    season2Completer.complete([episode2]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Episode 2'), findsOneWidget);
  });

  group('watch state freshness (phone layout)', () {
    MediaItem buildShow() => MediaItem(
      id: 'show_1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.show,
      title: 'The Show',
      leafCount: 4,
      viewedLeafCount: 0,
      serverId: 'server_1',
      serverName: 'Server',
    );

    MediaItem buildSeason(MediaItem show, int index) => MediaItem(
      id: 'season_$index',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.season,
      title: 'Season $index',
      index: index,
      leafCount: 2,
      viewedLeafCount: 0,
      parentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );

    MediaItem buildEpisode(MediaItem show, MediaItem season, int index) => MediaItem(
      id: '${season.id}_episode_$index',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.episode,
      title: 'Episode S${season.index}E$index',
      index: index,
      durationMs: 30 * 60 * 1000,
      parentId: season.id,
      parentIndex: season.index,
      grandparentId: show.id,
      serverId: show.serverId,
      serverName: show.serverName,
    );

    final navigator = GlobalKey<NavigatorState>();

    Future<void> pumpPhoneDetail(
      WidgetTester tester,
      _FakeMediaServerClient client,
      MediaItem show, {
      String? initialSeasonId,
      int? initialSeasonIndex,
      String? initialEpisodeId,
      Size size = const Size(1100, 2400),
      bool tv = false,
      bool pushed = false,
      // Adds the tracker that puts TV into d-pad mode, so buttons draw focus.
      bool trackInput = false,
      double pixelRatio = 1,
      TargetPlatform platform = TargetPlatform.android,
    }) async {
      TvDetectionService.debugSetTVOverride(tv);
      await SettingsService.getInstance();
      tester.view.physicalSize = size * pixelRatio;
      tester.view.devicePixelRatio = pixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      PlexApiCache.initialize(db);
      JellyfinApiCache.initialize(db);
      final downloadManager = DownloadManagerService(
        database: db,
        storageService: DownloadStorageService.instance,
        clientResolver: (serverId, {clientScopeId}) => null,
      );
      downloadManager.recoveryFuture = Future<void>.value();
      final downloadProvider = DownloadProvider.forTesting(downloadManager: downloadManager, database: db);
      await downloadProvider.ensureInitialized();

      final manager = MultiServerManager()..debugRegisterClientForTesting(client);
      final multiServerProvider = MultiServerProvider(manager, DataAggregationService(manager));
      final watchStateOverlay = WatchStateStore();

      addTearDown(() async {
        watchStateOverlay.dispose();
        downloadProvider.dispose();
        downloadManager.dispose();
        multiServerProvider.dispose();
        await db.close();
      });

      final app = TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: multiServerProvider),
            ChangeNotifierProvider<DownloadProvider>.value(value: downloadProvider),
            ChangeNotifierProvider<WatchStateStore>.value(value: watchStateOverlay),
          ],
          child: pushed
              // Opened the way the app opens it: pushed, with its transition.
              ? withProfileNavigationScope(
                  child: MaterialApp(navigatorKey: navigator, theme: monoTheme(dark: true), home: const Scaffold()),
                )
              : MaterialApp(
                  theme: monoTheme(dark: true).copyWith(platform: platform),
                  home: withProfileNavigationScope(
                    child: MediaDetailScreen(
                      metadata: show,
                      initialSeasonId: initialSeasonId,
                      initialSeasonIndex: initialSeasonIndex,
                      initialEpisodeId: initialEpisodeId,
                    ),
                  ),
                ),
        ),
      );
      await tester.pumpWidget(trackInput ? InputModeTracker(child: app) : app);
      if (pushed) {
        unawaited(navigator.currentState!.push(mediaDetailRoute(metadata: show)));
        return;
      }

      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Finder episodeCardFor(String title) => find.ancestor(of: find.text(title), matching: find.byType(EpisodeCard));

    bool episodeRowWatched(WidgetTester tester, String title) {
      final card = episodeCardFor(title);
      expect(card, findsOneWidget, reason: 'episode row "$title" should be visible');
      return tester.any(find.descendant(of: card, matching: find.byIcon(Symbols.check_rounded)));
    }

    bool episodeRowHasProgress(WidgetTester tester, String title) {
      final card = episodeCardFor(title);
      expect(card, findsOneWidget, reason: 'episode row "$title" should be visible');
      return tester.any(find.descendant(of: card, matching: find.byType(LinearProgressIndicator)));
    }

    Future<void> emit(WidgetTester tester, void Function() send) async {
      send();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    // BACKLOG-X5 follow-up (2026-10-12, real-device report): on a narrow
    // phone the action row drops to its reduced set, which used to leave out
    // the media source badge - the only way into "Request a local version".
    testWidgets('narrow phone action row still shows the stream badge', (tester) async {
      final show = buildShow().copyWith(labels: const ['stream']);
      final season1 = buildSeason(show, 1);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1],
          season1.id: [buildEpisode(show, season1, 1)],
        },
      );
      await SettingsService.getInstance();
      await SettingsService.instance.write(SettingsService.showMediaSourceBadges, true);
      // The badge now comes from a tag rule (BACKLOG-AA89): none are built in.
      await SettingsService.instance.write(
        TagRules.prefFor(null),
        TagRules.encode(const [
          TagRule(id: 's', name: 'Stream', tags: ['stream'], icon: 'cloud', color: 'lightBlue'),
        ]),
      );

      await pumpPhoneDetail(tester, client, show, size: const Size(360, 800));

      expect(find.byIcon(Symbols.cloud_rounded), findsWidgets);
    });

    // Feature 45 step 2: the detail rows (Cast, More Like This, Genres,
    // Studio, Extras) are built once — phone/desktop's own row list and TV's
    // rail show the same rows in the same order; TV only adds its episode
    // rows before them and the social rows after.
    testWidgets('phone/desktop and TV build the same detail rows, in order', (tester) async {
      final show = buildShow().copyWith(
        genres: const ['Drama', 'Comedy'],
        studio: 'A Studio',
        roles: const [MediaRole(id: 'p1', tag: 'Jane Doe', role: 'Lead')],
      );
      final season1 = buildSeason(show, 1);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1],
          season1.id: [buildEpisode(show, season1, 1)],
        },
      );
      const rows = ['detail_actors', 'detail_genres', 'detail_studios'];

      await pumpPhoneDetail(tester, client, show);
      final phone = tester.widget<HubRowList>(find.byType(HubRowList)).hubs.map((h) => h.id).toList();
      expect(phone, rows);

      await tester.pumpWidget(const SizedBox());
      await pumpPhoneDetail(tester, client, show, tv: true, size: const Size(1920, 1080));
      final tvRail = tester.widget<HubRowList>(find.byType(HubRowList));
      expect(tvRail.spotlight, isTrue);
      expect(tvRail.hubs.map((h) => h.id).where(rows.contains).toList(), phone);
    });

    // SP-08: the cast row waited for "More like this", and the trailer and
    // trackers each fetched the item again for its ids.
    testWidgets('cast comes in alongside More like this; the page reads its ids from the item', (tester) async {
      final show = MediaItem(
        id: 'show_1',
        backend: MediaBackend.jellyfin,
        kind: MediaKind.show,
        title: 'The Show',
        leafCount: 4,
        viewedLeafCount: 0,
        serverId: 'server_1',
        serverName: 'Server',
        raw: const {
          'ProviderIds': {'Tmdb': '1399', 'Imdb': 'tt0944947'},
        },
      );
      final season1 = buildSeason(show, 1);
      final related = Completer<List<MediaHub>>();
      final client = _CastFakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1],
          season1.id: [buildEpisode(show, season1, 1)],
        },
        related: related.future,
        cast: const [MediaRole(id: 'p1', tag: 'Jane Doe', role: 'Lead')],
      );

      await pumpPhoneDetail(tester, client, show);

      expect(find.text('Jane Doe'), findsWidgets, reason: 'cast shows while More like this is still loading');
      expect(client.externalIdCalls, isEmpty, reason: 'ids come from the item already on the page');
      related.complete(const []);
      await tester.pump();
    });

    // SP-20: every loader's result used to redraw the whole page while it
    // was still sliding in.
    testWidgets('loader results that land while the page opens are drawn once, when it has opened', (tester) async {
      final show = buildShow().copyWith(genres: const ['Drama', 'Comedy'], studio: 'A Studio');
      final season1 = buildSeason(show, 1);
      final client = _CastFakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1],
          season1.id: [buildEpisode(show, season1, 1)],
        },
        related: Future.value(const []),
        cast: const [MediaRole(id: 'p1', tag: 'Jane Doe', role: 'Lead')],
      );
      var builds = 0;
      MediaDetailScreen.debugOnBuild = () => builds++;
      addTearDown(() => MediaDetailScreen.debugOnBuild = null);

      await pumpPhoneDetail(tester, client, show, pushed: true);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      final whileOpening = builds;
      expect(find.text('Jane Doe', skipOffstage: false), findsNothing, reason: 'not drawn yet');

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(whileOpening, 1, reason: 'only the first frame is built while the page opens');
      expect(find.text('Jane Doe'), findsWidgets, reason: 'everything shows once it has opened');
    });

    testWidgets('phone detail focuses requested season tab', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final season2 = buildSeason(show, 2);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, season2],
          season1.id: [buildEpisode(show, season1, 1)],
          season2.id: [buildEpisode(show, season2, 1)],
        },
      );

      await pumpPhoneDetail(tester, client, show, initialSeasonId: season2.id);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Episode S2E1'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'season_tab_1');
    });

    testWidgets('phone detail focuses requested episode row', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final season2 = buildSeason(show, 2);
      final episode2 = buildEpisode(show, season2, 2);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, season2],
          season1.id: [buildEpisode(show, season1, 1)],
          season2.id: [buildEpisode(show, season2, 1), episode2, buildEpisode(show, season2, 3)],
        },
      );

      await pumpPhoneDetail(
        tester,
        client,
        show,
        initialSeasonId: season2.id,
        initialSeasonIndex: season2.index,
        initialEpisodeId: episode2.id,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Episode S2E2'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'initial_episode');
    });

    testWidgets('phone detail keeps the first-episode role node when it is the target', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final season2 = buildSeason(show, 2);
      final episode1 = buildEpisode(show, season2, 1);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, season2],
          season1.id: [buildEpisode(show, season1, 1)],
          season2.id: [episode1, buildEpisode(show, season2, 2), buildEpisode(show, season2, 3)],
        },
      );

      await pumpPhoneDetail(
        tester,
        client,
        show,
        initialSeasonId: season2.id,
        initialSeasonIndex: season2.index,
        initialEpisodeId: episode1.id,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // The first row keeps _firstEpisodeFocusNode (so season-tab DOWN keeps
      // working) and the initial focus lands on that node instead.
      expect(find.text('Episode S2E1'), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'first_episode');
    });

    testWidgets('marking the show watched flips every visible episode row', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final season2 = buildSeason(show, 2);
      final episodes = [buildEpisode(show, season1, 1), buildEpisode(show, season1, 2)];
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, season2],
          season1.id: episodes,
          season2.id: [buildEpisode(show, season2, 1), buildEpisode(show, season2, 2)],
        },
      );

      await pumpPhoneDetail(tester, client, show);
      expect(episodeRowWatched(tester, 'Episode S1E1'), isFalse);
      expect(episodeRowWatched(tester, 'Episode S1E2'), isFalse);

      await emit(tester, () => WatchStateNotifier().notifyWatched(item: show, isNowWatched: true));

      expect(episodeRowWatched(tester, 'Episode S1E1'), isTrue);
      expect(episodeRowWatched(tester, 'Episode S1E2'), isTrue);
    });

    testWidgets('container mark overrides an older per-episode patch', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final episode1 = buildEpisode(show, season1, 1);
      final episode2 = buildEpisode(show, season1, 2);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, buildSeason(show, 2)],
          season1.id: [episode1, episode2],
        },
      );

      await pumpPhoneDetail(tester, client, show);

      // Seed a session patch for one episode (e.g. user toggled it earlier).
      await emit(tester, () => WatchStateNotifier().notifyWatched(item: episode1, isNowWatched: false));
      expect(episodeRowWatched(tester, 'Episode S1E1'), isFalse);

      await emit(tester, () => WatchStateNotifier().notifyWatched(item: show, isNowWatched: true));

      expect(episodeRowWatched(tester, 'Episode S1E1'), isTrue);
      expect(episodeRowWatched(tester, 'Episode S1E2'), isTrue);
    });

    // UI-06: a season's Play says which episode it starts: in progress, else first unwatched.
    testWidgets('a season page labels Play with the episode it will start', (tester) async {
      final show = buildShow();
      final season2 = buildSeason(show, 2);
      final watched = buildEpisode(show, season2, 1).copyWith(viewCount: 1);
      final unwatched = buildEpisode(show, season2, 2);
      final later = buildEpisode(show, season2, 3);

      await pumpPhoneDetail(
        tester,
        _FakeMediaServerClient(
          show: season2,
          childrenByParent: {
            season2.id: [watched, unwatched, later],
          },
        ),
        season2,
      );
      expect(find.text('Play S2E2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      final inProgress = later.copyWith(viewOffsetMs: 60 * 1000);
      await pumpPhoneDetail(
        tester,
        _FakeMediaServerClient(
          show: season2,
          childrenByParent: {
            season2.id: [watched, unwatched, inProgress],
          },
        ),
        season2,
      );
      expect(find.text('Resume S2E3 · 29 min left'), findsOneWidget);
      expect(find.byIcon(Symbols.resume_rounded), findsOneWidget);
    });

    // UI-23: the Play button says what it will do.
    group('play button label', () {
      const minute = Duration.millisecondsPerMinute;

      MediaItem buildMovie({int? offsetMs}) => MediaItem(
        id: 'movie_1',
        backend: MediaBackend.jellyfin,
        kind: MediaKind.movie,
        title: 'The Movie',
        durationMs: 90 * minute,
        viewOffsetMs: offsetMs,
        serverId: 'server_1',
        serverName: 'Server',
      );

      /// A phone: the test host is Linux, which would otherwise count as desktop.
      void asPhone() {
        PlatformDetector.debugSetIsDesktopOSOverride(false);
        addTearDown(() => PlatformDetector.debugSetIsDesktopOSOverride(null));
      }

      Future<void> pumpItem(WidgetTester tester, MediaItem item, {bool tv = false, bool trackInput = false}) async {
        await tester.pumpWidget(const SizedBox());
        await pumpPhoneDetail(
          tester,
          _FakeMediaServerClient(show: item, childrenByParent: const {}),
          item,
          tv: tv,
          trackInput: trackInput,
          size: tv ? const Size(1920, 1080) : const Size(1100, 2400),
        );
      }

      Finder playLabel(String text) => find.descendant(of: find.byType(FocusableActionBar), matching: find.text(text));

      testWidgets('a phone labels a movie at rest', (tester) async {
        asPhone();
        await pumpItem(tester, buildMovie());
        expect(playLabel('Play'), findsOneWidget);

        await pumpItem(tester, buildMovie(offsetMs: 43 * minute));
        expect(playLabel('Resume · 47 min left'), findsOneWidget);
        expect(find.byIcon(Symbols.resume_rounded), findsOneWidget);
      });

      testWidgets('desktop keeps a movie icon-only until the pointer is over it', (tester) async {
        await pumpItem(tester, buildMovie(offsetMs: 43 * minute));
        expect(playLabel('Resume · 47 min left'), findsNothing);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer();
        await mouse.moveTo(tester.getCenter(find.byIcon(Symbols.resume_rounded)));
        await tester.pumpAndSettle();
        expect(playLabel('Resume · 47 min left'), findsOneWidget);
      });

      // UI-13: the mouse never moves the buttons; it shows a label below one.
      testWidgets('desktop: hovering any button of the row moves none of them', (tester) async {
        await SettingsService.getInstance();
        await SettingsService.instance.write(SettingsService.showMediaSourceBadges, true);
        await SettingsService.instance.write(
          TagRules.prefFor(null),
          TagRules.encode(const [
            TagRule(id: 's', name: 'Stream', tags: ['stream'], icon: 'cloud', color: 'lightBlue'),
          ]),
        );
        final movie = buildMovie().copyWith(labels: const ['stream']);
        await pumpPhoneDetail(
          tester,
          _FakeMediaServerClient(show: movie, childrenByParent: const {}),
          movie,
          size: const Size(2560, 1440),
          platform: TargetPlatform.linux,
        );
        await tester.pumpAndSettle();
        final icons = [
          Symbols.play_arrow_rounded,
          Symbols.download_rounded,
          Symbols.check_rounded,
          Symbols.cloud_rounded,
          Symbols.more_vert_rounded,
        ];
        final labels = ['Play', t.downloads.downloadNow, t.tooltips.markAsWatched, 'Stream', t.tooltips.moreOptions];
        Finder icon(IconData data) => find.descendant(of: find.byType(FocusableActionBar), matching: find.byIcon(data));
        List<Rect> places() => [for (final data in icons) tester.getRect(icon(data))];
        List<String> shown() => tester
            .widgetList<Text>(find.descendant(of: find.byType(FocusableActionBar), matching: find.byType(Text)))
            .map((text) => text.data ?? text.textSpan!.toPlainText())
            .toList();
        final resting = places();
        final rowSize = tester.getSize(find.byType(FocusableActionBar));
        expect(shown(), isEmpty);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);
        for (var i = 0; i < icons.length; i++) {
          await mouse.moveTo(resting[i].center);
          await tester.pumpAndSettle();
          expect(places(), resting, reason: 'hovering ${labels[i]}');
          expect(tester.getSize(find.byType(FocusableActionBar)), rowSize);
          expect(shown(), [labels[i]]);
        }
      });

      testWidgets('TV slides the movie label out on focus', (tester) async {
        await pumpItem(tester, buildMovie(offsetMs: 43 * minute), tv: true, trackInput: true);
        await tester.pumpAndSettle();
        // Play has focus on arrival; the label folds away when focus moves on.
        expect(playLabel('Resume · 47 min left'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(playLabel('Resume · 47 min left'), findsNothing);
      });

      testWidgets('a show always labels Play with its on-deck episode', (tester) async {
        final show = buildShow();
        final onDeck = buildEpisode(show, buildSeason(show, 2), 5).copyWith(viewOffsetMs: 7 * minute);
        await pumpPhoneDetail(
          tester,
          _FakeMediaServerClient(show: show, childrenByParent: const {}, onDeck: onDeck),
          show,
        );
        expect(playLabel('Resume S2E5 · 23 min left'), findsOneWidget);
      });

      testWidgets('the label follows watch progress', (tester) async {
        asPhone();
        final movie = buildMovie();
        await pumpItem(tester, movie);
        expect(playLabel('Play'), findsOneWidget);

        await emit(
          tester,
          () => WatchStateNotifier().notifyProgress(item: movie, viewOffset: 17 * minute, duration: 90 * minute),
        );
        expect(playLabel('Resume · 1 h 13 min left'), findsOneWidget);
        expect(find.byIcon(Symbols.resume_rounded), findsOneWidget);
      });

      // Phones: a real pixel ratio, so the screen counts as a phone.
      const upright = Size(360, 800);
      const onItsSide = Size(800, 360);
      const longest = 'Resume S12E24 · 1 h 12 min left';

      /// A part-watched show with the longest label and a full set of buttons.
      Future<void> pumpBusyShow(
        WidgetTester tester, {
        required Size size,
        double ratio = 2.75,
        double? textScale,
      }) async {
        asPhone();
        if (textScale != null) {
          tester.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        }
        final show = buildShow().copyWith(labels: const ['stream']);
        final season = buildSeason(show, 12);
        final onDeck = buildEpisode(show, season, 24).copyWith(durationMs: 90 * minute, viewOffsetMs: 18 * minute);
        await SettingsService.getInstance();
        await SettingsService.instance.write(SettingsService.showMediaSourceBadges, true);
        await SettingsService.instance.write(
          TagRules.prefFor(null),
          TagRules.encode(const [
            TagRule(id: 's', name: 'Stream', tags: ['stream'], icon: 'cloud', color: 'lightBlue'),
          ]),
        );
        await pumpPhoneDetail(
          tester,
          _FakeMediaServerClient(show: show, childrenByParent: const {}, onDeck: onDeck),
          show,
          size: size,
          pixelRatio: ratio,
        );
      }

      FocusableActionBar actionBar(WidgetTester tester) => tester.widget(find.byType(FocusableActionBar));

      double playY(WidgetTester tester) => tester.getCenter(find.byIcon(Symbols.resume_rounded)).dy;
      double badgeY(WidgetTester tester) => tester.getCenter(find.byIcon(Symbols.cloud_rounded).first).dy;

      double rowOverflow(WidgetTester tester) => tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(FocusableActionBar), matching: find.byType(Scrollable)).first,
          )
          .position
          .maxScrollExtent;

      String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
      Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<void> pumpDescribedShow(
        WidgetTester tester, {
        required Size size,
        TargetPlatform platform = TargetPlatform.android,
      }) async {
        final show = buildShow().copyWith(summary: 'A summary.');
        final seasons = [buildSeason(show, 1), buildSeason(show, 2)];
        await pumpPhoneDetail(
          tester,
          _FakeMediaServerClient(
            show: show,
            childrenByParent: {
              show.id: seasons,
              for (final season in seasons) season.id: [buildEpisode(show, season, 1)],
            },
          ),
          show,
          size: size,
          platform: platform,
          trackInput: true,
        );
        final bar = tester.widget<FocusableActionBar>(find.byType(FocusableActionBar));
        expect(bar.actions, isNotEmpty);
      }

      testWidgets('desktop arrow keys follow the page: overview, rating, buttons, seasons', (tester) async {
        await pumpDescribedShow(tester, size: const Size(2560, 1440), platform: TargetPlatform.linux);
        final overview = tester
            .widgetList<Focus>(find.byType(Focus))
            .firstWhere((f) => f.focusNode?.debugLabel == 'overview');
        overview.focusNode!.requestFocus();
        await tester.pump();
        expect(focused(), 'overview');

        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(focused(), 'rating_chip');
        await press(tester, LogicalKeyboardKey.arrowDown);
        final play = focused();
        expect(play, isNot(anyOf('overview', 'rating_chip')));
        await press(tester, LogicalKeyboardKey.arrowDown);
        final seasons = focused();
        expect(seasons, isNot(anyOf('overview', 'rating_chip', play)));

        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(focused(), play);
        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(focused(), 'rating_chip');
        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(focused(), 'overview');
      });

      testWidgets('on a phone the overview stays between the buttons and the seasons', (tester) async {
        asPhone();
        await pumpDescribedShow(tester, size: upright);
        final chip = tester
            .widgetList<Focus>(find.byType(Focus))
            .firstWhere((f) => f.focusNode?.debugLabel == 'rating_chip');
        chip.focusNode!.requestFocus();
        await tester.pump();
        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(focused(), 'rating_chip');
        await press(tester, LogicalKeyboardKey.arrowDown);
        final play = focused();
        // The other buttons are on a second line under Play.
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(focused(), startsWith('detail_'));
        await press(tester, LogicalKeyboardKey.arrowDown);
        expect(focused(), 'overview');
        await press(tester, LogicalKeyboardKey.arrowUp);
        expect(focused(), play);
      });

      testWidgets('a phone shows every line of pills above the buttons', (tester) async {
        asPhone();
        final movie = buildMovie().copyWith(
          year: 2024,
          contentRating: 'PG-13',
          genres: const ['Science Fiction', 'Adventure', 'Supernatural', 'Documentary', 'Psychological'],
        );
        await pumpPhoneDetail(
          tester,
          _FakeMediaServerClient(show: movie, childrenByParent: const {}),
          movie,
          size: upright,
        );
        final wrap = find.ancestor(of: find.text('PG-13'), matching: find.byType(Wrap)).first;
        final pills = find.descendant(of: wrap, matching: find.byType(DetailPillChip));
        expect(pills, findsWidgets);
        final box = tester.getRect(wrap);
        for (final element in pills.evaluate()) {
          final pill = tester.getRect(find.byElementPredicate((e) => e == element));
          expect(pill.bottom, lessThanOrEqualTo(box.bottom + 0.01));
        }
        // More lines than the old limit of three could show.
        expect(box.height, greaterThan(104));
        expect(box.bottom, lessThan(tester.getRect(find.byType(FocusableActionBar)).top));
      });

      testWidgets('a phone held upright gives Play its own line, with the whole label', (tester) async {
        // The test font is about twice as wide as a real one.
        await pumpBusyShow(tester, size: upright, textScale: 0.5);

        expect(playLabel(longest), findsOneWidget);
        expect(actionBar(tester).firstOnOwnLine, isTrue);
        expect(badgeY(tester), greaterThan(playY(tester) + 40));
        expect(
          actionBar(tester).actions.map((a) => a.debugLabel),
          containsAll([
            'detail_play',
            'detail_shuffle',
            'detail_download',
            'detail_watched',
            'detail_media_source_badge',
            'detail_more',
          ]),
        );
        expect(rowOverflow(tester), 0);
        // Nothing above the buttons is pushed off the screen.
        expect(tester.getTopLeft(find.text('The Show').first).dy, greaterThan(0));
        expect(tester.getBottomLeft(find.byType(FocusableActionBar)).dy, lessThanOrEqualTo(upright.height * 0.6));
      });

      testWidgets('very large text is the one case that shortens the label on a phone', (tester) async {
        await pumpBusyShow(tester, size: upright);

        expect(playLabel('Resume'), findsOneWidget);
        expect(actionBar(tester).firstOnOwnLine, isTrue);
        expect(rowOverflow(tester), 0);
      });

      testWidgets('a phone on its side keeps one line while the whole label fits', (tester) async {
        await pumpBusyShow(tester, size: onItsSide, textScale: 0.5);

        expect(playLabel(longest), findsOneWidget);
        expect(actionBar(tester).firstOnOwnLine, isFalse);
        expect(badgeY(tester), moreOrLessEquals(playY(tester), epsilon: 1));
      });

      testWidgets('a phone on its side uses two lines when one cannot hold it all', (tester) async {
        await pumpBusyShow(tester, size: onItsSide);

        expect(playLabel(longest), findsOneWidget);
        expect(actionBar(tester).firstOnOwnLine, isTrue);
        expect(badgeY(tester), greaterThan(playY(tester) + 40));
      });

      testWidgets('a tablet keeps one line', (tester) async {
        await pumpBusyShow(tester, size: const Size(800, 1280), ratio: 1.5, textScale: 0.5);

        expect(playLabel(longest), findsOneWidget);
        expect(actionBar(tester).firstOnOwnLine, isFalse);
      });
    });

    testWidgets('marking a season watched flips its episode rows', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final season2 = buildSeason(show, 2);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, season2],
          season1.id: [buildEpisode(show, season1, 1), buildEpisode(show, season1, 2)],
          season2.id: [buildEpisode(show, season2, 1)],
        },
      );

      await pumpPhoneDetail(tester, client, show);

      await emit(tester, () => WatchStateNotifier().notifyWatched(item: season1, isNowWatched: true));

      expect(episodeRowWatched(tester, 'Episode S1E1'), isTrue);
      expect(episodeRowWatched(tester, 'Episode S1E2'), isTrue);
    });

    testWidgets('container mark clears progress, including after a season tab round-trip', (tester) async {
      final show = buildShow();
      final season1 = buildSeason(show, 1);
      final season2 = buildSeason(show, 2);
      final episode1 = buildEpisode(show, season1, 1);
      final client = _FakeMediaServerClient(
        show: show,
        childrenByParent: {
          show.id: [season1, season2],
          season1.id: [episode1, buildEpisode(show, season1, 2)],
          season2.id: [buildEpisode(show, season2, 1)],
        },
      );

      await pumpPhoneDetail(tester, client, show);

      // Played partway earlier in the session.
      await emit(
        tester,
        () => WatchStateNotifier().notifyProgress(item: episode1, viewOffset: 600000, duration: 1800000),
      );
      expect(episodeRowHasProgress(tester, 'Episode S1E1'), isTrue);

      await emit(tester, () => WatchStateNotifier().notifyWatched(item: show, isNowWatched: true));
      expect(episodeRowHasProgress(tester, 'Episode S1E1'), isFalse);
      expect(episodeRowWatched(tester, 'Episode S1E1'), isTrue);

      // Round-trip through another season tab; the cached page restore must not
      // resurrect the dead progress offset.
      await tester.tap(find.text('Season 2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Season 1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(episodeRowHasProgress(tester, 'Episode S1E1'), isFalse);
      expect(episodeRowWatched(tester, 'Episode S1E1'), isTrue);
    });
  });
}

class _FakeMediaServerClient implements MediaServerClient {
  final MediaItem show;
  final Map<String, List<MediaItem>> childrenByParent;
  final Map<String, Future<List<MediaItem>>> childrenPageFutures;
  final Map<String, Object> childrenPageErrors;
  final Future<List<MediaItem>>? pendingPlayableDescendants;
  final MediaItem? onDeck;
  final childrenPageCalls = <({String parentId, int? start, int? size})>[];

  _FakeMediaServerClient({
    required this.show,
    required this.childrenByParent,
    this.childrenPageFutures = const {},
    this.childrenPageErrors = const {},
    this.pendingPlayableDescendants,
    this.onDeck,
  });

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  MediaBackend get backend => MediaBackend.jellyfin;

  @override
  ServerCapabilities get capabilities => ServerCapabilities.jellyfin;

  @override
  Future<({MediaItem? item, MediaItem? onDeckEpisode})> fetchItemWithOnDeck(String id) async {
    return (item: show, onDeckEpisode: onDeck);
  }

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) async {
    return childrenByParent[parentId] ?? const [];
  }

  @override
  Future<LibraryPage<MediaItem>> fetchChildrenPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    childrenPageCalls.add((parentId: parentId, start: start, size: size));
    final error = childrenPageErrors[parentId];
    if (error != null) throw error;
    final all =
        await (childrenPageFutures[parentId] ?? Future.value(childrenByParent[parentId] ?? const <MediaItem>[]));
    final offset = start ?? 0;
    final limit = size ?? all.length;
    final end = (offset + limit).clamp(0, all.length).toInt();
    final items = offset >= all.length ? const <MediaItem>[] : all.sublist(offset, end);
    return LibraryPage(items: items, totalCount: all.length, offset: offset);
  }

  @override
  Future<LibraryPage<MediaItem>> fetchPlayableDescendantsPage(
    String parentId, {
    int? start,
    int? size,
    AbortController? abort,
  }) async {
    final items = await pendingPlayableDescendants!;
    return LibraryPage(items: items, totalCount: items.length, offset: start ?? 0);
  }

  @override
  Future<List<MediaHub>> fetchRelatedHubs(String id, {int count = 10}) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A backend that loads cast separately (as Jellyfin does), with "More like
/// this" held until the test lets it finish.
class _CastFakeMediaServerClient extends _FakeMediaServerClient implements CastLazyLoadClient {
  _CastFakeMediaServerClient({
    required super.show,
    required super.childrenByParent,
    required this.related,
    required this.cast,
  });

  final Future<List<MediaHub>> related;
  final List<MediaRole> cast;
  final externalIdCalls = <String>[];

  @override
  Future<List<MediaRole>> fetchCast(String itemId) async => cast;

  @override
  Future<List<MediaHub>> fetchRelatedHubs(String id, {int count = 10}) => related;

  @override
  Future<ExternalIds> fetchExternalIds(String itemId) async {
    externalIdCalls.add(itemId);
    return const ExternalIds();
  }
}
