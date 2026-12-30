// UI-20: Search helps before you type (recent searches, trending) and says
// which library each result is in after.
import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_library.dart';
import 'package:scrunchee/mixins/refreshable.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/hidden_libraries_provider.dart';
import 'package:scrunchee/providers/libraries_provider.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/screens/search_screen.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/seerr_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/focusable_tab_chip.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';

import '../test_helpers/prefs.dart';

http.Response _json(Object body) => http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});

Map<String, Object> _movie(String id, String name) => {'Id': id, 'Name': name, 'Type': 'Movie', 'ProductionYear': 2024};

/// A Jellyfin server: [found] answers a search, [inLibrary] the same search
/// asked of one library.
class _Server {
  final Map<String, List<Map<String, Object>>> found = {};

  /// The second page of a search ("Load more").
  final Map<String, List<Map<String, Object>>> foundNext = {};
  final Map<String, List<String>> inLibrary = {};

  /// Holds a library's answers back until completed.
  Completer<void>? holdLibraries;

  /// The server's film libraries by id, and the newest films of each.
  final Map<String, List<Map<String, Object>>> newest = {};
  int latestRequests = 0;

  final List<Uri> libraryRequests = [];
  final List<String> searches = [];

  JellyfinClient client() => JellyfinClient.forTesting(
    connection: JellyfinConnection(
      id: 'srv-1/user-1',
      baseUrl: 'https://jf.example.com',
      serverName: 'Home',
      serverMachineId: 'srv-1',
      userId: 'user-1',
      userName: 'user5',
      accessToken: 'tok-abc',
      deviceId: 'dev-xyz',
      createdAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    httpClient: MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/Items/Latest')) {
        latestRequests++;
        return http.Response(
          jsonEncode(newest[request.url.queryParameters['ParentId']] ?? const <Object>[]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (path.endsWith('/Views') || path.endsWith('/UserViews')) {
        return _json({
          'Items': [
            for (final id in newest.keys)
              {'Id': id, 'Name': id, 'Type': 'CollectionFolder', 'CollectionType': 'movies'},
          ],
        });
      }
      final term = request.url.queryParameters['SearchTerm'];
      if (term == null) return _json({'Items': <Object>[]});
      final library = request.url.queryParameters['ParentId'];
      if (library == null) {
        searches.add(term);
        final start = int.parse(request.url.queryParameters['StartIndex'] ?? '0');
        return _json({'Items': (start == 0 ? found : foundNext)[term] ?? const []});
      }
      libraryRequests.add(request.url);
      await holdLibraries?.future;
      return _json({
        'Items': [
          for (final id in inLibrary[library] ?? const <String>[]) {'Id': id},
        ],
      });
    }),
  );
}

class _FakeProfile extends ChangeNotifier implements ActiveProfileProvider {
  String id = 'p1';

  @override
  String? get activeId => id;

  void switchTo(String next) {
    id = next;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHidden extends ChangeNotifier implements HiddenLibrariesProvider {
  _FakeHidden(this.hiddenLibraryKeys);

  @override
  final Set<String> hiddenLibraryKeys;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLibraries extends LibrariesProvider {
  _FakeLibraries(this.list);

  final List<MediaLibrary> list;

  @override
  List<MediaLibrary> get libraries => list;
}

MediaLibrary _library(String id, String title) =>
    MediaLibrary(id: id, backend: MediaBackend.jellyfin, title: title, kind: MediaKind.movie, serverId: 'srv-1');

SeerrProvider _seerr() {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  return SeerrProvider(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));
}

/// A connected Seerr whose trending list is [trending], loaded.
Future<SeerrProvider> _trendingSeerr(
  List<Map<String, Object>> trending, {
  Map<int, String> ratings = const {},
  Set<int> owned = const {},
}) async {
  final seerr = _seerr();
  seerr.libraryIndex = ({required isShow}) async => isShow ? const <int>{} : owned;
  seerr.debugUseClient(
    SeerrClient(
      baseUrl: 'https://seerr.example.com',
      httpClient: MediaServerHttpClient(
        baseUrl: 'https://seerr.example.com',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/v1/discover/trending') {
            return _json({'results': request.url.queryParameters['page'] == '1' ? trending : <Object>[]});
          }
          if (path.startsWith('/api/v1/movie/')) {
            final id = int.parse(path.split('/').last);
            return _json({
              'id': id,
              'title': 'x',
              'releases': {
                'results': [
                  {
                    'iso_3166_1': 'GB',
                    'release_dates': [
                      {'type': 3, 'certification': ratings[id] ?? 'U'},
                    ],
                  },
                ],
              },
            });
          }
          return _json({'results': <Object>[]});
        }),
      ),
    ),
  );
  await seerr.refresh();
  return seerr;
}

