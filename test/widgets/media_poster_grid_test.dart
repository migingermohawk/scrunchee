import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focus_pop_out_size.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/media_poster_grid.dart';
import 'package:scrunchee/widgets/skeleton_media_card.dart';
import 'package:scrunchee/widgets/sliver_child_memo.dart';

import '../test_helpers/prefs.dart';

/// Feature 40 (2026-10-13, real-device TV report): My/Server Requests sit
/// beside the sidebar, so their grid is narrower than a full-screen one
/// (genre View All). On TV the narrower grid keeps the full-screen column
/// count with slightly narrower cards — never a column fewer (Feature 44 TV,
/// 2026-10-17) and never stretched cards.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  Future<(Size, int)> cardSizeAndColumns(
    WidgetTester tester, {
    required double gridWidth,
    EdgeInsets? padding,
    double columnReservation = 0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              width: gridWidth,
              child: CustomScrollView(
                slivers: [
                  // Null items render skeleton placeholders at the real
                  // cell size — no providers needed.
                  MediaPosterGrid(
                    totalItems: 24,
                    itemAt: (_) => null,
                    focusNodeAt: (_) => FocusNode(),
                    padding: padding,
                    columnReservation: columnReservation,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final cards = find.byType(SkeletonMediaCard);
    final size = tester.getSize(cards.first);
    final firstRowTop = tester.getTopLeft(cards.first).dy;
    var columns = 0;
    for (final element in cards.evaluate()) {
      final top = (element.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
      if ((top - firstRowTop).abs() < 0.5) columns++;
    }
    return (size, columns);
  }

  testWidgets('TV, Focus pop-out Medium: the first row starts lower and rows sit further apart', (tester) async {
    // TV feedback 2026-11-07: on Medium and Large, grid posters grew up into the pills above the
    // grid and into the titles around them.
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);

    Future<(double, double)> firstTopAndRowGap() async {
      await cardSizeAndColumns(tester, gridWidth: 1920);
      final cards = find.byType(SkeletonMediaCard);
      final firstTop = tester.getTopLeft(cards.first).dy;
      final tops = cards.evaluate().map((e) => (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy).toSet();
      final secondRowTop = tops.where((t) => t > firstTop + 1).reduce((a, b) => a < b ? a : b);
      return (firstTop, secondRowTop - firstTop - tester.getSize(cards.first).height);
    }

    final (smallTop, smallGap) = await firstTopAndRowGap();
    await SettingsService.instance.write(SettingsService.focusPopOutSize, FocusPopOutSize.medium);
    await tester.pumpWidget(const SizedBox());
    final (mediumTop, mediumGap) = await firstTopAndRowGap();

    expect(mediumTop, greaterThan(smallTop));
    expect(mediumGap, greaterThan(smallGap));
  });

  testWidgets('TV: a grid beside the sidebar keeps the full-screen column count', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);

    final (fullSize, fullColumns) = await cardSizeAndColumns(tester, gridWidth: 1920);
    final (narrowSize, narrowColumns) = await cardSizeAndColumns(tester, gridWidth: 1920 - 220);

    expect(narrowColumns, fullColumns);
    expect(narrowSize.width, lessThan(fullSize.width));
  });

  // Feature 43: Library Browse sits beside the sidebar with its own padding
  // and the A–Z bar's reservation; on TV it must still show as many columns
  // as genre View All (Feature 44 TV: it showed 5 against View All's 6).
  testWidgets('TV: Library-style padding and the A–Z bar keep View All\'s column count', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.reset);

    final (viewAllSize, viewAllColumns) = await cardSizeAndColumns(tester, gridWidth: 1920);
    final (librarySize, libraryColumns) = await cardSizeAndColumns(
      tester,
      gridWidth: 1920 - 220,
      padding: const EdgeInsets.fromLTRB(8, 16, 48, 8),
      columnReservation: 40,
    );

    expect(libraryColumns, viewAllColumns);
    expect(librarySize.width, lessThan(viewAllSize.width));
  });

  testWidgets('off TV, the A–Z bar reservation keeps the column count', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);

    final (_, withoutBar) = await cardSizeAndColumns(tester, gridWidth: 1280, padding: const EdgeInsets.all(8));
    final (_, withBar) = await cardSizeAndColumns(
      tester,
      gridWidth: 1280,
      padding: const EdgeInsets.fromLTRB(8, 8, 48, 8),
      columnReservation: 40,
    );
    expect(withBar, withoutBar);
  });

  Widget host(Widget sliver, {double width = 1000}) => MaterialApp(
    theme: monoTheme(dark: true),
    home: Scaffold(
      body: SizedBox(
        width: width,
        child: CustomScrollView(slivers: [sliver]),
      ),
    ),
  );

  Widget fakeCard(Object item, PosterGridTile tile) => SizedBox.expand(key: ValueKey('card-$item'));

  testWidgets('onLayout and the tiles agree on the grid', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1000, 2000);
    addTearDown(tester.view.reset);

    PosterGridLayout? layout;
    final tiles = <int, PosterGridTile>{};
    await tester.pumpWidget(
      host(
        MediaPosterGrid(
          totalItems: 10,
          itemAt: (index) => index,
          onLayout: (l) => layout = l,
          cardBuilder: (context, item, tile) {
            tiles[tile.index] = tile;
            return fakeCard(item, tile);
          },
        ),
      ),
    );
    await tester.pump();

    final columns = layout!.columnCount;
    expect(columns, greaterThan(1));
    expect(tiles[0]!.inFirstRow && tiles[0]!.inFirstColumn, isTrue);
    expect(tiles[columns - 1]!.inLastColumn, isTrue);
    expect(tiles[columns]!.inFirstColumn && !tiles[columns]!.inFirstRow, isTrue);
    expect(tiles[9]!.inLastRow, isTrue);
    expect(tiles[0]!.glowSize, isNotNull);
    expect(layout!.rowHeight, greaterThanOrEqualTo(layout!.itemHeight));
  });

  testWidgets('list mode renders one row per item and decorates them', (tester) async {
    await SettingsService.instance.write(SettingsService.viewMode, ViewMode.list);
    final decorated = <int>[];
    await tester.pumpWidget(
      host(
        MediaPosterGrid(
          totalItems: 3,
          itemAt: (index) => index,
          cardBuilder: (context, item, tile) {
            expect(tile.isListMode && tile.disableScale && tile.columnCount == 1, isTrue);
            return SizedBox(height: 80, key: ValueKey('card-$item'));
          },
          decorateListItem: (index, child) {
            decorated.add(index);
            return child;
          },
        ),
      ),
    );
    await tester.pump();
    expect(decorated, [0, 1, 2]);
  });

  testWidgets('allowListMode: false keeps a grid in list mode (Downloads)', (tester) async {
    await SettingsService.instance.write(SettingsService.viewMode, ViewMode.list);
    PosterGridLayout? layout;
    await tester.pumpWidget(
      host(
        MediaPosterGrid(
          totalItems: 6,
          itemAt: (index) => index,
          allowListMode: false,
          onLayout: (l) => layout = l,
          cardBuilder: (context, item, tile) {
            expect(tile.isListMode, isFalse);
            return fakeCard(item, tile);
          },
        ),
      ),
    );
    await tester.pump();
    expect(layout, isNotNull);
  });

  testWidgets('with a card memo, a rebuild reuses built cards', (tester) async {
    final memo = SliverChildMemo<Object>();
    final items = List<Object>.generate(4, (i) => 'item$i');
    var builds = 0;
    Widget grid(int salt) => host(
      MediaPosterGrid(
        key: ValueKey(salt),
        totalItems: items.length,
        itemAt: (index) => items[index],
        cardMemo: memo,
        cardBuilder: (context, item, tile) {
          builds++;
          return fakeCard(item, tile);
        },
      ),
    );
    await tester.pumpWidget(grid(0));
    await tester.pump();
    final first = builds;
    expect(first, items.length);
    await tester.pumpWidget(grid(0));
    await tester.pump();
    expect(builds, first);
  });
}
