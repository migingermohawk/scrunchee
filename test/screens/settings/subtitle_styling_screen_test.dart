import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/screens/settings/settings_search_rows.dart';
import 'package:scrunchee/screens/settings/subtitle_styling_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/settings_target.dart';
import 'package:scrunchee/widgets/subtitle_preview.dart';

import '../../test_helpers/prefs.dart';

enum _Device {
  phone(Size(390, 844)),
  phoneLandscape(Size(844, 390)),
  window(Size(1280, 720)),
  desktop(Size(2560, 1440)),
  tv(Size(1920, 1080)),
  // What a 1080p Android TV reports.
  tvDp(Size(960, 540));

  const _Device(this.size);
  final Size size;

  bool get isTv => this == tv || this == tvDp;
  bool get isDesktop => this == window || this == desktop;
}

Future<void> _pump(WidgetTester tester, _Device device, {String? target, bool dark = true}) async {
  TvDetectionService.debugSetTVOverride(device.isTv);
  PlatformDetector.debugSetIsDesktopOSOverride(device.isDesktop);
  tester.view.physicalSize = device.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const screen = SubtitleStylingScreen();
  // Take the last page down first, so one device never carries over into the next.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    InputModeTracker(
      child: MaterialApp(
        theme: monoTheme(
          dark: dark,
        ).copyWith(platform: device.isDesktop ? TargetPlatform.linux : TargetPlatform.android),
        home: target == null ? screen : SettingsTargetHost(title: target, child: screen),
      ),
    ),
  );
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

SubtitlePreview _preview(WidgetTester tester) => tester.widget<SubtitlePreview>(find.byType(SubtitlePreview));

Rect _strip(WidgetTester tester) => tester.getRect(find.byType(SubtitlePreview));

/// The title of the row that has focus.
String? _focusedTitle() {
  String? title;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    final widget = element.widget;
    final label = switch (widget) {
      ListTile(:final title) => title,
      SwitchListTile(:final title) => title,
      _ => null,
    };
    if (label is Text) title = label.data;
    return title == null;
  });
  return title;
}

