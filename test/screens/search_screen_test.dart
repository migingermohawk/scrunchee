import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/media/library_query.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/mixins/refreshable.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/screens/search_screen.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/search/library_theme_search.dart';
import 'package:scrunchee/services/seerr_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/utils/search_relevance.dart';
import 'package:scrunchee/widgets/focusable_tab_chip.dart';
import 'package:provider/provider.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/widgets/discovery_media_card.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';

import '../test_helpers/prefs.dart';

/// `search_screen.dart`'s `_performSeerrSearch` reads `SeerrProvider` via
/// `context.read`, which throws `ProviderNotFoundException` if the widget
/// tree doesn't provide one — an empty, unconfigured instance is enough
/// since these tests don't exercise Seerr behavior itself.
SeerrProvider _buildTestSeerrProvider() {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  return SeerrProvider(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
    TvDetectionService.setForceTVSync(false);
  });

  testWidgets('stale callbacks are no-ops after SearchScreen is disposed', (tester) async {
    final key = GlobalKey<State<SearchScreen>>();

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(home: SearchScreen(key: key)),
      ),
    );

    final state = key.currentState!;
    final searchInput = state as SearchInputFocusable;
    searchInput.setSearchQuery('movie');
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(() => (state as Refreshable).refresh(), returnsNormally);
    expect(() => (state as dynamic).updateItem('movie_1'), returnsNormally);
    expect(() => (state as FullRefreshable).fullRefresh(), returnsNormally);
    expect(() => searchInput.setSearchQuery('new movie'), returnsNormally);
    expect(() => (state as FocusableTab).focusActiveTabIfReady(), returnsNormally);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TV OSK search key moves focus to the first result', (tester) async {
    final (client, key) = await _pumpTvSearchScreen(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsOneWidget);

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('movie');
    // rate_limiter's Debounce compares DateTime.now() against the fake-clock
    // timer, so it never invokes under FakeAsync — run the search via
    // refresh() (same _performSearch path) to get results behind the dialog.
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();
    expect(client.queries, ['movie']);
    expect(find.text('Movie 1'), findsOneWidget);

    await tester.tap(_keyboardDoneKey());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchFirstResult');
    expect(find.text('Movie 1'), findsOneWidget);

    // Dispose the screen so its still-armed debounce timer is cancelled.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV OSK search key before the debounce fires searches immediately', (tester) async {
    final (client, key) = await _pumpTvSearchScreen(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsOneWidget);

    (key.currentState! as SearchInputFocusable).setSearchQuery('movie');
    await tester.pump(const Duration(milliseconds: 100));
    expect(client.queries, isEmpty);

    await tester.tap(_keyboardDoneKey());
    await tester.pumpAndSettle();

    expect(client.queries, ['movie']);
    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsNothing);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchFirstResult');
  });

  testWidgets('Load more button pages in new results and hides once a page yields nothing new', (tester) async {
    final initialItems = List.generate(
      defaultMediaSearchLimit,
      (i) => MediaItem(
        id: 'movie_$i',
        backend: MediaBackend.plex,
        kind: MediaKind.movie,
        title: 'Movie $i',
        serverId: 'server_1',
        serverName: 'Server',
      ),
    );
    final nextPageItems = [
      MediaItem(
        id: 'movie_page2',
        backend: MediaBackend.plex,
        kind: MediaKind.movie,
        title: 'Movie Page 2',
        serverId: 'server_1',
        serverName: 'Server',
      ),
    ];
    final client = _FakeMediaServerClient(items: initialItems, nextPageItems: nextPageItems);
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);

    // Tall viewport so the sliver list builds all 100 rows plus the load-more
    // button without needing to scroll (sliver lists only build within the
    // cache extent, which a normal-sized test viewport wouldn't cover here).
    tester.view.physicalSize = const Size(800, 30000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('movie');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();
    // setSearchQuery arms a real 500ms debounce timer (on top of refresh()'s
    // direct, immediate search) that isn't running under FakeAsync here —
    // flush it now with the same query so it can't fire later mid-test and
    // stomp the load-more state this test is about to exercise.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // 100 initial results hit defaultMediaSearchLimit, so a load-more page is offered.
    final loadMoreFinder = find.text(t.search.loadMoreResults);
    expect(loadMoreFinder, findsOneWidget);

    await tester.tap(loadMoreFinder);
    await tester.pumpAndSettle();

    expect(client.pageStarts, [defaultMediaSearchLimit]);
    expect(find.text('Movie Page 2'), findsOneWidget);
    // A fake mirroring Plex's non-offset searchItemsPage keeps returning the
    // same next-page item — the button should still offer another attempt
    // since that item was genuinely new this time.
    expect(loadMoreFinder, findsOneWidget);

    await tester.tap(loadMoreFinder);
    await tester.pumpAndSettle();

    // Second page returns the same item again (nothing new after dedup by
    // globalKey) — this is what actually ends pagination, not a page-size
    // check, matching Plex's searchItemsPage always re-returning its top
    // results regardless of offset.
    expect(client.pageStarts, [defaultMediaSearchLimit, defaultMediaSearchLimit + 1]);
    expect(loadMoreFinder, findsNothing);
  });

  testWidgets(
    'BACKLOG-X1: results are grouped into Movies/TV sections in that order, episodes fold into TV, empty ones omitted',
    (tester) async {
      final client = _FakeMediaServerClient(
        items: [
          MediaItem(
            id: 'episode_1',
            backend: MediaBackend.plex,
            kind: MediaKind.episode,
            title: 'An Episode',
            serverId: 'server_1',
            serverName: 'Server',
          ),
          MediaItem(
            id: 'movie_1',
            backend: MediaBackend.plex,
            kind: MediaKind.movie,
            title: 'A Movie',
            serverId: 'server_1',
            serverName: 'Server',
          ),
          MediaItem(
            id: 'show_1',
            backend: MediaBackend.plex,
            kind: MediaKind.show,
            title: 'A Show',
            serverId: 'server_1',
            serverName: 'Server',
          ),
        ],
      );
      final manager = MultiServerManager()..debugRegisterClientForTesting(client);
      final provider = MultiServerProvider(manager, DataAggregationService(manager));
      addTearDown(provider.dispose);
      final seerrProvider = _buildTestSeerrProvider();
      addTearDown(seerrProvider.dispose);

      final key = GlobalKey<State<SearchScreen>>();
      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
              ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
            ],
            child: MaterialApp(
              theme: monoTheme(dark: true),
              home: SearchScreen(key: key),
            ),
          ),
        ),
      );

      final state = key.currentState!;
      (state as SearchInputFocusable).setSearchQuery('anything');
      (state as Refreshable).refresh();
      await tester.pumpAndSettle();

      expect(find.text('A Movie'), findsOneWidget);
      expect(find.text('A Show'), findsOneWidget);
      // Episodes are back (2026-09-12 follow-up) but have no pill of their
      // own - they fold into the same TV section as shows.
      expect(find.text('An Episode'), findsOneWidget);
      expect(find.widgetWithText(FocusableTabChip, t.search.categoryMovies), findsOneWidget);
      expect(find.widgetWithText(FocusableTabChip, t.search.categoryTv), findsOneWidget);

      // No section headers (2026-09-12 feedback: unified, ungrouped results
      // list matching Plex) — "Movies"/"TV Shows" text now only appears once
      // each, as the pill itself.
      expect(find.text(t.libraries.groupings.movies), findsOneWidget);
      expect(find.text(t.libraries.groupings.shows), findsOneWidget);

      // Movies -> TV, per BACKLOG-X1's decided fixed order.
      final movieCardY = tester.getTopLeft(find.text('A Movie')).dy;
      final tvCardY = tester.getTopLeft(find.text('A Show')).dy;
      expect(tvCardY, greaterThan(movieCardY));
    },
  );

  // UI-04 (revised): Search shows titles on purpose, so a title the library has stays, with the
  // green "available" tick, even when Seerr calls it "unknown" (Discovery's rows hide it).
  testWidgets('an owned title Seerr calls unknown stays in Search, with the green tick', (tester) async {
    final client = _FakeLibraryLookupClient(items: const [], owned: {508965});
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final watchedCache = DiscoverWatchedCache(provider);
    addTearDown(watchedCache.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);
    seerrProvider.libraryIndex = ({required isShow}) async => isShow ? const <int>{} : const {508965};
    await seerrProvider.loadLibraryIndex();
    seerrProvider.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient((request) async {
            final body = request.url.path == '/api/v1/search'
                ? {
                    'results': [
                      {
                        'id': 508965,
                        'mediaType': 'movie',
                        'title': 'Klaus',
                        'mediaInfo': {'status': 6, 'tmdbId': 508965},
                      },
                    ],
                  }
                : {'results': <Object>[]};
            return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
          }),
        ),
      ),
    );

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
            ChangeNotifierProvider<DiscoverWatchedCache>.value(value: watchedCache),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );
    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('klaus');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();

    expect(find.text('Klaus'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(DiscoveryStatusBadge), matching: find.byIcon(Symbols.check_circle_rounded)),
      findsOneWidget,
      reason: 'the green "available" tick',
    );
  });

  testWidgets('BACKLOG-X1: a category with no results renders no section for it', (tester) async {
    final client = _FakeMediaServerClient(
      items: [
        MediaItem(
          id: 'movie_1',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: 'Only A Movie',
          serverId: 'server_1',
          serverName: 'Server',
        ),
      ],
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('anything');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();

    expect(find.text('Only A Movie'), findsOneWidget);
    // No section headers - "Movies" appears once, as the pill itself.
    expect(find.text(t.libraries.groupings.movies), findsOneWidget);
    // TV has no results, so no TV card renders — only its pill remains (the
    // pill row itself always renders all five categories).
    expect(find.widgetWithText(FocusableTabChip, t.search.categoryTv), findsOneWidget);
    expect(find.text(t.libraries.groupings.shows), findsOneWidget);
  });

  testWidgets('BACKLOG-X1 category pills: selecting Movies filters out the TV section', (tester) async {
    final client = _FakeMediaServerClient(
      items: [
        MediaItem(
          id: 'movie_1',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: 'A Movie',
          serverId: 'server_1',
          serverName: 'Server',
        ),
        MediaItem(
          id: 'show_1',
          backend: MediaBackend.plex,
          kind: MediaKind.show,
          title: 'A Show',
          serverId: 'server_1',
          serverName: 'Server',
        ),
      ],
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('anything');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();

    // Both sections visible under "All" (the default).
    expect(find.text('A Movie'), findsOneWidget);
    expect(find.text('A Show'), findsOneWidget);

    await tester.tap(find.widgetWithText(FocusableTabChip, t.search.categoryMovies));
    await tester.pumpAndSettle();

    expect(find.text('A Movie'), findsOneWidget);
    expect(find.text('A Show'), findsNothing);
    // The TV pill itself is still shown (pills never disappear), just its
    // section content is gone.
    expect(find.widgetWithText(FocusableTabChip, t.search.categoryTv), findsOneWidget);
  });

  testWidgets('BACKLOG-Z4: arrow-down from the search field reaches the category pills, not straight to a result', (
    tester,
  ) async {
    final client = _FakeMediaServerClient(
      items: [
        MediaItem(
          id: 'movie_1',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: 'A Movie',
          serverId: 'server_1',
          serverName: 'Server',
        ),
      ],
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('anything');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();

    (state as SearchInputFocusable).focusSearchInput();
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(FocusManager.instance.primaryFocus?.debugLabel, contains('SearchCategory'));
  });

  // Feature 47 (user, 2026-10-15): the library answers too — a collection
  // named after the theme gets its own group, tagged titles join "in your
  // library", and Seerr's in-library titles show as their library copies.
  testWidgets('Feature 47: library tags join the theme groups; collections are skipped (AA35)', (tester) async {
    // Tall enough for every group to be built at once.
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MediaItem libraryItem(String id, String title, {MediaKind kind = MediaKind.movie, int? tmdb}) => MediaItem(
      id: id,
      backend: MediaBackend.jellyfin,
      kind: kind,
      title: title,
      serverId: 'server_1',
      serverName: 'Server',
      raw: tmdb == null
          ? null
          : {
              'ProviderIds': {'Tmdb': '$tmdb'},
            },
    );
    final client = _FakeThemeServerClient(
      items: const [],
      tagged: [libraryItem('hp', 'Hocus Pocus'), libraryItem('bj', 'Beetlejuice')],
      boxSets: [
        MediaItem(id: 'bs1', backend: MediaBackend.jellyfin, kind: MediaKind.collection, title: 'Halloween Favourites'),
      ],
      children: {
        'bs1': [libraryItem('bj', 'Beetlejuice')],
      },
      byTmdb: {1: libraryItem('cl', 'Coraline (library copy)', tmdb: 1)},
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);
    seerrProvider.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient((request) async {
            final path = request.url.path;
            Object? body;
            if (path == '/api/v1/search/keyword') {
              body = {
                'results': [
                  {'id': 3335, 'name': 'halloween'},
                ],
              };
            } else if (path == '/api/v1/search') {
              body = {'results': <Object>[]};
            } else if (path.startsWith('/api/v1/discover/genreslider')) {
              body = <Object>[];
            } else if (path == '/api/v1/discover/movies') {
              body = {
                'results': request.url.queryParameters['page'] == '1'
                    ? [
                        {
                          'id': 1,
                          'mediaType': 'movie',
                          'title': 'Coraline',
                          'mediaInfo': {'status': 5},
                        },
                        {'id': 2, 'mediaType': 'movie', 'title': 'Practical Magic 2'},
                      ]
                    : <Object>[],
              };
            } else {
              fail('unexpected $path');
            }
            return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
          }),
        ),
      ),
    );

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('show me Halloween movies');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();

    // AA35: Search no longer asks the server for BoxSets (the query can hang
    // and force a reconnect), so no collection group.
    expect(find.text('Halloween Favourites'), findsNothing);
    expect(find.text(t.search.themeInLibrary(theme: t.search.themeMovies(theme: 'Halloween'))), findsOneWidget);
    expect(find.text('Coraline (library copy)'), findsOneWidget);
    expect(find.text('Coraline'), findsNothing);
    expect(find.text('Hocus Pocus'), findsOneWidget);
    expect(find.text('Beetlejuice'), findsOneWidget);
    expect(find.text('Practical Magic 2'), findsOneWidget);

    await tester.tap(find.widgetWithText(FocusableTabChip, t.search.categoryDiscover));
    await tester.pumpAndSettle();
    expect(find.text('Halloween Favourites'), findsNothing);
    expect(find.text('Hocus Pocus'), findsNothing);
    expect(find.text('Practical Magic 2'), findsOneWidget);
  });

  // Feature 47 / BACKLOG-AA30 (user, 2026-10-14): "Halloween movies" gives
  // the theme groups and still the Halloween films as title matches; All
  // shows every group, Movies only the library ones, Discover only Seerr.
  testWidgets('Feature 47: a phrase adds theme groups, narrowed per pill', (tester) async {
    final client = _FakeMediaServerClient(
      items: [
        MediaItem(
          id: 'movie_1',
          backend: MediaBackend.jellyfin,
          kind: MediaKind.movie,
          title: 'Halloween (library)',
          serverId: 'server_1',
          serverName: 'Server',
        ),
      ],
    );
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);
    final seerrProvider = _buildTestSeerrProvider();
    addTearDown(seerrProvider.dispose);
    seerrProvider.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient((request) async {
            final path = request.url.path;
            Object? body;
            if (path == '/api/v1/search/keyword') {
              body = {
                'results': [
                  {'id': 3335, 'name': 'halloween'},
                ],
              };
            } else if (path == '/api/v1/search') {
              body = {'results': <Object>[]};
            } else if (path.startsWith('/api/v1/discover/genreslider')) {
              body = <Object>[];
            } else if (path == '/api/v1/discover/movies') {
              body = {
                'results': request.url.queryParameters['page'] == '1'
                    ? [
                        {
                          'id': 1,
                          'mediaType': 'movie',
                          'title': 'Coraline',
                          'mediaInfo': {'status': 5},
                        },
                        {'id': 2, 'mediaType': 'movie', 'title': 'Practical Magic 2'},
                      ]
                    : <Object>[],
              };
            } else {
              fail('unexpected $path');
            }
            return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
          }),
        ),
      ),
    );

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );

    final state = key.currentState!;
    (state as SearchInputFocusable).setSearchQuery('show me Halloween movies');
    (state as Refreshable).refresh();
    await tester.pumpAndSettle();

    // The title search ran on the theme word, not the whole sentence.
    expect(client.queries.last, 'halloween');
    expect(find.text('Halloween (library)'), findsOneWidget);
    final inLibrary = t.search.themeInLibrary(theme: t.search.themeMovies(theme: 'Halloween'));
    final toRequest = t.search.themeToRequest(theme: t.search.themeMovies(theme: 'Halloween'));
    expect(find.text(inLibrary), findsOneWidget);
    expect(find.text('Coraline'), findsOneWidget);
    expect(find.text(toRequest), findsOneWidget);
    expect(find.text('Practical Magic 2'), findsOneWidget);

    await tester.tap(find.widgetWithText(FocusableTabChip, t.search.categoryMovies));
    await tester.pumpAndSettle();
    expect(find.text('Coraline'), findsOneWidget);
    expect(find.text('Practical Magic 2'), findsNothing);

    await tester.tap(find.widgetWithText(FocusableTabChip, t.search.categoryDiscover));
    await tester.pumpAndSettle();
    expect(find.text('Coraline'), findsNothing);
    expect(find.text('Practical Magic 2'), findsOneWidget);
    expect(find.text('Halloween (library)'), findsNothing);
  });
}

