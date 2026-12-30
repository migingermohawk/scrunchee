import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/screens/settings/managed_by_plugin_settings_screen.dart';
import 'package:scrunchee/services/scrunch_sync_service.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';

import '../../test_helpers/prefs.dart';

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'p1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The master switch on the Managed by Plugin page.
void main() {
  final fields = [ScrunchManagedField.splashScreen, ScrunchManagedField.homeRowOrder];

  Future<void> setUpWith(List<String> overrides) async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    final svc = SettingsService.instance;
    await svc.write(SettingsService.scrunchSyncPluginFoundForProfile('p1'), true);
    await svc.write(SettingsService.scrunchManagedFieldsForProfile('p1'), fields);
    await svc.write(SettingsService.scrunchFieldOverridesForProfile('p1'), overrides);
  }

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<ActiveProfileProvider>(
        create: (_) => _FakeActiveProfile(),
        child: MaterialApp(theme: monoTheme(dark: true), home: const ManagedByPluginSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> overrides() => SettingsService.instance.read(SettingsService.scrunchFieldOverridesForProfile('p1'));

  testWidgets('with nothing overridden the master switch is on; turning it off takes every field over', (tester) async {
    await setUpWith([]);
    await show(tester);
    final master = find.widgetWithText(SwitchListTile, 'Let the plugin manage my settings');
    expect(tester.widget<SwitchListTile>(master).value, isTrue);
    await tester.tap(master);
    await tester.pumpAndSettle();
    expect(overrides().toSet(), fields.toSet());
    expect(tester.widget<SwitchListTile>(master).value, isFalse);
  });

  testWidgets('with some overridden it reads off with a mixed note; turning it on clears every override', (
    tester,
  ) async {
    await setUpWith([ScrunchManagedField.homeRowOrder]);
    await show(tester);
    final master = find.widgetWithText(SwitchListTile, 'Let the plugin manage my settings');
    expect(tester.widget<SwitchListTile>(master).value, isFalse);
    expect(find.textContaining('Mixed'), findsOneWidget);
    await tester.tap(master);
    await tester.pumpAndSettle();
    expect(overrides(), isEmpty);
  });
}
