import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focusable_action_bar.dart';

/// Real device report (2026-09-20): a media detail screen's full TV action
/// set (up to 9 buttons — play/trailer/shuffle/download/watched/media-source/
/// more/comments/ratings) could exceed the available width on a real TV. The
/// bare `Row` this bar used had no scroll/wrap of its own, so the overflow
/// silently clipped in a release build (no error, just gone) — taking the
/// TV-only comments/ratings buttons at the end of the row with it, since
/// nothing else on TV can reach them. Fixed by wrapping the row in a
/// horizontally-scrollable view that auto-scrolls the focused button into
/// view, matching how every other overflowing row in this app already
/// behaves.
void main() {
  testWidgets('scrolls an off-screen button into view when D-pad focus reaches it', (tester) async {
    final key = GlobalKey<FocusableActionBarState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            // Narrow enough that 6 wide buttons can't all fit — the same
            // overflow shape the real device hit, just deliberately forced
            // instead of depending on a real screen's exact width.
            child: SizedBox(
              width: 220,
              child: FocusableActionBar(
                key: key,
                actions: [
                  for (var i = 0; i < 6; i++)
                    FocusableAction(
                      debugLabel: 'action_$i',
                      icon: Icons.circle,
                      onPressed: () {},
                      builder: (context, state) => SizedBox(width: 60, height: 60, child: Icon(Icons.circle)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    key.currentState!.requestFocusOnFirst();
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'action_0');

    // Walk focus all the way to the last (6th) button — off-screen at this
    // viewport width without the scroll fix.
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'action_5');

    // ensureVisible's scroll is animated — needs the animation to actually
    // run to completion, not just one more frame at a fixed later time.
    await tester.pumpAndSettle();

    final lastButtonRect = tester.getRect(find.byWidgetPredicate((w) => w is Icon && w.icon == Icons.circle).last);
    final viewport = tester.getRect(find.byType(SingleChildScrollView));

    // The focused button's own bounds must now sit fully inside the
    // scrollable viewport — the bug this guards against left it scrolled
    // past the right edge (or never scrolled at all), invisible and
    // unreachable even though focus had genuinely moved to it.
    expect(lastButtonRect.left, greaterThanOrEqualTo(viewport.left - 0.5));
    expect(lastButtonRect.right, lessThanOrEqualTo(viewport.right + 0.5));
  });

  // UI-23: a title page on a phone puts its main button on a line of its own.
  testWidgets('firstOnOwnLine: down and up cross the lines, left and right stay on one', (tester) async {
    final key = GlobalKey<FocusableActionBarState>();
    var wentUp = 0;
    var wentDown = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FocusableActionBar(
              key: key,
              firstOnOwnLine: true,
              spacing: 12,
              onNavigateUp: () => wentUp++,
              onNavigateDown: () => wentDown++,
              actions: [
                for (final name in ['main', 'left', 'right'])
                  FocusableAction(debugLabel: name, icon: Icons.circle, onPressed: () {}),
              ],
            ),
          ),
        ),
      ),
    );

    final buttons = find.byType(IconButton);
    expect(tester.getTopLeft(buttons.at(1)).dy, tester.getBottomLeft(buttons.at(0)).dy + 12);
    expect(tester.getTopLeft(buttons.at(2)).dy, tester.getTopLeft(buttons.at(1)).dy);
    expect(tester.getCenter(buttons.at(0)).dx, moreOrLessEquals(400, epsilon: 0.5));

    String? focused() => FocusManager.instance.primaryFocus?.debugLabel;
    Future<void> press(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump();
    }

    key.currentState!.requestFocusOnFirst();
    await tester.pump();
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused(), 'main');
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), 'left');
    await press(LogicalKeyboardKey.arrowLeft);
    expect(focused(), 'left');
    await press(LogicalKeyboardKey.arrowRight);
    expect(focused(), 'right');
    await press(LogicalKeyboardKey.arrowUp);
    expect(focused(), 'main');
    expect((wentUp, wentDown), (0, 0));

    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    expect((wentUp, wentDown), (1, 1));
  });

  testWidgets('does not scroll when every button already fits', (tester) async {
    final key = GlobalKey<FocusableActionBarState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusableActionBar(
            key: key,
            actions: [
              FocusableAction(debugLabel: 'a', icon: Icons.add, onPressed: () {}),
              FocusableAction(debugLabel: 'b', icon: Icons.remove, onPressed: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    key.currentState!.requestFocusOnFirst();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.pixels, 0);
  });
}
