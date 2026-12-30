import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/device_performance.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/depth_style.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/theme/theme_preset.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-C15 (Depth Style) "sibling fade": when one card in a
/// [GenericHubRow] is focused, every other card in that row should fade to
/// 50% opacity, and snap back to full opacity once focus leaves. This is
/// the single shared row engine every card row in the app renders through
/// (BACKLOG-Y2), so covering it here covers the whole app.
///
/// Gated on `cardElevated` (Elevated and Glass, not Flat) rather than
/// `frostedGlass` (Glass only) as of 2026-09-19 — real TV testing found the
/// dim reads as a depth cue independent of the blur, so Elevated should get
/// it too.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });
  tearDown(DevicePerformance.debugReset);

  Widget wrap(Widget child, {required DepthStyle depthStyle, ThemePreset preset = ThemePreset.crimson}) {
    return MaterialApp(
      theme: monoTheme(dark: true, preset: preset, depthStyle: depthStyle),
      home: Scaffold(body: child),
    );
  }

  GenericHubRow<String> buildRow({required GlobalKey<GenericHubRowState<String>> key}) {
    return GenericHubRow<String>(
      key: key,
      items: const ['a', 'b', 'c'],
      rowKey: 'test_row',
      title: 'Row',
      icon: Icons.movie,
      cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
          SizedBox(width: width, height: height, child: Text(item)),
      onActivate: (_) {},
    );
  }

  double? opacityFor(WidgetTester tester, String label) {
    final animatedOpacity = tester.widget<AnimatedOpacity>(
      find.ancestor(of: find.text(label), matching: find.byType(AnimatedOpacity)).first,
    );
    return animatedOpacity.opacity;
  }

  testWidgets('Glass depth style dims siblings to 0.5 while one card is focused, focused card stays at 1.0', (
    tester,
  ) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key), depthStyle: DepthStyle.glass));
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 0.5);
    expect(opacityFor(tester, 'b'), 1.0);
    expect(opacityFor(tester, 'c'), 0.5);
  });

  testWidgets('Sibling fade clears once focus leaves the row entirely', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key), depthStyle: DepthStyle.glass));
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();
    expect(opacityFor(tester, 'a'), 0.5);

    // Simulate focus leaving the row (matches what the rail/screen would do
    // when the user navigates to a different row/sidebar).
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 1.0);
    expect(opacityFor(tester, 'b'), 1.0);
    expect(opacityFor(tester, 'c'), 1.0);
  });

  testWidgets('Elevated depth style also dims siblings to 0.5 (2026-09-19: not Glass-only anymore)', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key), depthStyle: DepthStyle.elevated));
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 0.5);
    expect(opacityFor(tester, 'b'), 1.0);
    expect(opacityFor(tester, 'c'), 0.5);
  });

  testWidgets('Flat depth style never dims — every card stays at 1.0 even with one focused', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key), depthStyle: DepthStyle.flat));
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 1.0);
    expect(opacityFor(tester, 'b'), 1.0);
    expect(opacityFor(tester, 'c'), 1.0);
  });

  testWidgets('Glass never dims on the reduced effects tier, like the focus glow (SP-12)', (tester) async {
    DevicePerformance.debugReset(autoReduced: true, override: VisualEffectsSetting.auto);
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key), depthStyle: DepthStyle.glass));
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 1.0);
    expect(opacityFor(tester, 'c'), 1.0);
  });

  testWidgets('Visual effects set to Full keeps the fade on a low-end box (SP-12)', (tester) async {
    DevicePerformance.debugReset(autoReduced: true, override: VisualEffectsSetting.full);
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(wrap(buildRow(key: key), depthStyle: DepthStyle.glass));
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 0.5);
  });

  testWidgets('Auto depth style on a non-frost preset never dims (matches pre-C15 behavior)', (tester) async {
    final key = GlobalKey<GenericHubRowState<String>>();
    await tester.pumpWidget(
      wrap(
        buildRow(key: key),
        depthStyle: DepthStyle.auto,
        preset: ThemePreset.crimson,
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pumpAndSettle();

    expect(opacityFor(tester, 'a'), 1.0);
    expect(opacityFor(tester, 'c'), 1.0);
  });
}
