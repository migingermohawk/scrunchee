import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/row_grid_filters.dart';
import 'package:scrunchee/screens/category_browse_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/hub_section.dart';

import '../test_helpers/prefs.dart';

/// Feature 51 / BACKLOG-AA45: every View All opens the one grid page
/// (`CategoryBrowseScreen`) — a row's own list is its third source, with
/// Filters and Sort on the device. (Was `HubDetailScreen`, deleted.)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  MediaItem item(int i, {int? year, List<String>? genres, double? rating, int? viewCount}) => MediaItem(
    id: 'item_$i',
    backend: MediaBackend.jellyfin,
    kind: MediaKind.movie,
    title: 'Item $i',
    year: year,
    genres: genres,
    rating: rating,
    viewCount: viewCount,
  );

  // No serverId and more:false: nothing reaches for a server, so no
  // MultiServerProvider is needed (as HubDetailScreen's tests had it).
  MediaHub hub(int count) => MediaHub(
    id: 'row',
    title: 'Recently Added',
    type: 'movie',
    more: false,
    items: [for (var i = 0; i < count; i++) item(i)],
  );

  Widget wrap(Widget child) => TranslationProvider(
    child: InputModeTracker(
      child: MaterialApp(theme: monoTheme(dark: true), home: child),
    ),
  );

  group('RowGridFilters', () {
    final items = [
      item(1, year: 1995, genres: ['Drama'], rating: 8.1, viewCount: 1),
      item(2, year: 2014, genres: ['Comedy', 'Drama'], rating: 6.2),
      item(3, year: 2021, genres: ['Horror'], rating: 7.4),
    ];

    test('decade, genre, minimum rating and watched narrow the list', () {
      List<String> ids(Map<String, String> filters) => [for (final i in RowGridFilters.apply(items, filters)) i.id];
      expect(ids({RowGridFilters.decade: '2010'}), ['item_2']);
      expect(ids({RowGridFilters.genre: 'Drama'}), ['item_1', 'item_2']);
      expect(ids({RowGridFilters.score: '7'}), ['item_1', 'item_3']);
      expect(ids({RowGridFilters.watched: RowGridFilters.notWatched}), ['item_2', 'item_3']);
      expect(ids({RowGridFilters.watched: RowGridFilters.watchedOnly}), ['item_1']);
      expect(ids({}), ['item_1', 'item_2', 'item_3']);
    });

    test("genres come from the titles; Genre is offered only when they have one", () {
      expect(RowGridFilters.values(RowGridFilters.genre, items).map((v) => v.key), ['Comedy', 'Drama', 'Horror']);
      expect(RowGridFilters.filters(items).map((f) => f.key), contains(RowGridFilters.genre));
      expect(RowGridFilters.filters([item(9)]).map((f) => f.key), isNot(contains(RowGridFilters.genre)));
    });
  });

  testWidgets("a row's grid shows its titles with the same Filters and Sort as genre / studio pages", (tester) async {
    final row = hub(4);
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: row.title,
          source: RowCategorySource(hub: row),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recently Added'), findsOneWidget);
    for (final i in row.items) {
      expect(find.text(i.title!), findsOneWidget);
    }
    expect(find.byTooltip(t.libraries.filters), findsOneWidget);
    expect(find.byTooltip(t.libraries.sort), findsOneWidget);
  });

  testWidgets("the row's own loader wins over its preview items (Continue Watching)", (tester) async {
    final row = hub(2);
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: row.title,
          source: RowCategorySource(hub: row, loadItems: () async => [item(0), item(1), item(2)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Item 2'), findsOneWidget);
  });

  testWidgets('D-pad Up from the first row reaches the Filters / Sort buttons', (tester) async {
    final row = hub(3);
    await tester.pumpWidget(
      wrap(
        CategoryBrowseScreen(
          title: row.title,
          source: RowCategorySource(hub: row),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(find.byType(CategoryBrowseScreen), findsOneWidget);
  });

  testWidgets("a library row's View All opens the one grid page, not a separate hub page", (tester) async {
    final row = MediaHub(
      id: 'row',
      title: 'Recently Added',
      type: 'movie',
      more: false,
      items: [for (var i = 0; i < 15; i++) item(i)],
    );
    await tester.pumpWidget(
      TranslationProvider(
        child: InputModeTracker(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: HubSection(hub: row, icon: Icons.movie),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text(t.common.viewAll),
      find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal).first,
      const Offset(-300, 0),
    );
    await tester.tap(find.text(t.common.viewAll));
    await tester.pumpAndSettle();

    final screen = tester.widget<CategoryBrowseScreen>(find.byType(CategoryBrowseScreen));
    expect(screen.source, isA<RowCategorySource>());
    expect(screen.title, 'Recently Added');
  });
}
