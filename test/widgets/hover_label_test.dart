import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/media_detail/expanding_icon_action_button.dart';

/// UI-13: under the mouse a round action button shows its label below itself,
/// without moving its neighbours; keyboard focus still widens it.
void main() {
  Widget button(String label, {bool showFocus = false}) => ExpandingIconActionButton(
    icon: const Icon(Icons.circle),
    onPressed: () {},
    label: label,
    showFocus: showFocus,
    actionSize: 48,
  );

  Widget row({String? focused}) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final name in ['First', 'Second', 'Third']) button(name, showFocus: name == focused),
    ],
  );

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  }

  Finder buttons() => find.byType(ExpandingIconActionButton);

  List<Rect> rects(WidgetTester tester) => [for (var i = 0; i < 3; i++) tester.getRect(buttons().at(i))];

  Future<TestGesture> mouseOver(WidgetTester tester, Offset where) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(where);
    await tester.pumpAndSettle();
    return mouse;
  }

  testWidgets('hover shows the label below the button and moves nothing', (tester) async {
    await pump(tester, row());
    final before = rects(tester);
    expect(find.text('Second'), findsNothing);

    final mouse = await mouseOver(tester, before[1].center);

    expect(rects(tester), before);
    expect(find.text('Second'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Second')).dy, greaterThan(before[1].bottom));

    // One label at a time.
    await mouse.moveTo(before[2].center);
    await tester.pumpAndSettle();
    expect(find.text('Third'), findsOneWidget);
    expect(find.text('Second'), findsNothing);
    expect(rects(tester), before);

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('Third'), findsNothing);
  });

  testWidgets('a press takes the label away', (tester) async {
    await pump(tester, row());
    final mouse = await mouseOver(tester, tester.getCenter(buttons().at(1)));

    await mouse.down(tester.getCenter(buttons().at(1)));
    await mouse.up();
    await tester.pumpAndSettle();

    expect(find.text('Second'), findsNothing);
  });

  testWidgets('scrolling the page takes the label away', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pump(
      tester,
      SingleChildScrollView(
        controller: scroll,
        child: Column(children: [const SizedBox(height: 100), row(), const SizedBox(height: 2000)]),
      ),
    );
    await mouseOver(tester, tester.getCenter(buttons().at(1)));
    expect(find.text('Second'), findsOneWidget);

    // Not far enough to leave the button.
    scroll.jumpTo(4);
    await tester.pumpAndSettle();

    expect(find.text('Second'), findsNothing);
  });

  testWidgets('the label goes as soon as the page starts to close', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: const Scaffold()));
    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: row())));
    await tester.pumpAndSettle();
    await mouseOver(tester, tester.getCenter(buttons().at(1)));
    expect(find.text('Second'), findsOneWidget);

    navigator.currentState!.pop();
    await tester.pump();
    // Long enough for the label's fade, not for the page's.
    await tester.pump(const Duration(milliseconds: 100));

    expect(buttons(), findsNWidgets(3), reason: 'the page is still on its way out');
    expect(find.text('Second'), findsNothing);
  });

  testWidgets('keyboard focus widens the button, with no second label under the mouse', (tester) async {
    await pump(tester, row());
    final resting = tester.getSize(buttons().at(1));

    await pump(tester, row(focused: 'Second'));
    await tester.pumpAndSettle();
    expect(tester.getSize(buttons().at(1)).width, greaterThan(resting.width));

    await mouseOver(tester, tester.getCenter(buttons().at(1)));
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('a touch raises no label, unless the button asks for one on a long press', (tester) async {
    Future<void> longPress({required bool longPressLabel}) async {
      await pump(
        tester,
        Center(
          child: ExpandingIconActionButton(
            icon: const Icon(Icons.circle),
            onPressed: () {},
            label: 'Only',
            showFocus: false,
            actionSize: 48,
            longPressLabel: longPressLabel,
          ),
        ),
      );
      await tester.longPress(buttons());
      await tester.pump(const Duration(milliseconds: 300));
    }

    await longPress(longPressLabel: false);
    expect(find.text('Only'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await longPress(longPressLabel: true);
    expect(find.text('Only'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('a screen reader can still name a resting button', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, row());

    expect(tester.getSemantics(find.byIcon(Icons.circle).at(1)).tooltip, 'Second');
    semantics.dispose();
  });
}
