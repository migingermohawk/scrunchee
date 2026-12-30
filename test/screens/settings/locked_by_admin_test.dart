import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/screens/settings/managed_by_plugin_settings_screen.dart';
import 'package:scrunchee/services/scrunch_sync_service.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/plugin_gated_setting.dart';

import '../../test_helpers/prefs.dart';

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'p1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrap(Widget child) => ChangeNotifierProvider<ActiveProfileProvider>(
  create: (_) => _FakeActiveProfile(),
  child: MaterialApp(theme: monoTheme(dark: true), home: child),
);

/// Feature 42 / BACKLOG-AA29: Locked by admin.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    final svc = SettingsService.instance;
    await svc.write(SettingsService.scrunchSyncPluginFoundForProfile('p1'), true);
    await svc.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [ScrunchManagedField.splashScreen]);
    await svc.write(SettingsService.scrunchFieldOverridesForProfile('p1'), [ScrunchManagedField.homeRowOrder]);
  });

  Future<void> lock(bool locked) =>
      SettingsService.instance.write(SettingsService.scrunchLockedByAdminForProfile('p1'), locked);

  testWidgets('Managed by Plugin: every switch greyed out with a padlock and a note at the top', (tester) async {
    await lock(true);
    await tester.pumpWidget(_wrap(const ManagedByPluginSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('locked by your admin'), findsOneWidget);
    final switches = tester.widgetList<SwitchListTile>(find.byType(SwitchListTile)).toList();
    expect(switches, isNotEmpty);
    expect(switches.every((s) => s.onChanged == null), isTrue);
    // The override the user had doesn't count while locked: shown off,
    // and only the managed field is listed.
    expect(switches.every((s) => !s.value), isTrue);
    expect(switches, hasLength(1));
  });

  testWidgets('Managed by Plugin: unlocked, switches work and the override shows', (tester) async {
    await lock(false);
    await tester.pumpWidget(_wrap(const ManagedByPluginSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('locked by your admin'), findsNothing);
    final switches = tester.widgetList<SwitchListTile>(find.byType(SwitchListTile)).toList();
    expect(switches.every((s) => s.onChanged != null), isTrue);
    expect(switches.any((s) => s.value), isTrue);
  });

  testWidgets('a managed setting stays hidden from its own screen even if overridden, while locked', (tester) async {
    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.homeRowOrder,
    ]);
    Widget gated() => _wrap(
      Scaffold(
        body: PluginGatedSetting(fieldName: ScrunchManagedField.homeRowOrder, builder: (_) => const Text('editor')),
      ),
    );
    await lock(false);
    await tester.pumpWidget(gated());
    await tester.pumpAndSettle();
    expect(find.text('editor'), findsOneWidget);
    await lock(true);
    await tester.pumpWidget(gated());
    await tester.pumpAndSettle();
    expect(find.text('editor'), findsNothing);
  });
}
