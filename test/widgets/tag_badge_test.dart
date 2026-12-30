import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/tag_rules.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/widgets/tag_badge.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-AA89: the badges come from the tag rules, nothing is built in.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const stream = TagRule(id: 's', name: 'Stream', tags: ['stream'], icon: 'cloud', color: 'lightBlue');
  const local = TagRule(id: 'l', name: 'Local', tags: ['download', 'local'], icon: 'save', color: 'green');
  const hidden = TagRule(id: 'h', name: 'Hidden', tags: ['secret'], icon: 'lock', showBadge: false);

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    await SettingsService.instance.write(SettingsService.showMediaSourceBadges, true);
    await SettingsService.instance.write(TagRules.prefFor(null), TagRules.encode([stream, local, hidden]));
  });

  MediaItem itemWithLabels(List<String>? labels) =>
      MediaItem(id: '1', backend: MediaBackend.jellyfin, kind: MediaKind.movie, title: 'Test', labels: labels);

  Future<void> pump(WidgetTester tester, MediaItem item) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 300,
            child: Stack(children: [TagRuleBadge(item: item)]),
          ),
        ),
      ),
    );
  }

  bool icon(Widget w, IconData data) => w is AppIcon && w.icon == data;

  testWidgets("shows the matching rule's own icon", (tester) async {
    await pump(tester, itemWithLabels(['stream']));
    expect(find.byWidgetPredicate((w) => icon(w, Symbols.cloud_rounded)), findsOneWidget);
    expect(find.byWidgetPredicate((w) => icon(w, Symbols.save_rounded)), findsNothing);
  });

  testWidgets('a rule with several tags matches on any of them, ignoring case', (tester) async {
    await pump(tester, itemWithLabels(['LOCAL']));
    expect(find.byWidgetPredicate((w) => icon(w, Symbols.save_rounded)), findsOneWidget);
  });

  testWidgets('shows a badge for every rule that matches', (tester) async {
    await pump(tester, itemWithLabels(['download', 'stream']));
    expect(find.byWidgetPredicate((w) => icon(w, Symbols.cloud_rounded)), findsOneWidget);
    expect(find.byWidgetPredicate((w) => icon(w, Symbols.save_rounded)), findsOneWidget);
  });

  testWidgets('a rule with its badge switched off shows none', (tester) async {
    await pump(tester, itemWithLabels(['secret']));
    expect(find.byType(AppIcon), findsNothing);
  });

  testWidgets('shows nothing for an untagged item', (tester) async {
    await pump(tester, itemWithLabels(null));
    expect(find.byType(AppIcon), findsNothing);
  });

  testWidgets('shows nothing when badges are switched off', (tester) async {
    await SettingsService.instance.write(SettingsService.showMediaSourceBadges, false);
    await pump(tester, itemWithLabels(['stream']));
    expect(find.byType(AppIcon), findsNothing);
  });

  testWidgets('with no rules nothing is built in: even "stream" shows nothing', (tester) async {
    await SettingsService.instance.write(TagRules.prefFor(null), '');
    await pump(tester, itemWithLabels(['stream', 'download']));
    expect(find.byType(AppIcon), findsNothing);
  });
}
