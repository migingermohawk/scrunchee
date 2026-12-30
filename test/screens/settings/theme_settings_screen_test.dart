import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/screens/settings/theme_settings_screen.dart';
import 'package:scrunchee/services/settings_service.dart' hide ThemeMode;
import 'package:scrunchee/services/settings_service.dart' as settings show ThemeMode;
import 'package:scrunchee/theme/depth_style.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/theme/theme_preset.dart';

import '../../test_helpers/prefs.dart';

// BACKLOG-AA97: one Theme page, three sections (Base Style, Colour Style, Depth Style), one
// choice in each, applied at once. Defaults: System, Plum, Auto.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 4200); // tall enough that every row is on screen
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(theme: monoTheme(dark: true), home: const ThemeSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  int chosen(WidgetTester tester) => find.byIcon(Symbols.radio_button_checked_rounded).evaluate().length;

  testWidgets('has three sections, each with a heading and a description', (tester) async {
    await open(tester);

    for (final text in [
      t.settings.baseStyle,
      t.settings.baseStyleDescription,
      t.settings.colourStyle,
      t.settings.colourStyleDescription,
      t.settings.depthStyle,
      t.settings.depthStyleDescription,
      t.settings.themePageDescription,
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('lists the base styles, the colour styles and the depth styles as options', (tester) async {
    await open(tester);

    for (final label in [
      'System',
      'Light',
      'Dark',
      'OLED',
      'Mono',
      'Plum',
      'Frost',
      'Crimson',
      'Amber',
      'Auto',
      'Flat',
      'Elevated',
      'Glass',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('the defaults are System, Plum and Auto, one chosen in each section', (tester) async {
    await open(tester);
    final svc = SettingsService.instance;

    expect(svc.read(SettingsService.themeMode), settings.ThemeMode.system);
    expect(svc.read(SettingsService.themePreset), ThemePreset.plum);
    expect(svc.read(SettingsService.depthStyle), DepthStyle.auto);
    expect(chosen(tester), 3, reason: 'exactly one marked option per section');
  });

  testWidgets('choosing an option changes only its own section and keeps exactly one chosen in each', (tester) async {
    await open(tester);
    final svc = SettingsService.instance;

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(svc.read(SettingsService.themeMode), settings.ThemeMode.dark);
    expect(svc.read(SettingsService.themePreset), ThemePreset.plum);
    expect(svc.read(SettingsService.depthStyle), DepthStyle.auto);
    expect(chosen(tester), 3);

    await tester.tap(find.text('Frost'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Glass'));
    await tester.pumpAndSettle();
    expect(svc.read(SettingsService.themeMode), settings.ThemeMode.dark);
    expect(svc.read(SettingsService.themePreset), ThemePreset.frost);
    expect(svc.read(SettingsService.depthStyle), DepthStyle.glass);
    expect(chosen(tester), 3);
  });

  testWidgets('the row that opens the page says what is set now', (tester) async {
    expect(
      ThemeSettingsScreen.summary(settings.ThemeMode.system, ThemePreset.plum, DepthStyle.auto),
      'System · Plum · Auto',
    );
    expect(
      ThemeSettingsScreen.summary(settings.ThemeMode.oled, ThemePreset.frost, DepthStyle.glass),
      'OLED · Frost · Glass',
    );
  });

  testWidgets('works with a keyboard or remote: arrow keys move between options, Enter chooses', (tester) async {
    await open(tester);
    final svc = SettingsService.instance;

    // Focus the first option, then move down twice (System -> Light -> Dark) and choose.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(svc.read(SettingsService.themeMode), settings.ThemeMode.dark);
    expect(chosen(tester), 3);
  });
}
