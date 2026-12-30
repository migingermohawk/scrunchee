import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/screens/row_items_grid_screen.dart';
import 'package:scrunchee/services/row_item_limit.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';
import 'package:scrunchee/widgets/hub_section.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-AA39: every row shows the row length (Settings → Display →
/// Titles per Row, default 10), then View All.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Widget wrap(Widget child) => TranslationProvider(
    child: InputModeTracker(
      child: MaterialApp(
        theme: monoTheme(dark: true),
        home: Scaffold(body: child),
      ),
    ),
  );

  /// Scrolls the row until [finder] is built (the row is a lazy list).
  Future<void> scrollRowTo(WidgetTester tester, Finder finder) => tester.dragUntilVisible(
    finder,
    find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.horizontal).first,
    const Offset(-300, 0),
  );

  GenericHubRow<String> buildRow({
    Key? key,
    required int count,
    bool limitItems = true,
    VoidCallback? onViewAll,
    VoidCallback? onViewAllTrimmed,
  }) => GenericHubRow<String>(
    key: key,
    items: [for (var i = 0; i < count; i++) 'item $i'],
    rowKey: 'row',
    title: 'Row',
    icon: Icons.movie,
    limitItems: limitItems,
    onViewAll: onViewAll,
    hasMore: onViewAll != null,
    onViewAllTrimmed: onViewAllTrimmed,
    cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
        SizedBox(width: width, height: height, child: Text(item)),
    onActivate: (_) {},
  );

  test('normalize snaps to 5–30 in steps of 5', () {
    expect(RowItemLimit.normalize(10), 10);
    expect(RowItemLimit.normalize(12), 10);
    expect(RowItemLimit.normalize(13), 15);
    expect(RowItemLimit.normalize(0), 5);
    expect(RowItemLimit.normalize(99), 30);
  });

  test('fetchSize is at least the preview size, more when the row is longer', () async {
    expect(RowItemLimit.fetchSize(), 20);
    await SettingsService.instance.write(SettingsService.rowItemLimit, 30);
    expect(RowItemLimit.fetchSize(), 30);
  });

  testWidgets('a row longer than the limit shows 10 titles, then View All', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    var opened = false;
    await tester.pumpWidget(wrap(buildRow(key: key, count: 15, onViewAllTrimmed: () => opened = true)));
    await tester.pumpAndSettle();

    expect(key.currentState!.itemCount, 11);
    await scrollRowTo(tester, find.text(t.common.viewAll));
    expect(find.text('item 9'), findsOneWidget);
    expect(find.text('item 10'), findsNothing);

    await tester.tap(find.text(t.common.viewAll));
    expect(opened, isTrue);
  });

  testWidgets('changing the setting re-trims a row that is already showing', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key, count: 15, onViewAllTrimmed: () {})));
    await tester.pumpAndSettle();
    expect(key.currentState!.itemCount, 11);

    await SettingsService.instance.write(SettingsService.rowItemLimit, 5);
    await tester.pumpAndSettle();
    expect(key.currentState!.itemCount, 6);
  });

  testWidgets('a row within the limit has no View All of its own', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key, count: 8, onViewAllTrimmed: () {})));
    await tester.pumpAndSettle();
    expect(key.currentState!.itemCount, 8);
    expect(find.text(t.common.viewAll), findsNothing);
  });

  testWidgets('limitItems: false keeps every item (a season of episodes)', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key, count: 15, limitItems: false, onViewAllTrimmed: () {})));
    await tester.pumpAndSettle();
    expect(key.currentState!.itemCount, 15);
  });

  testWidgets('a trimmed row prefers its own View All over the trimmed fallback', (tester) async {
    var own = false;
    var fallback = false;
    await tester.pumpWidget(
      wrap(buildRow(count: 15, onViewAll: () => own = true, onViewAllTrimmed: () => fallback = true)),
    );
    await tester.pumpAndSettle();
    await scrollRowTo(tester, find.text(t.common.viewAll));
    await tester.tap(find.text(t.common.viewAll));
    expect(own, isTrue);
    expect(fallback, isFalse);
  });

  testWidgets("a Cast row's View All opens a grid of every cast member", (tester) async {
    final hub = MediaHub(
      id: 'cast',
      title: 'Cast',
      type: 'person',
      items: [
        for (var i = 0; i < 12; i++)
          MediaItem(
            id: 'actor_$i',
            backend: MediaBackend.jellyfin,
            kind: MediaKind.unknown,
            title: 'Actor $i',
            parentTitle: 'Role $i',
          ),
      ],
    );
    await tester.pumpWidget(wrap(HubSection(hub: hub, icon: Icons.person, onActivateOverride: (_) => true)));
    await tester.pumpAndSettle();
    await scrollRowTo(tester, find.text(t.common.viewAll));
    expect(find.text('Actor 10'), findsNothing);

    await tester.tap(find.text(t.common.viewAll));
    await tester.pumpAndSettle();

    expect(find.byType(RowItemsGridScreen<MediaItem>), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Actor 11'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Actor 11'), findsOneWidget);
  });
}