Map<String, Object> _trendingTitle(int id, String title, {String type = 'movie'}) => {
  'id': id,
  'mediaType': type,
  if (type == 'movie') 'title': title else 'name': title,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Server server;
  late _FakeProfile profile;

  setUpAll(() => LocaleSettings.setLocaleSync(AppLocale.en));

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    server = _Server();
    profile = _FakeProfile();
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
    TvDetectionService.setForceTVSync(false);
  });

  List<String> recent([String id = 'p1']) =>
      SettingsService.instance.read(SettingsService.recentSearchesForProfile(id));

  Future<void> keep(List<String> terms, [String id = 'p1']) =>
      SettingsService.instance.write(SettingsService.recentSearchesForProfile(id), terms);

  Future<GlobalKey<State<SearchScreen>>> pump(
    WidgetTester tester, {
    SeerrProvider? seerr,
    List<MediaLibrary> libraries = const [],
    Set<String> hidden = const {},
    Size size = const Size(1280, 900),
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });
    final client = server.client();
    addTearDown(client.close);
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final multiServer = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(multiServer.dispose);
    final seerrProvider = seerr ?? _seerr();
    addTearDown(seerrProvider.dispose);
    final librariesProvider = _FakeLibraries(libraries);
    addTearDown(librariesProvider.dispose);
    final watched = DiscoverWatchedCache(multiServer, profileId: profile.id);
    addTearDown(watched.dispose);

    final key = GlobalKey<State<SearchScreen>>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<MultiServerProvider>.value(value: multiServer),
            ChangeNotifierProvider<SeerrProvider>.value(value: seerrProvider),
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: profile),
            ChangeNotifierProvider<LibrariesProvider>.value(value: librariesProvider),
            ChangeNotifierProvider<DiscoverWatchedCache>.value(value: watched),
            ChangeNotifierProvider<HiddenLibrariesProvider>(create: (_) => _FakeHidden(hidden)),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: SearchScreen(key: key),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key;
  }

  // The debounce doesn't run under the test clock: search at once.
  Future<void> search(WidgetTester tester, GlobalKey<State<SearchScreen>> key, String query) async {
    (key.currentState! as SearchInputFocusable).setSearchQuery(query);
    (key.currentState! as Refreshable).refresh();
    await tester.pumpAndSettle();
  }

  Finder chip(String label) => find.widgetWithText(FocusableTabChip, label);

  testWidgets('no recent searches and no Seerr keeps the old message', (tester) async {
    await pump(tester);

    expect(find.text(t.search.searchYourMedia), findsOneWidget);
    expect(find.text(t.search.recentSearches), findsNothing);
    expect(find.byType(HubRowList), findsNothing);
    expect(find.text('Search movies, shows, people'), findsOneWidget);
  });

  testWidgets('a term is kept on submit and on opening a result, never while typing', (tester) async {
    server.found['alien'] = [_movie('alien', 'Alien')];
    final key = await pump(tester);

    for (final typed in ['du', 'dun', 'dune']) {
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(recent(), isEmpty);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(recent(), ['dune']);

    await search(tester, key, 'alien');
    expect(recent(), ['dune'], reason: 'searching as you type keeps nothing');

    await tester.tap(find.text('Alien'));
    expect(recent(), ['alien', 'dune']);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('each profile sees its own searches, and Clear empties only that one', (tester) async {
    await keep(['dune', 'alien']);
    await keep(['heat'], 'p2');
    await pump(tester);

    expect(chip('dune'), findsOneWidget);
    expect(chip('alien'), findsOneWidget);
    expect(chip('heat'), findsNothing);
    expect(tester.getTopLeft(chip('dune')).dx, lessThan(tester.getTopLeft(chip('alien')).dx));

    profile.switchTo('p2');
    await tester.pumpAndSettle();
    expect(chip('heat'), findsOneWidget);
    expect(chip('dune'), findsNothing);

    await tester.tap(chip(t.common.clear));
    await tester.pumpAndSettle();
    expect(recent('p2'), isEmpty);
    expect(recent(), ['dune', 'alien']);
    expect(find.text(t.search.searchYourMedia), findsOneWidget);
  });

  group('AB30: the settings of the empty page', () {
    Future<void> choose(EmptySearchRows rows, [String id = 'p1']) =>
        SettingsService.instance.write(SettingsService.emptySearchRowsForProfile(id), rows);

    List<String> rows(WidgetTester tester) => tester.any(find.byType(HubRowList))
        ? tester.widget<HubRowList>(find.byType(HubRowList)).hubs.map((h) => h.title).toList()
        : const [];

    setUp(() {
      server.newest['films'] = [_movie('a1', 'Alien'), _movie('a2', 'Aliens')];
      server.newest['kids'] = [_movie('b1', 'Up'), _movie('a1', 'Alien')];
    });

    testWidgets('both rows at first, New in library on top, a title from each library in turn', (tester) async {
      await pump(tester, seerr: await _trendingSeerr([_trendingTitle(1, 'Heat')]));

      expect(rows(tester), [t.search.newInLibrary, t.search.trendingMovies]);
      final hub = tester.widget<HubRowList>(find.byType(HubRowList)).hubs.first;
      expect(hub.items.map((i) => i.id), ['a1', 'b1', 'a2']);
      expect(server.latestRequests, 2);
    });

    testWidgets('a hidden library stays out', (tester) async {
      await pump(tester, hidden: {_library('films', 'Films').globalKey});
      final hub = tester.widget<HubRowList>(find.byType(HubRowList)).hubs.single;
      expect(hub.items.map((i) => i.id), ['b1', 'a1']);
    });

    testWidgets('each choice shows its rows, at once; without New in library nothing is asked', (tester) async {
      await choose(EmptySearchRows.trending);
      await pump(tester, seerr: await _trendingSeerr([_trendingTitle(1, 'Heat')]));
      expect(rows(tester), [t.search.trendingMovies]);
      expect(server.latestRequests, 0);

      await choose(EmptySearchRows.library);
      await tester.pumpAndSettle();
      expect(rows(tester), [t.search.newInLibrary]);
      expect(server.latestRequests, 2);

      await choose(EmptySearchRows.none);
      await tester.pumpAndSettle();
      expect(rows(tester), isEmpty);
      expect(find.text(t.search.searchYourMedia), findsOneWidget);

      await choose(EmptySearchRows.both);
      await tester.pumpAndSettle();
      expect(rows(tester), [t.search.newInLibrary, t.search.trendingMovies]);
      expect(server.latestRequests, 2, reason: 'kept, not asked for again');
    });

    testWidgets('recent searches off: none shown, none kept', (tester) async {
      await choose(EmptySearchRows.none);
      await keep(['dune']);
      await pump(tester);
      expect(chip('dune'), findsOneWidget);

      await SettingsService.instance.write(SettingsService.keepRecentSearchesForProfile('p1'), false);
      await tester.pumpAndSettle();
      expect(chip('dune'), findsNothing);

      await tester.enterText(find.byType(TextField), 'heat');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(recent(), ['dune'], reason: 'the switch in Settings clears; this page only stops adding');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('a chip runs that search', (tester) async {
    await keep(['alien', 'dune']);
    server.found['dune'] = [_movie('dune', 'Dune')];
    await pump(tester);

    await tester.tap(chip('dune'));
    await tester.pumpAndSettle();

    expect(server.searches, ['dune']);
    expect(find.text('Dune'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'dune');
    expect(recent(), ['dune', 'alien']);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the same film in two libraries shows both names', (tester) async {
    server.found['dune'] = [_movie('dune-hd', 'Dune'), _movie('dune-4k', 'Dune')];
    server.inLibrary.addAll({
      'hd': ['dune-hd'],
      'uhd': ['dune-4k'],
    });
    final key = await pump(tester, libraries: [_library('hd', 'Movies'), _library('uhd', 'Movies 4K')]);

    await search(tester, key, 'dune');

    expect(find.textContaining('2024 • Movies 4K'), findsOneWidget);
    expect(find.textContaining(RegExp(r'2024 • Movies$')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('one library of a kind: no name, no extra request', (tester) async {
    server.found['dune'] = [_movie('dune-hd', 'Dune')];
    server.inLibrary['hd'] = ['dune-hd'];
    final key = await pump(tester, libraries: [_library('hd', 'Movies')]);

    await search(tester, key, 'dune');

    expect(find.text('Dune'), findsOneWidget);
    expect(find.textContaining('Movies •'), findsNothing);
    expect(find.textContaining('• Movies'), findsNothing);
    expect(server.libraryRequests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a library the profile has hidden does not count', (tester) async {
    server.found['dune'] = [_movie('dune-hd', 'Dune')];
    server.inLibrary['hd'] = ['dune-hd'];
    final key = await pump(
      tester,
      libraries: [_library('hd', 'Movies'), _library('uhd', 'Movies 4K')],
      hidden: {'srv-1:uhd'},
    );

    await search(tester, key, 'dune');

    expect(find.textContaining('• Movies'), findsNothing);
    expect(server.libraryRequests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Load more names its page too', (tester) async {
    server.found['dune'] = [for (var i = 0; i < 100; i++) _movie('first-$i', 'Dune $i')];
    server.foundNext['dune'] = [_movie('later', 'Dune Messiah')];
    server.inLibrary['uhd'] = ['later'];
    // Tall enough that the list builds every row and the button.
    final key = await pump(
      tester,
      libraries: [_library('hd', 'Movies'), _library('uhd', 'Movies 4K')],
      size: const Size(1280, 30000),
    );
    await search(tester, key, 'dune');
    server.libraryRequests.clear();

    await tester.tap(find.text(t.search.loadMoreResults));
    await tester.pumpAndSettle();

    expect(find.textContaining('2024 • Movies 4K'), findsOneWidget);
    // Far enough into each library to cover the new page.
    expect(server.libraryRequests.map((r) => r.queryParameters['Limit']).toSet(), {'200'});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('results do not wait for names, and a slow answer for an old query is ignored', (tester) async {
    server.found['dune'] = [_movie('film', 'Dune')];
    server.found['alien'] = [_movie('film', 'Alien')];
    server.inLibrary['hd'] = ['film'];
    final held = server.holdLibraries = Completer<void>();
    final key = await pump(tester, libraries: [_library('hd', 'Movies'), _library('uhd', 'Movies 4K')]);

    (key.currentState! as SearchInputFocusable).setSearchQuery('dune');
    (key.currentState! as Refreshable).refresh();
    await tester.pump();
    await tester.pump();
    expect(find.text('Dune'), findsOneWidget, reason: 'shown before any library answered');

    // The next query's lookups answer at once; the first's are still out.
    server.holdLibraries = null;
    server.inLibrary
      ..remove('hd')
      ..['uhd'] = ['film'];
    await search(tester, key, 'alien');
    expect(find.textContaining('Movies 4K'), findsOneWidget);

    server.inLibrary['hd'] = ['film'];
    held.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Movies 4K'), findsOneWidget);
    expect(find.textContaining(RegExp(r'• Movies$')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('trending leaves out owned, hidden and over-rated titles', (tester) async {
    await SettingsService.instance.write(SettingsService.discoveryRestrictionsEnabled, true);
    await SettingsService.instance.write(SettingsService.discoveryMaxMovieCertification, '12A');
    await SettingsService.instance.write(SettingsService.discoverNotInterestedForProfile('p1'), ['m:3']);
    final seerr = await _trendingSeerr(
      [
        _trendingTitle(1, 'Wanted'),
        _trendingTitle(2, 'Owned'),
        _trendingTitle(3, 'Turned down'),
        _trendingTitle(4, 'Too old for you'),
      ],
      ratings: {4: '18'},
      owned: {2},
    );
    await pump(tester, seerr: seerr);

    expect(find.text(t.search.trendingMovies), findsOneWidget);
    final row = tester.widget<HubRowList>(find.byType(HubRowList));
    expect(row.hubs.single.items.map((i) => i.title), ['Wanted']);
    expect(find.text(t.search.searchYourMedia), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV: Down goes field, chips, trending; Up comes back', (tester) async {
    TvDetectionService.debugSetTVOverride(null);
    await TvDetectionService.getInstance(forceTv: true);
    TvDetectionService.setForceTVSync(true);
    await keep(['dune', 'alien']);
    final seerr = await _trendingSeerr([_trendingTitle(1, 'A film'), _trendingTitle(5, 'A show', type: 'tv')]);
    await pump(tester, seerr: seerr, size: const Size(1280, 720));
    // Close the keyboard the field opened.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    expect(focused(), 'SearchInput');
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), 'SearchRecent_0');
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused(), 'SearchRecent_1');
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused(), 'SearchRecent_2', reason: 'Clear');
    await press(LogicalKeyboardKey.arrowDown);
    final movies = focused();
    expect(movies, isNot(startsWith('Search')));
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), isNot(movies));
    await press(LogicalKeyboardKey.arrowUp);
    expect(focused(), movies);
    await press(LogicalKeyboardKey.arrowUp);
    expect(focused(), 'SearchRecent_0');
    // Back to the field, which opens its keyboard as it always does.
    await press(LogicalKeyboardKey.arrowUp);
    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    expect(focused(), 'SearchInput');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV: a chip runs its search and focus lands on the first result', (tester) async {
    TvDetectionService.debugSetTVOverride(null);
    await TvDetectionService.getInstance(forceTv: true);
    TvDetectionService.setForceTVSync(true);
    await keep(['dune']);
    server.found['dune'] = [_movie('dune', 'Dune')];
    await pump(tester, size: const Size(1280, 720));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(server.searches, ['dune']);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'SearchFirstResult');
    expect(find.byKey(const Key('tv_virtual_keyboard_panel')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
