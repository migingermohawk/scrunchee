import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/screens/settings/settings_utils.dart';
import 'package:scrunchee/services/settings_service.dart' hide ThemeMode;
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/setting_tile.dart';
import 'package:scrunchee/widgets/settings_section.dart';

import '../test_helpers/prefs.dart';

// BACKLOG-AA98: a few ways to show an option, used everywhere. A Value row says what is set now
// and changes it in a popup (a slider); a Choice row says what is
// chosen and opens a popup of radio options, never a highlighted button group.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> show(WidgetTester tester, Widget row) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: Scaffold(
            body: SingleChildScrollView(child: SettingsSection(children: [row])),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget densityRow() => SettingNumberTile(
    pref: SettingsService.libraryDensity,
    icon: Symbols.grid_view_rounded,
    title: 'Library density',
    description: 'Columns per row',
    subtitleBuilder: (v) => '$v of 5',
    labelText: 'Density',
    suffixText: '',
    min: 1,
    max: 5,
    minLabel: 'Compact',
    maxLabel: 'Comfortable',
  );

  group('Value row', () {
    testWidgets('shows what is set now and no slider inline', (tester) async {
      await show(tester, densityRow());

      expect(find.text('Library density'), findsOneWidget);
      expect(find.text('3 of 5'), findsOneWidget, reason: 'the default is 3');
      expect(find.byType(Slider), findsNothing, reason: 'a slider only appears inside the popup');
    });

    testWidgets('opens a popup with the description, the slider and the end labels', (tester) async {
      await show(tester, densityRow());
      await tester.tap(find.text('Library density'));
      await tester.pumpAndSettle();

      expect(find.text('Columns per row'), findsOneWidget);
      expect(find.text('Compact'), findsOneWidget);
      expect(find.text('Comfortable'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
    });

    testWidgets('dragging the slider and saving changes the setting and the row', (tester) async {
      await show(tester, densityRow());
      await tester.tap(find.text('Library density'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(Slider), const Offset(800, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.common.save));
      await tester.pumpAndSettle();

      expect(SettingsService.instance.read(SettingsService.libraryDensity), 5);
      expect(find.text('5 of 5'), findsOneWidget);
    });

    testWidgets('Cancel leaves the setting alone', (tester) async {
      await show(tester, densityRow());
      await tester.tap(find.text('Library density'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider), const Offset(-800, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.common.cancel));
      await tester.pumpAndSettle();

      expect(SettingsService.instance.read(SettingsService.libraryDensity), 3);
    });

    testWidgets('the popup is a slider only, with no number box beside it', (tester) async {
      await show(tester, densityRow());
      await tester.tap(find.text('Library density'));
      await tester.pumpAndSettle();

      expect(find.byType(Slider), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('Choice row', () {
    Widget viewModeRow({bool enabled = true, ViewMode? override}) => SettingSelectionTile<ViewMode, ViewMode>(
      pref: SettingsService.viewMode,
      icon: Symbols.view_list_rounded,
      title: 'View mode',
      description: 'How libraries are laid out',
      enabled: enabled,
      disabledSubtitle: 'Locked by another setting',
      selectedOverride: override,
      options: const [
        DialogOption(value: ViewMode.grid, title: 'Grid'),
        DialogOption(value: ViewMode.list, title: 'List'),
      ],
      decode: (v) => v,
      encode: (v) => v,
    );

    testWidgets('shows the chosen option as its subtitle, and no highlighted button group', (tester) async {
      await show(tester, viewModeRow());

      expect(find.text('Grid'), findsOneWidget, reason: 'the current choice, said in words');
      expect(find.byType(SegmentedButton<ViewMode>), findsNothing);
    });

    testWidgets('opens a popup with the description and radio options, and choosing one changes it', (tester) async {
      await show(tester, viewModeRow());
      await tester.tap(find.text('View mode'));
      await tester.pumpAndSettle();

      expect(find.text('How libraries are laid out'), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);

      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();
      expect(SettingsService.instance.read(SettingsService.viewMode), ViewMode.list);
      expect(find.text('List'), findsOneWidget);
    });

    testWidgets('disabled: says why instead of the value and cannot be opened', (tester) async {
      await show(tester, viewModeRow(enabled: false, override: ViewMode.list));

      expect(find.text('Locked by another setting'), findsOneWidget);
      await tester.tap(find.text('View mode'));
      await tester.pumpAndSettle();
      expect(find.text('How libraries are laid out'), findsNothing, reason: 'no popup');
      expect(SettingsService.instance.read(SettingsService.viewMode), ViewMode.grid, reason: 'stored value untouched');
    });
  });
}
