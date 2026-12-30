import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focus_ring.dart';
import 'package:scrunchee/theme/mono_theme.dart';

/// Windows feedback (2026-11-08): a mouse over a list or settings row shows the same accent ring as
/// keyboard focus, as on TV, instead of Material's faint hover wash.
void main() {
  double ringVisible(WidgetTester tester) {
    final container = tester.widget<Container>(
      find.descendant(of: find.byType(FocusRingRow), matching: find.byType(Container)).first,
    );
    return (container.foregroundDecoration! as FocusRingDecoration).visible;
  }

  testWidgets('a mouse over the row shows the ring; moving away hides it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true),
        home: Scaffold(
          body: Column(
            children: [
              FocusRingRow(
                child: ListTile(title: const Text('Display'), onTap: () {}),
              ),
              const SizedBox(height: 200),
            ],
          ),
        ),
      ),
    );
    expect(ringVisible(tester), 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(400, 500));
    await mouse.moveTo(tester.getCenter(find.text('Display')));
    await tester.pump();
    expect(ringVisible(tester), 1);

    await mouse.moveTo(const Offset(400, 500));
    await tester.pump();
    expect(ringVisible(tester), 0);
  });
}
