import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';

import '../test_helpers/prefs.dart';

/// [GenericHubRow.trailing]/[GenericHubRow.onActivateOverride] (BACKLOG-Y9
/// phase 3.2): the shared row engine's first async-loading trailing slot —
/// needed once a real TV consumer (media_detail_screen.dart's paginated
/// season-episode hubs) has content that can be loading, failed, or a
/// plain "View All" link, not just the latter. `trailing: null` (every
/// caller before phase 3.2) must render byte-for-byte what `hasMore` alone
/// used to.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  // The trailing slot renders on touch too (2026-10-17, user request — it
  // used to be keyboard/remote only). Most tests below drive it by D-pad,
  // so they still enter keyboard mode first, as the real app does the
  // moment a keyboard/remote is used.
  Widget wrap(Widget child) => InputModeTracker(
    child: MaterialApp(
      theme: monoTheme(dark: true),
      home: Scaffold(body: child),
    ),
  );

  Future<void> enterKeyboardMode(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
  }

  GenericHubRow<String> buildRow({
    Key? key,
    bool hasMore = false,
    VoidCallback? onViewAll,
    HubRowTrailing? trailing,
    VoidCallback? onRetryTrailing,
    FutureOr<bool> Function(String item)? onActivateOverride,
    void Function(String item)? onActivate,
    bool showsCaption = true,
    List<String> items = const ['a', 'b'],
  }) {
    return GenericHubRow<String>(
      key: key,
      showsCaption: showsCaption,
      items: items,
      rowKey: 'test_row',
      title: 'Row',
      icon: Icons.movie,
      hasMore: hasMore,
      onViewAll: onViewAll,
      trailing: trailing,
      onRetryTrailing: onRetryTrailing,
      onActivateOverride: onActivateOverride,
      cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
          SizedBox(width: width, height: height, child: Text(item)),
      onActivate: onActivate ?? (_) {},
    );
  }

  testWidgets('trailing:null with hasMore true still shows the plain View All tile (unchanged default)', (
    tester,
  ) async {
    var viewAllTapped = false;
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key, hasMore: true, onViewAll: () => viewAllTapped = true)));
    await tester.pumpAndSettle();
    await enterKeyboardMode(tester);

    expect(find.text(t.common.viewAll), findsOneWidget);
    // Keyboard mode disables pointer hit-testing on this row (real app
    // behavior — once you're driving via remote/keyboard, a stray touch
    // shouldn't also register) — activate via focus + SELECT instead of tap,
    // same as a real TV remote would reach this tile.
    key.currentState!.requestFocusAt(2);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(viewAllTapped, isTrue);
  });

  testWidgets('touch: the View All tile shows at the end of the row and a tap opens it', (tester) async {
    var viewAll = 0;
    await tester.pumpWidget(wrap(buildRow(hasMore: true, onViewAll: () => viewAll++)));
    await tester.pump();
    expect(find.text(t.common.viewAll), findsOneWidget);
    await tester.tap(find.text(t.common.viewAll));
    await tester.pump();
    expect(viewAll, 1);
  });

  testWidgets('trailing: loading shows a spinner and swallows activation', (tester) async {
    var retried = false;
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(
      wrap(buildRow(key: key, trailing: HubRowTrailing.loading, onRetryTrailing: () => retried = true)),
    );
    // Not pumpAndSettle: CircularProgressIndicator's indeterminate spinner
    // animates forever, so settling never completes.
    await tester.pump();
    await enterKeyboardMode(tester);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(t.common.retry), findsNothing);
    expect(find.text(t.common.viewAll), findsNothing);

    // SELECT on the loading tile does nothing (no tap/select handler wired
    // at all while a fetch is already in flight).
    key.currentState!.requestFocusAt(2);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(retried, isFalse);
  });

  testWidgets('trailing: error shows a retry tile and calls onRetryTrailing when activated', (tester) async {
    var retried = false;
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(
      wrap(buildRow(key: key, trailing: HubRowTrailing.error, onRetryTrailing: () => retried = true)),
    );
    await tester.pumpAndSettle();
    await enterKeyboardMode(tester);

    expect(find.text(t.common.retry), findsOneWidget);
    key.currentState!.requestFocusAt(2);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(retried, isTrue);
  });

  // UI-31: a row whose load failed has no cards; its retry tile used to give
  // way to the "no items" line, so there was nothing to retry with.
  testWidgets('trailing: error on a row with no cards still shows the retry tile', (tester) async {
    var retried = false;
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(
      wrap(buildRow(key: key, items: const [], trailing: HubRowTrailing.error, onRetryTrailing: () => retried = true)),
    );
    await tester.pumpAndSettle();
    await enterKeyboardMode(tester);

    expect(find.text(t.common.retry), findsOneWidget);
    expect(find.text(t.messages.noItemsAvailable), findsNothing);
    key.currentState!.requestFocusAtStart();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(retried, isTrue);
  });

  testWidgets('trailing: none renders no trailing tile at all, even with hasMore true', (tester) async {
    await tester.pumpWidget(wrap(buildRow(hasMore: true, trailing: HubRowTrailing.none)));
    await tester.pumpAndSettle();

    expect(find.text(t.common.viewAll), findsNothing);
  });

  testWidgets('onActivateOverride returning true suppresses the default onActivate', (tester) async {
    var overrideCalled = false;
    var defaultCalled = false;
    final key = GlobalKey<GenericHubRowState<String>>();

    await tester.pumpWidget(
      wrap(
        buildRow(
          key: key,
          onActivateOverride: (item) {
            overrideCalled = true;
            return true;
          },
          onActivate: (_) => defaultCalled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(0);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(overrideCalled, isTrue);
    expect(defaultCalled, isFalse);
  });

  testWidgets('onActivateOverride returning false falls through to the default onActivate', (tester) async {
    var defaultCalled = false;
    final key = GlobalKey<GenericHubRowState<String>>();

    await tester.pumpWidget(
      wrap(buildRow(key: key, onActivateOverride: (item) => false, onActivate: (_) => defaultCalled = true)),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(0);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(defaultCalled, isTrue);
  });

  // Feature 44 TV (2026-10-17): in a row with captions the View All tile
  // was poster + caption tall, so it stood taller than the posters.
  testWidgets('with captions, the View All tile is as tall as the posters', (tester) async {
    await tester.pumpWidget(wrap(buildRow(hasMore: true, onViewAll: () {})));
    await tester.pumpAndSettle();

    // The test cards fill the whole slot (poster + 33 px caption band off
    // TV); the tile must stop at the poster.
    final slotHeight = tester.getSize(find.ancestor(of: find.text('a'), matching: find.byType(SizedBox)).first).height;
    final tile = find.ancestor(of: find.text(t.common.viewAll), matching: find.byType(Container)).first;
    expect(tester.getSize(tile).height, closeTo(slotHeight - 33, 0.5));
    expect(tester.getTopLeft(tile).dy, lessThan(tester.getTopLeft(find.text('a')).dy + 1));
  });
}
