import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';

import '../test_helpers/prefs.dart';

/// [GenericHubRow.tvCardScale] (BACKLOG-Y9 phase 3.1 follow-up, 2026-09-20):
/// a real device report found this row's default TV card size (tuned for
/// full-page grids, no display-resolution scale factor) reads as oversized
/// in a compact rail under a spotlight hero — this multiplier lets a caller
/// ask for this row's own real, density-aware TV size, just smaller, rather
/// than a separately-tuned parallel formula.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TvDetectionService.debugSetTVOverride(true);
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });

  Widget wrap(Widget child) => MaterialApp(
    theme: monoTheme(dark: true),
    home: Scaffold(body: child),
  );

  double? renderedCardWidthFor(WidgetTester tester, String label) {
    final sizedBox = tester.widgetList<SizedBox>(find.ancestor(of: find.text(label), matching: find.byType(SizedBox)));
    return sizedBox.isEmpty ? null : sizedBox.first.width;
  }

  Widget buildRow({double tvCardScale = 1.0}) {
    return GenericHubRow<String>(
      items: const ['a'],
      rowKey: 'test_row',
      title: 'Row',
      icon: Icons.movie,
      tvCardScale: tvCardScale,
      cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
          SizedBox(width: width, height: height, child: Text(item)),
      onActivate: (_) {},
    );
  }

  testWidgets('tvCardScale shrinks the row\'s own computed TV card width proportionally', (tester) async {
    await tester.pumpWidget(wrap(buildRow()));
    await tester.pumpAndSettle();
    final fullWidth = renderedCardWidthFor(tester, 'a');
    expect(fullWidth, isNotNull);

    await tester.pumpWidget(wrap(buildRow(tvCardScale: 0.5)));
    await tester.pumpAndSettle();
    final halfWidth = renderedCardWidthFor(tester, 'a');
    expect(halfWidth, isNotNull);

    expect(halfWidth! / fullWidth!, closeTo(0.5, 0.01));
  });
}
