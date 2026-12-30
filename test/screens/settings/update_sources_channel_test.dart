import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/screens/settings/update_sources_settings_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/update_channel.dart';
import 'package:scrunchee/theme/mono_theme.dart';

import '../../test_helpers/prefs.dart';

/// The update sources page shows only the sources of the channel in use.
class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'p1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> show(WidgetTester tester, UpdateChannel channel, {bool betaFromForgejo = false}) async {
    await SettingsService.instance.write(SettingsService.updateChannel, channel);
    await SettingsService.instance.write(SettingsService.betaFromForgejo, betaFromForgejo);
    await tester.pumpWidget(
      ChangeNotifierProvider<ActiveProfileProvider>(
        create: (_) => _FakeActiveProfile(),
        child: MaterialApp(theme: monoTheme(dark: true), home: const UpdateSourcesSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Stable shows only the GitHub details', (tester) async {
    await show(tester, UpdateChannel.stable);
    expect(find.text('Stable'), findsOneWidget);
    expect(find.text('Beta (minor releases)'), findsNothing);
    expect(find.text('Pre-release'), findsNothing);
    expect(find.text('Forgejo server'), findsNothing);
  });

  testWidgets('Beta shows the Beta group, and Forgejo only when Beta reads from it', (tester) async {
    await show(tester, UpdateChannel.beta);
    expect(find.text('Stable'), findsNothing);
    expect(find.text('Beta (minor releases)'), findsOneWidget);
    expect(find.text('Forgejo server'), findsNothing);
    await show(tester, UpdateChannel.beta, betaFromForgejo: true);
    expect(find.text('Forgejo server'), findsOneWidget);
  });

  testWidgets('Pre-release shows its group and Forgejo, not Stable or Beta', (tester) async {
    await show(tester, UpdateChannel.prerelease);
    expect(find.text('Stable'), findsNothing);
    expect(find.text('Beta (minor releases)'), findsNothing);
    expect(find.text('Pre-release'), findsOneWidget);
    expect(find.text('Forgejo server'), findsOneWidget);
  });
}
