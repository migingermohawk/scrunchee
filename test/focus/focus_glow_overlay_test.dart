import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focus_glow_overlay.dart';
import 'package:scrunchee/services/device_performance.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-C15: [FocusGlowOverlay.blurred] adds a real frosted-glass blur
/// around a focused card, gated the same way the glow itself already is
/// (DevicePerformance/Focus Glow setting) plus its own explicit flag —
/// added 2026-09-19 after direct feedback that Glass read as "just
/// transparency" with no real blur anywhere in the actual browsing UI.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    DevicePerformance.debugReset();
  });

  Widget wrap(Widget child) => MaterialApp(
    home: Scaffold(body: SizedBox(width: 200, height: 200, child: child)),
  );

  testWidgets('blurred: false renders the glow with no BackdropFilter', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FocusGlowOverlay(
          isFocused: true,
          borderRadius: 8,
          color: Colors.pink,
          glowSize: Size(100, 100),
          child: SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(CustomPaint), findsWidgets);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('blurred: true while focused renders a BackdropFilter', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FocusGlowOverlay(
          isFocused: true,
          borderRadius: 8,
          color: Colors.pink,
          blurred: true,
          glowSize: Size(100, 100),
          child: SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('blurred: true but not focused renders no BackdropFilter', (tester) async {
    await tester.pumpWidget(
      wrap(
        const FocusGlowOverlay(
          isFocused: false,
          borderRadius: 8,
          color: Colors.pink,
          blurred: true,
          glowSize: Size(100, 100),
          child: SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('reduced-performance tier skips the blur even when blurred: true', (tester) async {
    DevicePerformance.debugReset(override: VisualEffectsSetting.reduced);
    await tester.pumpWidget(
      wrap(
        const FocusGlowOverlay(
          isFocused: true,
          borderRadius: 8,
          color: Colors.pink,
          blurred: true,
          glowSize: Size(100, 100),
          child: SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(BackdropFilter), findsNothing);
  });
}
