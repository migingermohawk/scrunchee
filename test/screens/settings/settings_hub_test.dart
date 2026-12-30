import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/screens/settings/settings_registry.dart';
import 'package:scrunchee/screens/settings/settings_screen.dart';
import 'package:scrunchee/screens/settings/settings_search_rows.dart';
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

// BACKLOG-AA98: the Settings screen is eight areas plus search, and a plugin-managed setting is
// hidden from both. These guard the structure so a screen cannot silently become unreachable.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> pumpHub(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<ActiveProfileProvider>(
        create: (_) => _FakeActiveProfile(),
        child: MaterialApp(theme: monoTheme(dark: true), home: const SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('wide window: moving up the areas with the keys stays below the title bar', (tester) async {
    tester.view.physicalSize = const Size(1600, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHub(tester);
    Focus.of(tester.element(find.text('Look & feel'))).requestFocus();
    await tester.pumpAndSettle();

    for (final key in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowUp]) {
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        // Up from the first area goes to the search box, which has its own place under the bar.
        final focused = FocusManager.instance.primaryFocus!.rect;
        expect(
          focused.top,
          greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
          reason: '${key.keyLabel} $i',
        );
      }
    }
  });

  test('area and screen ids are unique', () {
    final areaIds = settingsAreas.map((a) => a.id).toList();
    expect(areaIds.toSet().length, areaIds.length);
    final ids = settingsAreas.expand((a) => a.destinations).map((d) => d.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(settingsAreas, hasLength(8));
  });

  test('every settings screen is listed in the registry (or is opened from one that is)', () {
    const openedFromAnotherScreen = {
      'SettingsScreen',
      'TraktSettingsScreen',
      'ScrobTrackerSettingsScreen',
      'TrackerSettingsScreen',
      'BackupSettingsScreen',
      'UpdateSourcesSettingsScreen',
    };
    final registry = File('lib/screens/settings/settings_registry.dart').readAsStringSync();
    final names = <String>{};
    for (final f in Directory('lib/screens/settings').listSync().whereType<File>()) {
      names.addAll(
        RegExp(
          r'^class (\w+SettingsScreen)\b',
          multiLine: true,
        ).allMatches(f.readAsStringSync()).map((m) => m.group(1)!),
      );
    }
    final missing = names.difference(openedFromAnotherScreen).where((n) => !registry.contains(n));
    expect(missing, isEmpty, reason: 'add these screens to settings_registry.dart');
  });

  testWidgets(
    'shows six areas (Updates only where update checks are on), and Server settings only once the plugin manages something',
    (tester) async {
      await pumpHub(tester);
      for (final title in [
        'Look & feel',
        'Home and navigation',
        'Playback',
        'Downloads',
        'Accounts and services',
        'Advanced',
      ]) {
        expect(find.text(title), findsOneWidget, reason: title);
      }
      expect(find.text('Server settings'), findsNothing);

      await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
        ScrunchManagedField.splashScreen,
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Server settings'), findsOneWidget);
    },
  );

  testWidgets('search finds a screen by one of its setting names and says where it lives', (tester) async {
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'subtitle size');
    await tester.pumpAndSettle();
    expect(find.text('In Playback'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No settings match'), findsOneWidget);
  });

  test('every searchable setting belongs to a page in the registry', () {
    final ids = settingsAreas.expand((a) => a.destinations).map((d) => d.id).toSet();
    expect(settingsRowsByDestination.keys.where((k) => !ids.contains(k)), isEmpty);
    for (final rows in settingsRowsByDestination.values) {
      for (final row in rows) {
        expect(row.title(), isNotEmpty);
      }
    }
  });

  testWidgets('search finds a single setting and says which page it is on', (tester) async {
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'rewind');
    await tester.pumpAndSettle();
    expect(find.text('Rewind on resume'), findsOneWidget);
    expect(find.text('In Playback › Seek & timing'), findsOneWidget);
  });

  testWidgets('search does not find a setting the plugin manages', (tester) async {
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'skip intro');
    await tester.pumpAndSettle();
    expect(find.text('Auto skip intro'), findsOneWidget);

    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.autoSkip,
    ]);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'skip intro ');
    await tester.pumpAndSettle();
    expect(find.text('Auto skip intro'), findsNothing);
  });

  testWidgets('search does not find Server settings while nothing is managed', (tester) async {
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'plugin');
    await tester.pumpAndSettle();
    expect(find.textContaining('No settings match'), findsOneWidget);
  });

  testWidgets('API keys is not offered when the plugin manages every key', (tester) async {
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'tmdb');
    await tester.pumpAndSettle();
    expect(find.text('API keys'), findsOneWidget);

    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.tmdbApiKey,
      ScrunchManagedField.traktClientId,
      ScrunchManagedField.traktClientSecret,
      ScrunchManagedField.simklClientId,
    ]);
    await tester.enterText(find.byType(TextField), 'api keys');
    await tester.pumpAndSettle();
    expect(find.text('API keys'), findsNothing);
  });

  testWidgets('Seerr is not offered when the plugin manages everything on it', (tester) async {
    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.seerrConnection,
      ScrunchManagedField.showSeerrRowsOnHome,
      ScrunchManagedField.includeSeerrInHero,
      ScrunchManagedField.requestLabels,
    ]);
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'seerr');
    await tester.pumpAndSettle();
    // Neither the page nor a setting on it. Settings elsewhere that mention Seerr are still found,
    // as search matches what a setting does (UI-18).
    expect(find.textContaining('Seerr settings'), findsNothing);
  });

  testWidgets('Tag rules is not offered when the plugin manages everything on it', (tester) async {
    await pumpHub(tester);
    await tester.enterText(find.byType(TextField), 'tag rules');
    await tester.pumpAndSettle();
    expect(find.text('In Look & feel'), findsOneWidget);

    await SettingsService.instance.write(SettingsService.scrunchManagedFieldsForProfile('p1'), [
      ScrunchManagedField.tagRules,
      ScrunchManagedField.mediaSourceBadges,
    ]);
    await tester.enterText(find.byType(TextField), 'tag rule');
    await tester.pumpAndSettle();
    expect(find.text('In Look & feel'), findsNothing);
  });
}