Future<(_FakeMediaServerClient, GlobalKey<State<SearchScreen>>)> _pumpTvSearchScreen(WidgetTester tester) async {
  TvDetectionService.debugSetTVOverride(null);
  await TvDetectionService.getInstance(forceTv: true);
  TvDetectionService.setForceTVSync(true);
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(1280, 720);
  addTearDown(() {
    tester.view.resetDevicePixelRatio();
    tester.view.resetPhysicalSize();
  });

  final client = _FakeMediaServerClient(
    items: [
      MediaItem(
        id: 'movie_1',
        backend: MediaBackend.plex,
        kind: MediaKind.movie,
        title: 'Movie 1',
        serverId: 'server_1',
        serverName: 'Server',
      ),
    ],
  );
  final manager = MultiServerManager()..debugRegisterClientForTesting(client);
  final provider = MultiServerProvider(manager, DataAggregationService(manager));
  addTearDown(provider.dispose);
  final seerrProvider = _buildTestSeerrProvider();
  addTearDown(seerrProvider.dispose);

  final key = GlobalKey<State<SearchScreen>>();
  await tester.pumpWidget(
    TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider<MultiServerProvider>.value(value: provider),
          ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
        ],
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: SearchScreen(key: key),
        ),
      ),
    ),
  );
  return (client, key);
}

