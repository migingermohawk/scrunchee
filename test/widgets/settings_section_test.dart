import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/services/scrunch_sync_service.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/plugin_gated_setting.dart';
import 'package:scrunchee/widgets/settings_section.dart';

import '../test_helpers/prefs.dart';

class _FakeActiveProfile extends ChangeNotifier implements ActiveProfileProvider {
  @override
  String? get activeId => 'p1';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// User, 2026-10-26: "if a setting is managed by Scrunchee it's hidden from the user, and if all
// options in a section are hidden then the section is hidden". Found because the Display
// screen's "Startup" heading was left on screen with nothing under it.
void main() {
  const gated = ScrunchManagedField.splashScreen;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> setManaged(List<String> fields) async {
    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), fields);
  }

  Widget wrap(Widget child) => ChangeNotifierProvider<ActiveProfileProvider>(
    create: (_) => _FakeActiveProfile(),
    child: MaterialApp(
      theme: monoTheme(dark: true),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  Widget gatedRow() => PluginGatedSetting(
    fieldName: gated,
    builder: (_) => const ListTile(title: Text('Splash screen')),
  );

  testWidgets('shows its heading, description and rows when nothing is managed', (tester) async {
    await tester.pumpWidget(
      wrap(SettingsSection(title: 'Startup', description: 'What happens at launch', children: [gatedRow()])),
    );
    await tester.pumpAndSettle();

    expect(find.text('Startup'), findsOneWidget);
    expect(find.text('What happens at launch'), findsOneWidget);
    expect(find.text('Splash screen'), findsOneWidget);
  });

  testWidgets('a section whose only row is managed by the plugin is not drawn at all', (tester) async {
    await setManaged([gated]);
    await tester.pumpWidget(
      wrap(SettingsSection(title: 'Startup', description: 'What happens at launch', children: [gatedRow()])),
    );
    await tester.pumpAndSettle();

    expect(find.text('Startup'), findsNothing, reason: 'no heading with nothing under it');
    expect(find.text('What happens at launch'), findsNothing);
    expect(find.text('Splash screen'), findsNothing);
  });

  testWidgets('a managed row is dropped but the rest of the section stays', (tester) async {
    await setManaged([gated]);
    await tester.pumpWidget(
      wrap(
        SettingsSection(
          title: 'Look',
          children: [
            gatedRow(),
            const ListTile(title: Text('Focus glow')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Look'), findsOneWidget);
    expect(find.text('Focus glow'), findsOneWidget);
    expect(find.text('Splash screen'), findsNothing);
  });

  testWidgets('comes back when the plugin lets go, and goes again when it takes over', (tester) async {
    await tester.pumpWidget(wrap(SettingsSection(title: 'Startup', children: [gatedRow()])));
    await tester.pumpAndSettle();
    expect(find.text('Startup'), findsOneWidget);

    await setManaged([gated]);
    await tester.pumpAndSettle();
    expect(find.text('Startup'), findsNothing);

    await setManaged([]);
    await tester.pumpAndSettle();
    expect(find.text('Startup'), findsOneWidget);
    expect(find.text('Splash screen'), findsOneWidget);
  });

  testWidgets('a section with no gated rows behaves as before', (tester) async {
    await tester.pumpWidget(
      wrap(
        const SettingsSection(
          title: 'Plain',
          description: 'Just rows',
          children: [
            ListTile(title: Text('One')),
            ListTile(title: Text('Two')),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Plain'), findsOneWidget);
    expect(find.text('One'), findsOneWidget);
    expect(find.text('Two'), findsOneWidget);
  });

  group('SwitchWithOptions (a switch in its own section, its options in a second one)', () {
    Widget switchWith({required bool on, bool optionHidden = false}) => SwitchWithOptions(
      title: 'Splash',
      description: 'The animated logo',
      switchRow: const ListTile(title: Text('Splash screen')),
      optionsVisible: on,
      optionsTitle: 'Logo length',
      optionsDescription: 'How long it plays',
      options: [
        if (optionHidden)
          PluginGatedSetting(
            fieldName: gated,
            builder: (_) => const ListTile(title: Text('Duration')),
          )
        else
          const ListTile(title: Text('Duration')),
      ],
    );

    testWidgets('while the switch is on, the options have their own section with a heading', (tester) async {
      await tester.pumpWidget(wrap(switchWith(on: true)));
      await tester.pumpAndSettle();
      expect(find.text('Splash'), findsOneWidget);
      expect(find.text('Splash screen'), findsOneWidget);
      expect(find.text('Logo length'), findsOneWidget);
      expect(find.text('How long it plays'), findsOneWidget);
      expect(find.text('Duration'), findsOneWidget);
    });

    testWidgets('while it is off, the options section is gone, heading and all', (tester) async {
      await tester.pumpWidget(wrap(switchWith(on: false)));
      await tester.pumpAndSettle();
      expect(find.text('Splash screen'), findsOneWidget, reason: 'the switch itself stays');
      expect(find.text('Logo length'), findsNothing);
      expect(find.text('Duration'), findsNothing);
    });

    testWidgets('options the plugin manages are hidden, and so is their section', (tester) async {
      await setManaged([gated]);
      await tester.pumpWidget(wrap(switchWith(on: true, optionHidden: true)));
      await tester.pumpAndSettle();
      expect(find.text('Splash screen'), findsOneWidget);
      expect(find.text('Logo length'), findsNothing);
    });
  });
}
