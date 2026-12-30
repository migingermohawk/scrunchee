import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/card_focus_scope.dart';
import 'package:scrunchee/focus/focus_pop_out_size.dart';
import 'package:scrunchee/focus/focus_theme.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/focus_builders.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';
import 'package:scrunchee/widgets/media_grid_delegate.dart';

import '../test_helpers/prefs.dart';

/// Feature 75 (TV feedback, 2026-11-07): Focus pop-out has Small (2%, the default), Medium (6%)
/// and Large (8%) on TV and desktop; only the poster grows, and rows make room for it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TvDetectionService.debugSetTVOverride(true);
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  Future<void> setSize(FocusPopOutSize size) => SettingsService.instance.write(SettingsService.focusPopOutSize, size);

  group('scale', () {
    test('Small keeps a card\'s own scale; Medium and Large add 4 and 6 points', () async {
      expect(FocusTheme.cardScale(FocusTheme.focusScale), closeTo(1.02, 1e-9));
      expect(FocusTheme.popOutRoom(200), 0);

      await setSize(FocusPopOutSize.medium);
      expect(FocusTheme.cardScale(FocusTheme.focusScale), closeTo(1.06, 1e-9));
      expect(FocusTheme.popOutRoom(200), closeTo(4, 1e-9));

      await setSize(FocusPopOutSize.large);
      expect(FocusTheme.cardScale(FocusTheme.focusScale), closeTo(1.08, 1e-9));
    });

    test('off: no growth and no room, whatever the size', () async {
      await setSize(FocusPopOutSize.large);
      await SettingsService.instance.write(SettingsService.focusPopOut, false);
      expect(FocusTheme.cardScale(FocusTheme.focusScale), 1.0);
      expect(FocusTheme.popOutRoom(200), 0);
    });

    test('phones stay Small', () async {
      TvDetectionService.debugSetTVOverride(false);
      PlatformDetector.debugSetIsDesktopOSOverride(false);
      addTearDown(() => PlatformDetector.debugSetIsDesktopOSOverride(null));
      await setSize(FocusPopOutSize.large);
      expect(FocusTheme.popOutSize, FocusPopOutSize.small);
      expect(FocusTheme.cardScale(FocusTheme.focusScale), closeTo(1.02, 1e-9));
    });
  });

  testWidgets('a focused poster card grows by the chosen size, and its title does not', (tester) async {
    await setSize(FocusPopOutSize.medium);
    await tester.pumpWidget(
      MaterialApp(
        home: InputModeTracker(
          child: Scaffold(
            body: Builder(
              // TV starts the tracker in keyboard mode, so focus shows.
              builder: (context) {
                return FocusBuilders.buildLockedFocusWrapper(
                  context: context,
                  isFocused: true,
                  useFocusGlow: true,
                  delegateFocusBorder: true,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CardFocusBorder(child: SizedBox(key: ValueKey('poster'), width: 100, height: 150)),
                      Text('Title'),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final posterScale = tester.widget<AnimatedScale>(
      find.ancestor(of: find.byKey(const ValueKey('poster')), matching: find.byType(AnimatedScale)),
    );
    expect(posterScale.scale, closeTo(1.06, 1e-9));
    expect(find.ancestor(of: find.text('Title'), matching: find.byType(AnimatedScale)), findsNothing);
  });

  testWidgets('a row makes room for Medium: wider apart and taller than Small', (tester) async {
    Widget row() => MaterialApp(
      theme: monoTheme(dark: true),
      home: Scaffold(
        body: GenericHubRow<String>(
          items: const ['a', 'b'],
          rowKey: 'pop_row',
          title: 'Row',
          icon: Icons.movie,
          cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
              SizedBox(width: width, height: height, child: Text(item)),
          onActivate: (_) {},
        ),
      ),
    );

    await tester.pumpWidget(row());
    await tester.pumpAndSettle();
    final smallGap = tester.getTopLeft(find.text('b')).dx - tester.getTopRight(find.text('a')).dx;
    final smallTop = tester.getTopLeft(find.text('a')).dy;

    await setSize(FocusPopOutSize.medium);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(row());
    await tester.pumpAndSettle();
    final mediumGap = tester.getTopLeft(find.text('b')).dx - tester.getTopRight(find.text('a')).dx;
    final mediumTop = tester.getTopLeft(find.text('a')).dy;
    final cardWidth = tester.getSize(find.text('a').first).width;

    expect(mediumGap, greaterThan(smallGap));
    expect(mediumTop, greaterThan(smallTop));
    expect(cardWidth, greaterThan(0));
  });

  testWidgets('a poster grid leaves a wider gap on Medium, none extra on Small', (tester) async {
    late double smallGap;
    late double mediumGap;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            smallGap = MediaGridDelegate.createDelegate(context: context, density: 3).crossAxisSpacing;
            return const SizedBox();
          },
        ),
      ),
    );
    await setSize(FocusPopOutSize.medium);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            mediumGap = MediaGridDelegate.createDelegate(context: context, density: 3).crossAxisSpacing;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(mediumGap, greaterThan(smallGap));
  });
}
