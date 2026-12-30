import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/focus/focus_pop_out_size.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/screens/settings/appearance_display_settings_screen.dart';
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

/// TV feedback, 2026-11-07: Focus pop-out "doesn't have the options we talked about. It's just got
/// the toggle. It's missing small, medium and large."
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Widget wrap() => ChangeNotifierProvider<ActiveProfileProvider>(
    create: (_) => _FakeActiveProfile(),
    child: MaterialApp(
      theme: monoTheme(dark: true),
      home: const Scaffold(body: SingleChildScrollView(child: FocusPopOutSettings())),
    ),
  );

  testWidgets('the switch has a size under it, Small by default, and the size goes with the switch', (tester) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    // The section heading and the switch share the name, as the clock's do.
    expect(find.text(t.settings.focusPopOut), findsWidgets);
    expect(find.text(t.settings.focusPopOutSize), findsOneWidget);
    expect(find.text(t.settings.focusPopOutSmall), findsOneWidget);

    await SettingsService.instance.write(SettingsService.focusPopOutSize, FocusPopOutSize.large);
    await tester.pumpAndSettle();
    expect(find.text(t.settings.focusPopOutLarge), findsOneWidget);

    await SettingsService.instance.write(SettingsService.focusPopOut, false);
    await tester.pumpAndSettle();
    expect(find.text(t.settings.focusPopOutSize), findsNothing);
  });

  testWidgets('hidden while the plugin decides it', (tester) async {
    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.focusPopOut,
    ]);
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text(t.settings.focusPopOut), findsNothing);
    expect(find.text(t.settings.focusPopOutSize), findsNothing);
  });
}
