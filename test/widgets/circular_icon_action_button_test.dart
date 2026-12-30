import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/circular_icon_action_button.dart';

import '../test_helpers/prefs.dart';

/// Windows feedback (2026-11-08): the Home and "up one level" buttons beside a title page's back
/// arrow fill the circle with the accent colour when focused, as the back arrow does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  Color? circleColor(WidgetTester tester) {
    final circle = tester
        .widgetList<Container>(find.byType(Container))
        .firstWhere((c) => c.decoration is BoxDecoration && (c.decoration! as BoxDecoration).shape == BoxShape.circle);
    return (circle.decoration! as BoxDecoration).color;
  }

  testWidgets('focus fills the circle with the accent colour', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final focusNode = FocusNode(debugLabel: 'home_button');
    addTearDown(focusNode.dispose);
    final theme = monoTheme(dark: true);

    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: CircularIconActionButton(icon: Symbols.home_rounded, focusNode: focusNode, onPressed: () {}),
            ),
          ),
        ),
      ),
    );
    expect(circleColor(tester), isNot(theme.colorScheme.primary));

    focusNode.requestFocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(circleColor(tester), theme.colorScheme.primary);
  });
}
