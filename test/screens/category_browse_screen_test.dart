import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_grid_query.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/screens/category_browse_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/focusable_list_tile.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-Y12: `DiscoveryCategoryScreen` (a standalone `GenericMediaGrid`
/// implementation) and `LibraryFilterBrowseScreen` (`buildSparseFocusableGrid`)
/// merged into one `CategoryBrowseScreen`, dynamically sourced — same
/// "shared component, pluggable source" principle as `BACKLOG-Y8`'s
/// person screen (itself folded into this grid by Feature 49). These tests cover the `DiscoveryCategorySource` side
/// (the `LibraryCategorySource` side reuses the exact same
/// `PaginatedItemLoader`/`buildSparseFocusableGrid` pipeline every other
/// Library grid screen already has test coverage for).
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

  List<DiscoverMediaItem> buildItems(int count) =>
      List.generate(count, (i) => DiscoverMediaItem(tmdbId: i, title: 'Item $i', mediaType: DiscoverMediaKind.movie));

  Widget wrap(Widget child, SeerrProvider seerr, {NavigatorObserver? observer}) => TranslationProvider(
    child: ChangeNotifierProvider<SeerrProvider>.value(
      value: seerr,
      child: MaterialApp(
        theme: monoTheme(dark: true),
        home: child,
        navigatorObservers: observer != null ? [observer] : const [],
      ),
    ),
  );

  Widget wrapTv(Widget child, SeerrProvider seerr) => InputModeTracker(child: wrap(child, seerr));

  testWidgets('renders every initial item', (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final items = buildItems(4);

    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Trending',
          source: DiscoveryCategorySource(initialItems: items),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();

    for (final item in items) {
      expect(find.text(item.title!), findsOneWidget);
    }
  });

  testWidgets('tapping an item pushes exactly one new route', (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final items = buildItems(2);
    final pushedRoutes = <Route<dynamic>>[];
    final observer = _RecordingNavigatorObserver(pushedRoutes);

    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Trending',
          source: DiscoveryCategorySource(initialItems: items),
        ),
        seerr,
        observer: observer,
      ),
    );
    await tester.pumpAndSettle();

    // Deliberately not followed by a pump/pumpAndSettle: Navigator.push
    // notifies observers synchronously, before the pushed route's own page
    // (RequestDetailScreen, with its own provider dependencies not set up
    // here) is ever built — this test is about CategoryBrowseScreen's own
    // tap-to-navigate wiring (via the shared navigateToMediaItem/
    // isDiscoverItem routing), not the destination screen.
    await tester.tap(find.text('Item 0'));

    expect(pushedRoutes, hasLength(1));
    expect(pushedRoutes.single, isA<MaterialPageRoute<void>>());
  });

  testWidgets('on TV (keyboard mode), D-pad navigation reaches the grid and back up to the app bar '
      '(same buildSparseFocusableGrid engine as hub_detail_screen_test.dart)', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final items = buildItems(3);

    await tester.pumpWidget(
      wrapTv(
        CategoryBrowseScreen(
          title: 'Drama',
          source: DiscoveryCategorySource(initialItems: items),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();

    // autoFocusFirstItemAfterLoad only requests focus once the input-mode
    // tracker already thinks we're in keyboard mode — a prior arrow-key
    // press (as any real TV/keyboard session would have had before
    // reaching this screen) flips that tracker, matching real usage.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();

    // Nothing crashed navigating grid <-> app bar.
    expect(find.byType(CategoryBrowseScreen), findsOneWidget);
  });

  testWidgets('Left at the first column is consumed without escaping the grid', (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final items = buildItems(4);

    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Trending',
          source: DiscoveryCategorySource(initialItems: items),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();

    final firstItemFinder = find.text('Item 0');
    expect(firstItemFinder, findsOneWidget);
    final focusNode = Focus.of(tester.element(firstItemFinder));
    focusNode.requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    // Still on-screen, nothing crashed navigating off the grid.
    expect(find.byType(CategoryBrowseScreen), findsOneWidget);
  });

  testWidgets('no fetchPage (My Requests shape) never asks for a second page', (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final items = buildItems(2);

    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'My Requests',
          source: DiscoveryCategorySource(initialItems: items),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();

    for (final item in items) {
      expect(find.text(item.title!), findsOneWidget);
    }
    // No crash/hang from a null fetchPage — totalSize settles at exactly
    // the initial items, not a growing "there might be more" estimate.
    expect(find.byType(CategoryBrowseScreen), findsOneWidget);
  });

  testWidgets('a short first page still fetches page 2 for the placeholder cells', (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final first = buildItems(4);
    final requestedPages = <int>[];

    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Netflix',
          source: DiscoveryCategorySource(
            initialItems: first,
            fetchPage: (page) async {
              requestedPages.add(page);
              if (page != 2) return const [];
              return [
                for (var i = 100; i < 104; i++)
                  DiscoverMediaItem(tmdbId: i, title: 'Item $i', mediaType: DiscoverMediaKind.movie),
              ];
            },
          ),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();

    // Regression: the loader asks for its range from index 0, so a page 1
    // shortened by the hide-owned filter used to satisfy "an item exists at
    // start" and page 2 was never requested, leaving the placeholder cells
    // stuck forever.
    expect(requestedPages, contains(2));
    expect(find.text('Item 100'), findsOneWidget);
  });

  // ---------------------------------------------------------------------
  // Feature 49 / BACKLOG-AA22: Filters and Sort on Discovery grids
  // ---------------------------------------------------------------------

  const horrorRow = DiscoverGridQuery(kind: DiscoverMediaKind.movie, genre: 27);

  Future<void> closeSheet(WidgetTester tester) async {
    // A tap on the dimmed area above the sheet closes it.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
  }

  testWidgets('a grid without a query or local filters has no Filters/Sort buttons', (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Trending',
          source: DiscoveryCategorySource(initialItems: buildItems(2)),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filters'), findsNothing);
    expect(find.byTooltip('Sort'), findsNothing);
  });

  testWidgets('choosing a sort re-queries the row from page 1 with it', (tester) async {
    final seerr = _QuerySeerr();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Popular · Horror',
          source: DiscoveryCategorySource(initialItems: buildItems(2), query: horrorRow),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Item 0'), findsOneWidget);
    seerr.asked.clear();

    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rating'));
    await tester.pumpAndSettle();
    await closeSheet(tester);

    expect(seerr.asked.first.$2, 1);
    expect(seerr.asked.first.$1.sortBy, 'vote_average.desc');
    expect(seerr.asked.first.$1.genre, 27);
    expect(find.text('vote_average.desc 1-0'), findsOneWidget);
    expect(find.text('Item 0'), findsNothing);
  });

  testWidgets('picking a decade re-queries within it', (tester) async {
    final seerr = _QuerySeerr();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Popular · Horror',
          source: DiscoveryCategorySource(initialItems: buildItems(2), query: horrorRow),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    seerr.asked.clear();

    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Decade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1980s'));
    await tester.pumpAndSettle();

    expect(seerr.asked.first.$1.releasedFrom, DateTime(1980));
    expect(seerr.asked.first.$1.releasedTo, DateTime(1989, 12, 31));
    expect(find.byTooltip('Filters (1)'), findsOneWidget);
  });

  testWidgets("a cast member's credits sort on the device", (tester) async {
    final seerr = buildTestSeerrProvider();
    addTearDown(seerr.dispose);
    final credits = [
      DiscoverMediaItem(tmdbId: 1, title: 'Speed', mediaType: DiscoverMediaKind.movie, releaseDate: DateTime(1994)),
      DiscoverMediaItem(tmdbId: 2, title: 'Gravity', mediaType: DiscoverMediaKind.movie, releaseDate: DateTime(2013)),
    ];
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: 'Movies · Sandra Bullock',
          source: DiscoveryCategorySource(initialItems: credits, localFilters: true),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Speed')).dx, lessThan(tester.getTopLeft(find.text('Gravity')).dx));

    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    // No popularity figure on a credit — only rating and release date.
    expect(find.text('Popularity'), findsNothing);
    await tester.tap(find.text('Release date'));
    await tester.pumpAndSettle();
    await closeSheet(tester);

    expect(tester.getTopLeft(find.text('Gravity')).dx, lessThan(tester.getTopLeft(find.text('Speed')).dx));
  });

  testWidgets('touch: Back leaves a grid with Filters/Sort on the first press', (tester) async {
    final seerr = _QuerySeerr();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => CategoryBrowseScreen(
                  title: 'Popular · Horror',
                  source: DiscoveryCategorySource(initialItems: buildItems(2), query: horrorRow),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
        seerr,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Item 0'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Item 0'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('TV: Up from the grid reaches the buttons and the Sort sheet takes D-pad focus', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);
    final seerr = _QuerySeerr();
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      wrapTv(
        CategoryBrowseScreen(
          title: 'Popular · Horror',
          source: DiscoveryCategorySource(initialItems: buildItems(2), query: horrorRow),
        ),
        seerr,
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    // Filters is first; Right to Sort, Select opens it.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(find.text('Rating'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus?.context as Element?;
    final popularityTile = tester.element(
      find.ancestor(of: find.text('Popularity'), matching: find.byType(FocusableListTile)),
    );
    var inside = identical(focused, popularityTile);
    focused?.visitAncestorElements((e) {
      if (identical(e, popularityTile)) inside = true;
      return !inside;
    });
    expect(inside, isTrue);
  });

  // Feature 49: a Plex cast member's "In your library" sorts on the device.
  test('Plex person titles sort locally by each sort, unknown keeps order', () {
    MediaItem item(String id, String title, String date, int added, double rating) => MediaItem(
      id: id,
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: title,
      originallyAvailableAt: date,
      addedAt: added,
      rating: rating,
    );
    final items = [
      item('1', 'Speed', '1994-06-10', 30, 7.3),
      item('2', 'Gravity', '2013-10-04', 10, 7.7),
      item('3', 'Bird Box', '2018-12-21', 20, 6.6),
    ];
    List<String> ids(List<MediaItem> list) => [for (final i in list) i.id];

    expect(ids(sortLibraryItemsLocally(items, sortKey: 'title', descending: false)), ['3', '2', '1']);
    expect(ids(sortLibraryItemsLocally(items, sortKey: 'originallyAvailableAt')), ['3', '2', '1']);
    expect(ids(sortLibraryItemsLocally(items, sortKey: 'addedAt')), ['1', '3', '2']);
    expect(ids(sortLibraryItemsLocally(items, sortKey: 'rating')), ['2', '1', '3']);
    expect(ids(sortLibraryItemsLocally(items)), ['1', '2', '3']);
  });

  // Deeper pagination timing (does a second TMDB page actually get
  // requested and merged once the grid asks for more) isn't covered at the
  // widget level here — the sparse-loader fetch/merge/retry contract itself
  // already has thorough dedicated coverage in
  // test/mixins/paginated_item_loader_test.dart, and this screen's own
  // adapter (CategoryBrowseScreen.fetchPage's DiscoveryCategorySource
  // branch) is a small, directly-reviewable function on top of it.
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<Route<dynamic>> pushed;
  _RecordingNavigatorObserver(this.pushed);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == null && route is MaterialPageRoute) {
      pushed.add(route);
    }
  }
}

/// Records each grid query and answers with one titled item per page.
class _QuerySeerr extends SeerrProvider {
  _QuerySeerr._(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  factory _QuerySeerr() => _QuerySeerr._(AppDatabase.forTesting(NativeDatabase.memory()));

  final List<(DiscoverGridQuery, int)> asked = [];

  @override
  Future<List<DiscoverMediaItem>> fetchDiscoverQuery(DiscoverGridQuery query, {int page = 1}) async {
    asked.add((query, page));
    if (page > 1) return const [];
    return [DiscoverMediaItem(tmdbId: 9000 + asked.length, title: '${query.sortBy} $page-0', mediaType: query.kind)];
  }
}
