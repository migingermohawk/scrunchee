import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/device_performance.dart';
import 'package:scrunchee/theme/depth_style.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/theme/theme_preset.dart';
import 'package:scrunchee/widgets/app_menu.dart';

/// _AppMenuSurface is the desktop/TV "pop-out" context-menu surface —
/// BACKLOG-C15's Glass depth style extends frosted glass here (previously
/// only overlay_sheet.dart's bottom sheet had it). Not gated on the reduced
/// effects tier at first (2026-09-19, user decision); since SP-12 (BACKLOG-AB14,
/// user decision for V1) a reduced-tier device drops the blur, like the focus
/// glow, unless Visual effects is set to Full.
void main() {
  tearDown(DevicePerformance.debugReset);

  Future<void> openMenu(WidgetTester tester, {required DepthStyle depthStyle}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true, preset: ThemePreset.crimson, depthStyle: depthStyle),
        home: Scaffold(
          body: Center(
            child: AppMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              entriesBuilder: (_) => const [AppMenuItem(value: 'one', label: 'One')],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('One'), findsOneWidget);
  }

  testWidgets('Glass depth style renders the pop-out menu with a frosted BackdropFilter', (tester) async {
    await openMenu(tester, depthStyle: DepthStyle.glass);

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('Glass drops the blur on the reduced effects tier (SP-12)', (tester) async {
    DevicePerformance.debugReset(autoReduced: true, override: VisualEffectsSetting.auto);
    await openMenu(tester, depthStyle: DepthStyle.glass);

    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('Glass keeps the blur on a low-end box when Visual effects is Full (SP-12)', (tester) async {
    DevicePerformance.debugReset(autoReduced: true, override: VisualEffectsSetting.full);
    await openMenu(tester, depthStyle: DepthStyle.glass);

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('Flat/Auto (non-frost preset) renders the pop-out menu without any blur', (tester) async {
    await openMenu(tester, depthStyle: DepthStyle.flat);

    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('Elevated adds no blur either — only Glass does', (tester) async {
    await openMenu(tester, depthStyle: DepthStyle.elevated);

    expect(find.byType(BackdropFilter), findsNothing);
  });
}
