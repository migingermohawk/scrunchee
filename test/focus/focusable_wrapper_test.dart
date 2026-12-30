import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focus_ring.dart';
import 'package:scrunchee/focus/focusable_wrapper.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';

/// The wrapper's focus chrome (scale Transform + border AnimatedContainer)
/// must only exist in keyboard/d-pad mode: on touch it is pure dead weight
/// multiplied by every card in a grid (see library scroll jank).
void main() {
  Finder chromeIn(Type type) => find.descendant(of: find.byType(FocusableWrapper), matching: find.byType(type));

  Widget buildWrapper() => Scaffold(
    body: FocusableWrapper(onSelect: () {}, child: const SizedBox(width: 10, height: 10)),
  );

  testWidgets('pointer mode builds no focus chrome around the child', (tester) async {
    await tester.pumpWidget(MaterialApp(home: buildWrapper()));

    expect(chromeIn(Transform), findsNothing);
    expect(chromeIn(AnimatedContainer), findsNothing);
    // The Focus node stays mounted so d-pad traversal finds the card the
    // moment keyboard mode activates.
    expect(chromeIn(Focus), findsWidgets);
  });

  testWidgets('keyboard mode builds the scale/border chrome', (tester) async {
    await tester.pumpWidget(InputModeTracker(child: MaterialApp(home: buildWrapper())));

    // A navigation key press flips the tracker into keyboard mode.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    expect(chromeIn(Transform), findsOneWidget);
    expect(chromeIn(AnimatedContainer), findsOneWidget);
  });

  testWidgets('mouse hover builds the scale/border chrome without keyboard focus', (tester) async {
    await tester.pumpWidget(MaterialApp(home: buildWrapper()));
    expect(chromeIn(Transform), findsNothing);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.byType(FocusableWrapper)));
    await tester.pump();

    expect(chromeIn(Transform), findsOneWidget);
    expect(chromeIn(AnimatedContainer), findsOneWidget);

    // Moving off the card removes the chrome again. The card sits at the
    // Scaffold body's top-left corner with no padding, so Offset.zero would
    // still be inside its bounds — move somewhere definitely outside it.
    await gesture.moveTo(const Offset(700, 500));
    await tester.pump();

    expect(chromeIn(Transform), findsNothing);
    expect(chromeIn(AnimatedContainer), findsNothing);
  });

  testWidgets('focusing in pointer mode works without a pre-built controller', (tester) async {
    final node = FocusNode(debugLabel: 'card');
    addTearDown(node.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusableWrapper(focusNode: node, onSelect: () {}, child: const SizedBox(width: 10, height: 10)),
        ),
      ),
    );

    // The AnimationController is created lazily on first focus; gaining and
    // losing focus in pointer mode must not throw.
    node.requestFocus();
    await tester.pump();
    node.unfocus();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('a reordered row moves the focus ring with the focused item, not its old position', (tester) async {
    final a = FocusNode(debugLabel: 'a');
    final b = FocusNode(debugLabel: 'b');
    addTearDown(a.dispose);
    addTearDown(b.dispose);

    // Unkeyed, like a list whose order changes after the first load.
    Widget row(List<FocusNode> nodes) => InputModeTracker(
      child: MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              for (final n in nodes)
                FocusableWrapper(focusNode: n, onSelect: () {}, child: const SizedBox(width: 40, height: 40)),
            ],
          ),
        ),
      ),
    );

    double ringAt(int index) {
      final container = tester.widget<AnimatedContainer>(
        find.descendant(of: find.byType(FocusableWrapper).at(index), matching: find.byType(AnimatedContainer)),
      );
      final decoration = container.decoration;
      return decoration is FocusRingDecoration ? decoration.visible : 0;
    }

    await tester.pumpWidget(row([a, b]));
    // A navigation key flips the tracker into keyboard mode; then focus the first item.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    a.requestFocus();
    await tester.pumpAndSettle();
    expect(ringAt(0), 1);
    expect(ringAt(1), 0);

    // Same states, nodes swapped: the focused item (a) is now second.
    await tester.pumpWidget(row([b, a]));
    a.requestFocus();
    await tester.pumpAndSettle();
    expect(a.hasFocus, isTrue);
    expect(ringAt(0), 0);
    expect(ringAt(1), 1);
  });

  // TV feedback 2026-11-07: every ring sits flush on its item's edge.
  testWidgets('the focus ring has no gap', (tester) async {
    await tester.pumpWidget(InputModeTracker(child: MaterialApp(home: buildWrapper())));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final ring = tester.widget<AnimatedContainer>(chromeIn(AnimatedContainer)).decoration as FocusRingDecoration;
    expect(ring.gap, 0);
  });

  // TV feedback 2026-11-06: only posters and row cards pop out; pills, buttons and the sidebar keep
  // the ring alone.
  group('pop-out', () {
    double scaleOf(WidgetTester tester) => tester.widget<Transform>(chromeIn(Transform)).transform.getMaxScaleOnAxis();

    Future<void> focusWrapper(WidgetTester tester, {required bool isCard}) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        InputModeTracker(
          child: MaterialApp(
            home: Scaffold(
              body: FocusableWrapper(
                focusNode: node,
                isCard: isCard,
                onSelect: () {},
                child: const SizedBox(width: 10, height: 10),
              ),
            ),
          ),
        ),
      );
      // A key press switches to keyboard mode (and may already move focus onto the wrapper), then
      // focus arrives again with keyboard mode on, as it does with a remote.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      node.unfocus();
      await tester.pump();
      node.requestFocus();
      await tester.pumpAndSettle();
    }

    testWidgets('a card grows on focus', (tester) async {
      await focusWrapper(tester, isCard: true);
      expect(scaleOf(tester), greaterThan(1.0));
    });

    testWidgets('anything else keeps its size', (tester) async {
      await focusWrapper(tester, isCard: false);
      expect(scaleOf(tester), 1.0);
    });
  });
}
