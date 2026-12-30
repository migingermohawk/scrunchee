import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/centred_sliver.dart';
import 'package:scrunchee/widgets/settings_page.dart';
import 'package:scrunchee/widgets/settings_section.dart';

/// UI-12: on a wide desktop window a settings page is a centred column at most
/// 1024 px wide; phones and narrow windows fill the width; TVs don't change.
void main() {
  Future<Rect> rowRect(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.linux),
        home: SettingsPage(
          title: const Text('Display'),
          children: [
            ListTile(
              key: const Key('row'),
              title: const Text('Focus glow'),
              trailing: Switch(value: true, onChanged: (_) {}),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.getRect(find.byKey(const Key('row')));
  }

  test('the width is the user\'s 1024', () => expect(settingsMaxContentWidth, 1024));

  testWidgets('2560 wide: a 1024 column in the middle, the title above it', (tester) async {
    final row = await rowRect(tester, const Size(2560, 1440));
    expect(row.width, 1024);
    expect(row.left, (2560 - 1024) / 2);
    expect(tester.getTopLeft(find.text('Display')).dx, greaterThanOrEqualTo(row.left));
  });

  testWidgets('3840 wide: still 1024, still centred', (tester) async {
    final row = await rowRect(tester, const Size(3840, 2160));
    expect(row.width, 1024);
    expect(row.center.dx, 1920);
  });

  testWidgets('a window narrower than 1024 is filled as before', (tester) async {
    final row = await rowRect(tester, const Size(800, 1200));
    expect(row.width, 800);
    expect(row.left, 0);
  });

  testWidgets('on TV the page keeps the full width', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetTVOverride(null));
    final row = await rowRect(tester, const Size(1920, 1080));
    expect(row.width, 1920);
  });

  /// A page long enough to scroll in a 700 px high window.
  Future<void> pumpLong(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.linux),
          home: SettingsPage(
            title: const Text('Display'),
            children: [
              SettingsGroup(
                children: [for (var i = 0; i < 30; i++) ListTile(title: Text('Row $i'), onTap: () {})],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double barBottom(WidgetTester tester) => tester.getRect(find.byType(AppBar)).bottom;
  ScrollPosition scrolled(WidgetTester tester) => tester.state<ScrollableState>(find.byType(Scrollable).first).position;

  // Wide (the column, where rows went behind the bar), narrow and TV (never padded).
  for (final (name, size, tv) in [
    ('a wide window', const Size(1600, 700), false),
    ('a narrow window', const Size(1000, 700), false),
    ('a TV', const Size(1920, 700), true),
  ]) {
    testWidgets('on $name, moving up with the keys keeps the focused row below the title bar', (tester) async {
      if (tv) {
        TvDetectionService.debugSetTVOverride(true);
        addTearDown(() => TvDetectionService.debugSetTVOverride(null));
      }
      await pumpLong(tester, size);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      for (final (key, last) in [(LogicalKeyboardKey.arrowDown, 'Row 29'), (LogicalKeyboardKey.arrowUp, 'Row 0')]) {
        for (var i = 0; i < 30; i++) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          final row = FocusManager.instance.primaryFocus!.rect;
          expect(row.top, greaterThanOrEqualTo(barBottom(tester)), reason: '${key.keyLabel} $i: $row');
          expect(row.bottom, lessThanOrEqualTo(size.height), reason: '${key.keyLabel} $i: $row');
        }
        expect(FocusManager.instance.primaryFocus!.rect, tester.getRect(find.widgetWithText(ListTile, last)));
      }
    });
  }

  testWidgets('with a mouse the wheel scrolls as before, and clicking a row does not move the page', (tester) async {
    for (final width in [1600.0, 1000.0]) {
      await pumpLong(tester, Size(width, 700));
      final bar = tester.getRect(find.byType(AppBar));
      final before = tester.getRect(find.text('Row 5'));

      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(Offset(width / 2, 400)));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 200)));
      await tester.pumpAndSettle();
      expect(scrolled(tester).pixels, 200, reason: '$width');
      expect(tester.getRect(find.text('Row 5')), before.shift(const Offset(0, -200)), reason: '$width');
      expect(tester.getRect(find.byType(AppBar)).height, bar.height, reason: '$width');

      // A row partly behind the title bar, clicked where it can be seen.
      final behind =
          [
            for (var i = 0; i < 30; i++)
              if (find.widgetWithText(ListTile, 'Row $i').evaluate().isNotEmpty) i,
          ].firstWhere((i) {
            final rect = tester.getRect(find.widgetWithText(ListTile, 'Row $i'));
            return rect.top < barBottom(tester) && rect.bottom > barBottom(tester) + 4;
          });
      final rect = tester.getRect(find.widgetWithText(ListTile, 'Row $behind'));
      await tester.tapAt(Offset(width / 2, rect.bottom - 2), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(scrolled(tester).pixels, 200, reason: '$width');
    }
  });
}
