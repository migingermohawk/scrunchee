import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focus_theme.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/focus_builders.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => PlatformDetector.debugSetIsDesktopOSOverride(null));

  // Feature 53 test feedback (2026-10-19): rows showed the focus border only
  // for keyboard focus, so hovering a row card with a mouse looked dead.
  Future<void> pumpCard(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: InputModeTracker(
        child: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => FocusBuilders.buildLockedFocusWrapper(
                context: context,
                isFocused: false,
                child: const SizedBox(key: ValueKey('card'), width: 100, height: 150),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  double scale(WidgetTester tester) {
    final scales = tester.widgetList<AnimatedScale>(find.byType(AnimatedScale));
    return scales.isEmpty ? 1.0 : scales.first.scale;
  }

  testWidgets('on desktop a hovered row card gets the focus scale, and loses it when the mouse leaves', (tester) async {
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    await pumpCard(tester);
    expect(scale(tester), 1.0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('card'))));
    await tester.pumpAndSettle();
    expect(scale(tester), FocusTheme.focusScale);

    await mouse.moveTo(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(scale(tester), 1.0);
  });

  testWidgets('off desktop a hover does nothing', (tester) async {
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    await pumpCard(tester);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('card'))));
    await tester.pumpAndSettle();
    expect(scale(tester), 1.0);
  });

  testWidgets('with Focus pop-out off a hovered row card keeps its size', (tester) async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    final settings = await SettingsService.getInstance();
    await settings.write(SettingsService.focusPopOut, false);
    addTearDown(SettingsService.resetForTesting);
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    await pumpCard(tester);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('card'))));
    await tester.pumpAndSettle();
    expect(scale(tester), 1.0);
  });
}