/// The titles of the rows search can open this page at.
List<String> _searchable() => [
  for (final row in settingsRowsByDestination['subtitles']!)
    if (row.page != null && row.title() != t.subtitlingStyling.renderResolution) row.title(),
];

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  testWidgets('shows the saved style, and each value as soon as it is saved', (tester) async {
    final svc = SettingsService.instance;
    await svc.write(SettingsService.subtitleFontSize, 55);
    await svc.write(SettingsService.subtitleTextColor, '#FFEE00');
    await _pump(tester, _Device.phone);
    expect(_preview(tester).fontSize, 55);
    expect(_preview(tester).textColor, '#FFEE00');

    Future<void> saved<T>(Pref<T> pref, T value, T Function(SubtitlePreview) read) async {
      await svc.write(pref, value);
      await tester.pump();
      expect(read(_preview(tester)), value);
    }

    await saved(SettingsService.subtitleFontSize, 70, (p) => p.fontSize);
    await saved(SettingsService.subtitleTextColor, '#00FF00', (p) => p.textColor);
    await saved(SettingsService.subtitleBold, true, (p) => p.bold);
    await saved(SettingsService.subtitleItalic, true, (p) => p.italic);
    await saved(SettingsService.subtitleBorderSize, 5, (p) => p.borderSize);
    await saved(SettingsService.subtitleBorderColor, '#FF0000', (p) => p.borderColor);
    await saved(SettingsService.subtitleBackgroundColor, '#0000FF', (p) => p.backgroundColor);
    await saved(SettingsService.subtitleBackgroundOpacity, 60, (p) => p.backgroundOpacity);
    await saved(SettingsService.subtitlePosition, 40, (p) => p.position);
    expect(find.text(t.subtitlingStyling.previewNote), findsOneWidget);
  });

  testWidgets('the strip is a fifth of the screen high and stays while the rows scroll', (tester) async {
    for (final device in _Device.values) {
      await _pump(tester, device);
      final before = _strip(tester);
      expect(before.height, closeTo(device.size.height * 0.2, 0.1), reason: device.name);
      // The settings column on a wide window.
      final width = device.isTv || device.size.width <= 1024 ? device.size.width : 1024.0;
      expect(before.width, closeTo(width - 32, 0.1), reason: device.name);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(_strip(tester), before, reason: device.name);
    }
  });

  testWidgets('Reset to defaults asks first, then resets every setting on the page', (tester) async {
    final svc = SettingsService.instance;
    Future<void> change() async {
      await svc.write(SettingsService.subtitleFontSize, 60);
      await svc.write(SettingsService.subtitleBold, true);
      await svc.write(SettingsService.subtitlePosition, 20);
      await svc.write(SettingsService.subtitleBackgroundOpacity, 50);
    }

    await change();
    // Something of another page stays as it is.
    await svc.write(SettingsService.seekTimeSmall, 25);
    await _pump(tester, _Device.phone, target: t.subtitlingStyling.reset);
    expect(_preview(tester).fontSize, 60);

    await tester.tap(find.widgetWithText(ListTile, t.subtitlingStyling.reset));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.common.cancel));
    await tester.pumpAndSettle();
    expect(svc.read(SettingsService.subtitleFontSize), 60);

    await tester.tap(find.widgetWithText(ListTile, t.subtitlingStyling.reset));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.common.reset));
    await tester.pumpAndSettle();
    for (final pref in SettingsService.subtitleStylePrefs) {
      expect(svc.prefs.containsKey(pref.key), isFalse, reason: pref.key);
    }
    expect(_preview(tester).fontSize, SettingsService.subtitleFontSize.defaultValue);
    expect(_preview(tester).bold, isFalse);
    expect(svc.read(SettingsService.seekTimeSmall), 25);
    await tester.pump(const Duration(seconds: 10));
  });

  // Settings search opens the page at one row (UI-18): it must land below the strip, not behind it.
  for (final device in _Device.values) {
    testWidgets('${device.name}: every row opened from search is clear of the strip', (tester) async {
      final rows = _searchable();
      expect(rows.length, greaterThan(8));
      for (final title in rows) {
        await _pump(tester, device, target: title);
        final row = tester.getRect(find.widgetWithText(ListTile, title));
        final reason = '${device.name}: $title, row $row, strip ${_strip(tester)}';
        expect(row.top, greaterThanOrEqualTo(_strip(tester).bottom), reason: reason);
        expect(row.bottom, lessThanOrEqualTo(device.size.height), reason: reason);
        if (device.isTv) {
          expect(FocusManager.instance.primaryFocus!.rect.top, row.top, reason: reason);
        }
      }
    });
  }

  for (final device in _Device.values) {
    testWidgets('${device.name}: down and back up with the keys, the focused row is never under the strip', (
      tester,
    ) async {
      await _pump(tester, device);
      // A phone or a window shows no focus until a key is pressed.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      final reached = <String?>[];
      for (final key in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowUp]) {
        for (var i = 0; i < 14; i++) {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
          final focused = FocusManager.instance.primaryFocus!.rect;
          final reason = '${device.name} ${key.keyLabel} $i: row $focused, strip ${_strip(tester)}';
          expect(focused.top, greaterThanOrEqualTo(_strip(tester).bottom), reason: reason);
          expect(focused.bottom, lessThanOrEqualTo(device.size.height), reason: reason);
          reached.add(_focusedTitle());
        }
        // All the way to the last row, then all the way back to the first.
        expect(
          reached.last,
          key == LogicalKeyboardKey.arrowDown ? t.subtitlingStyling.reset : t.subtitlingStyling.assOverride,
          reason: '${device.name}: $reached',
        );
      }
    });
  }

  testWidgets('TV: focus starts on the first row, in full below the strip', (tester) async {
    for (final device in [_Device.tv, _Device.tvDp]) {
      await _pump(tester, device);
      final first = tester.getRect(find.widgetWithText(ListTile, t.subtitlingStyling.assOverride));
      expect(FocusManager.instance.primaryFocus!.rect, first, reason: device.name);
      expect(first.top, greaterThanOrEqualTo(_strip(tester).bottom), reason: device.name);
      expect(first.bottom, lessThan(device.size.height), reason: device.name);
    }
  });

  testWidgets('the strip is dark in the light theme too', (tester) async {
    await _pump(tester, _Device.phone, dark: false);
    final strip = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(SubtitlePreview), matching: find.byType(DecoratedBox)).first,
    );
    final colors = ((strip.decoration as BoxDecoration).gradient! as LinearGradient).colors;
    for (final color in colors) {
      expect(color.computeLuminance(), lessThan(0.1));
    }
  });
}