Finder _keyboardDoneKey() {
  return find.descendant(
    of: find.byKey(const Key('tv_virtual_keyboard_panel')),
    matching: find.byIcon(Icons.search_rounded),
  );
}

class _FakeMediaServerClient implements MediaServerClient {
  final List<MediaItem> items;
  final List<MediaItem> nextPageItems;
  final List<String> queries = [];
  final List<int> pageStarts = [];

  _FakeMediaServerClient({required this.items, this.nextPageItems = const []});

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;

  @override
  Future<List<MediaItem>> searchItems(String query, {int limit = 100}) async {
    queries.add(query);
    return items;
  }

  @override
  Future<LibraryPage<MediaItem>> searchItemsPage(String query, {int? start, int? size, AbortController? abort}) async {
    final offset = start ?? 0;
    pageStarts.add(offset);
    final pageItems = offset == 0 ? items : nextPageItems;
    return LibraryPage<MediaItem>(items: pageItems, totalCount: items.length + nextPageItems.length, offset: offset);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Feature 47: a server that answers phrase searches from its tags and
/// collections, and resolves Seerr's in-library titles to its own copies.
class _FakeThemeServerClient extends _FakeMediaServerClient implements LibraryThemeClient {
  final List<MediaItem> tagged;
  final List<MediaItem> boxSets;
  final Map<String, List<MediaItem>> children;
  final Map<int, MediaItem> byTmdb;

  _FakeThemeServerClient({
    required super.items,
    this.tagged = const [],
    this.boxSets = const [],
    this.children = const {},
    this.byTmdb = const {},
  });

  @override
  Future<List<MediaItem>> fetchItemsByTags(
    List<String> tags, {
    required bool movies,
    required bool shows,
    bool byRating = false,
    int limit = 100,
  }) async => tagged;

  @override
  Future<List<MediaItem>> fetchItemsByTmdbIds(List<int> tmdbIds, {required bool isShow}) async => [
    for (final id in tmdbIds) ?byTmdb[id],
  ];

  @override
  Future<List<MediaItem>> fetchAllTaggedBoxSets() async => boxSets;

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) async => children[parentId] ?? const [];
}

/// A library that has the titles in [owned] (by TMDB id), for UI-04's "in your library" tick.
class _FakeLibraryLookupClient extends _FakeMediaServerClient implements TmdbLookupClient {
  final Set<int> owned;

  _FakeLibraryLookupClient({required super.items, required this.owned});

  @override
  Future<MediaItem?> findByTmdbId(int tmdbId, {required bool isShow}) async => !isShow && owned.contains(tmdbId)
      ? MediaItem(id: 'lib_$tmdbId', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Library copy')
      : null;

  @override
  Future<Set<int>> libraryTmdbIds({required bool isShow}) async => isShow ? const {} : owned;
}
