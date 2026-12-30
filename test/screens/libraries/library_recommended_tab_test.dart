import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_library.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/screens/libraries/tabs/library_recommended_tab.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';

import '../../test_helpers/prefs.dart';

/// Feature 45 step 1: the Recommended tab builds its rows once — TV and
/// phone/desktop render the same list through the same [HubRowList].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  MediaHub hub(String id, int count) => MediaHub(
    id: id,
    title: 'Hub $id',
    type: 'movie',
    items: [
      for (var i = 0; i < count; i++)
        MediaItem(
          id: '${id}_$i',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: 'Movie $i',
          serverId: 'server_1',
        ),
    ],
  );

  const library = MediaLibrary(
    id: 'lib_1',
    backend: MediaBackend.plex,
    title: 'Movies',
    kind: MediaKind.movie,
    serverId: 'server_1',
  );

  Future<List<String>> rowIds(WidgetTester tester, {required bool tv}) async {
    final client = _FakeClient([hub('recent', 2), hub('empty', 0), hub('genre', 1)]);
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    final provider = MultiServerProvider(manager, DataAggregationService(manager));
    addTearDown(provider.dispose);

    const recommended = LibraryRecommendedTab(library: library, isActive: true);
    // Phone/desktop renders inside the library screen's NestedScrollView.
    final Widget tab = tv
        ? recommended
        : NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverOverlapAbsorber(
                handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
                sliver: const SliverToBoxAdapter(child: SizedBox(height: 48)),
              ),
            ],
            body: recommended,
          );
    await tester.pumpWidget(
      InputModeTracker(
        child: TranslationProvider(
          child: ChangeNotifierProvider<MultiServerProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: monoTheme(dark: true),
              home: Scaffold(body: tab),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = tester.widget<HubRowList>(find.byType(HubRowList));
    expect(list.spotlight, tv);
    return list.hubs.map((h) => h.id).toList();
  }

  testWidgets('TV renders exactly the same rows as phone/desktop, empty rows left out on both', (tester) async {
    final phone = await rowIds(tester, tv: false);
    expect(phone, ['recent', 'genre']);

    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    expect(await rowIds(tester, tv: true), phone);
  });

  group('UI-17: a movie library gets more rows than Recently added', () {
    Future<void> pumpTab(
      WidgetTester tester,
      _FakeJellyfin client, {
      MediaKind kind = MediaKind.movie,
      bool tv = true,
    }) async {
      final manager = MultiServerManager()..debugRegisterClientForTesting(client);
      final provider = MultiServerProvider(manager, DataAggregationService(manager));
      addTearDown(provider.dispose);
      TvDetectionService.debugSetTVOverride(tv);
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = tv ? const Size(1920, 1080) : const Size(393, 851);
      addTearDown(tester.view.reset);
      final recommended = LibraryRecommendedTab(
        library: MediaLibrary(
          id: 'lib_1',
          backend: MediaBackend.jellyfin,
          title: 'Movies',
          kind: kind,
          serverId: 'server_1',
        ),
        isActive: true,
      );
      await tester.pumpWidget(
        InputModeTracker(
          child: TranslationProvider(
            child: ChangeNotifierProvider<MultiServerProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: monoTheme(dark: true),
                home: Scaffold(
                  body: tv
                      ? recommended
                      : NestedScrollView(
                          headerSliverBuilder: (context, _) => [
                            SliverOverlapAbsorber(
                              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
                              sliver: const SliverToBoxAdapter(child: SizedBox(height: 48)),
                            ),
                          ],
                          body: recommended,
                        ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    List<String> shown(WidgetTester tester) => [
      for (final list in tester.widgetList<HubRowList>(find.byType(HubRowList)))
        for (final hub in list.hubs) hub.id,
    ];

    for (final tv in [true, false]) {
      testWidgets("the tab doesn't wait for them; they join under its own rows (${tv ? 'TV' : 'phone'})", (
        tester,
      ) async {
        final client = _FakeJellyfin([hub('recent', 2)]);
        await pumpTab(tester, client, tv: tv);
        expect(shown(tester), ['recent']);

        client.suggestions.complete([hub('library.lib_1.0.suggested', 2), hub('library.lib_1.unwatched', 1)]);
        await tester.pumpAndSettle();
        expect(shown(tester), ['recent', 'library.lib_1.0.suggested', 'library.lib_1.unwatched']);
        expect(client.asked, ['lib_1']);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('with no rows of its own, the tab waits for them instead of saying it is empty', (tester) async {
      final client = _FakeJellyfin([]);
      await pumpTab(tester, client);
      expect(find.text(t.libraries.noRecommendations), findsNothing);

      client.suggestions.complete([hub('library.lib_1.favourites', 1)]);
      await tester.pumpAndSettle();
      expect(shown(tester), ['library.lib_1.favourites']);
    });

    testWidgets('a failure leaves the tab as it was', (tester) async {
      final client = _FakeJellyfin([hub('recent', 2)]);
      await pumpTab(tester, client);
      client.suggestions.completeError(StateError('down'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['recent']);
      expect(tester.takeException(), isNull);
    });

    testWidgets("a TV library doesn't ask for them", (tester) async {
      final client = _FakeJellyfin([hub('recent', 2)]);
      await pumpTab(tester, client, kind: MediaKind.show);
      await tester.pumpAndSettle();
      expect(client.asked, isEmpty);
      expect(shown(tester), ['recent']);
    });
  });
}

/// A Jellyfin server whose own rows answer at once and whose extra movie rows
/// answer when the test says so.
class _FakeJellyfin implements JellyfinClient {
  _FakeJellyfin(this.hubs);
  final List<MediaHub> hubs;
  final suggestions = Completer<List<MediaHub>>();
  final asked = <String>[];

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  MediaBackend get backend => MediaBackend.jellyfin;

  @override
  ServerCapabilities get capabilities => ServerCapabilities.jellyfin;

  @override
  Future<List<MediaHub>> fetchLibraryHubs(
    String libraryId, {
    required String libraryName,
    int limit = defaultHubPreviewLimit,
    bool includePlaybackHubs = true,
    MediaKind? libraryKind,
  }) async => hubs;

  @override
  Future<List<MediaHub>> fetchMovieLibrarySuggestionHubs(
    String libraryId, {
    required String libraryName,
    int limit = defaultHubPreviewLimit,
  }) {
    asked.add(libraryId);
    return suggestions.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClient implements MediaServerClient {
  _FakeClient(this.hubs);
  final List<MediaHub> hubs;

  @override
  ServerId get serverId => ServerId('server_1');

  @override
  String? get serverName => 'Server';

  @override
  MediaBackend get backend => MediaBackend.plex;

  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;

  @override
  Future<List<MediaHub>> fetchLibraryHubs(
    String libraryId, {
    required String libraryName,
    int limit = defaultHubPreviewLimit,
    bool includePlaybackHubs = true,
    MediaKind? libraryKind,
  }) async => hubs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
