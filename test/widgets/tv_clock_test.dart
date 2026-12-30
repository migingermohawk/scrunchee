import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/widgets/tv_clock.dart';

import '../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    await initializeDateFormatting('en');
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> pump(WidgetTester tester, {bool tv = true}) => tester.pumpWidget(
    MaterialApp(
      home: TvClockOverlay(
        showOverride: tv,
        child: const Scaffold(body: Text('page')),
      ),
    ),
  );

  final twentyFourHour = RegExp(r'^\d{2}:\d{2}$');

  testWidgets('shows a 24-hour time by default on TV', (tester) async {
    await pump(tester);
    expect(find.text('page'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Text && twentyFourHour.hasMatch(w.data ?? '')), findsOneWidget);
  });

  testWidgets('the 12-hour setting shows AM/PM', (tester) async {
    await SettingsService.instance.write(SettingsService.clockUse24Hour, false);
    await pump(tester);
    expect(find.byWidgetPredicate((w) => w is Text && RegExp(r'[AP]M$').hasMatch(w.data ?? '')), findsOneWidget);
  });

  testWidgets('hidden when switched off, and off TV', (tester) async {
    await SettingsService.instance.write(SettingsService.clockEnabled, false);
    await pump(tester);
    expect(find.byWidgetPredicate((w) => w is Text && twentyFourHour.hasMatch(w.data ?? '')), findsNothing);

    await SettingsService.instance.write(SettingsService.clockEnabled, true);
    await pump(tester, tv: false);
    expect(find.byWidgetPredicate((w) => w is Text && twentyFourHour.hasMatch(w.data ?? '')), findsNothing);
  });

  testWidgets('fades out with the video player controls and back in with them', (tester) async {
    addTearDown(() => TvClockOverlay.playerControlsVisible.value = null);
    await pump(tester);
    double opacity() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    expect(opacity(), 1);

    TvClockOverlay.playerControlsVisible.value = false;
    await tester.pump();
    expect(opacity(), 0);

    TvClockOverlay.playerControlsVisible.value = true;
    await tester.pump();
    expect(opacity(), 1);
  });

  group('a clock in the top bar', () {
    final time = find.byWidgetPredicate((w) => w is Text && twentyFourHour.hasMatch(w.data ?? ''));
    final navigatorKey = GlobalKey<NavigatorState>();

    Future<void> pumpWithBar(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) => TvClockOverlay(showOverride: true, child: child!),
        home: Scaffold(
          appBar: AppBar(actions: const [TvClock(showOverride: true)]),
          body: const Text('page'),
        ),
      ),
    );

    testWidgets('shows the time once, in the bar, not in the corner as well', (tester) async {
      await pumpWithBar(tester);
      await tester.pump();
      expect(time, findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: time), findsOneWidget);
    });

    testWidgets('the corner clock comes back on a page without one, and leaves again on Back', (tester) async {
      await pumpWithBar(tester);
      await tester.pump();

      unawaited(
        navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('player')))),
      );
      await tester.pumpAndSettle();
      expect(time, findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: time), findsNothing);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(time, findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: time), findsOneWidget);
    });

    testWidgets('nothing in the bar off TV', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: TvClock(showOverride: false))));
      await tester.pump();
      expect(time, findsNothing);
      expect(TvClockOverlay.inlineClocksShowing.value, 0);
    });
  });
}
