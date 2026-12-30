import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/scrob/scrob_watcher.dart';
import 'package:scrunchee/providers/scrob_profile_provider.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';
import 'package:scrunchee/screens/profile/profile_screen.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/scrob_watchers_row.dart';

import '../test_helpers/prefs.dart';

class _FakeRatings extends ScrobRatingsProvider {
  final List<ScrobWatcher> watchers;
  _FakeRatings(this.watchers);

  @override
  Future<List<ScrobWatcher>> watchersFor({required int tmdbId, required bool isShow}) async => watchers;
}

List<ScrobWatcher> _people(int n) => [
  for (var i = 0; i < n; i++) ScrobWatcher(id: i, displayName: 'Friend $i', lastWatchedAt: DateTime(2026, 10, 1 + i)),
];

void main() {
  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Widget host(ScrobRatingsProvider provider, {bool interactive = true, bool asChip = false}) => TranslationProvider(
    child: ChangeNotifierProvider<ScrobRatingsProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: monoTheme(dark: true),
        home: Scaffold(
          body: ScrobWatchersRow(tmdbId: 1, isShow: false, interactive: interactive, asChip: asChip),
        ),
      ),
    ),
  );

  testWidgets('draws nothing when nobody watched it', (tester) async {
    await tester.pumpWidget(host(_FakeRatings(const [])));
    await tester.pumpAndSettle();
    expect(find.text(t.discover.watchedBy), findsNothing);
  });

  testWidgets('five faces then +N, and selecting opens the full list', (tester) async {
    await tester.pumpWidget(host(_FakeRatings(_people(7))));
    await tester.pumpAndSettle();
    expect(find.text(t.discover.watchedBy), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    expect(find.byType(Tooltip), findsNWidgets(5));

    // The list is lazily built, so check its first entries (the test
    // window is too short for all seven).
    expect(find.text('Friend 0'), findsNothing);
    await tester.tap(find.text('+2'));
    await tester.pumpAndSettle();
    expect(find.text('Friend 0'), findsOneWidget);
    expect(find.byType(ListTile), findsWidgets);
  });

  testWidgets('a row in the full list opens that person (it used to do nothing)', (tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<ScrobRatingsProvider>.value(value: _FakeRatings(_people(3))),
            ChangeNotifierProvider<ScrobProfileProvider>.value(value: ScrobProfileProvider()),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(body: ScrobWatchersRow(tmdbId: 1, isShow: false, asChip: true)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.discover.watchedBy));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsNothing);

    await tester.tap(find.text('Friend 0'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final screen = tester.widget<ProfileScreen>(find.byType(ProfileScreen));
    expect(screen.userId, 0);
    expect(screen.initialDisplayName, 'Friend 0');
  });

  testWidgets('TV (interactive: false) shows the faces without a focus stop', (tester) async {
    await tester.pumpWidget(host(_FakeRatings(_people(2)), interactive: false));
    await tester.pumpAndSettle();
    expect(find.byType(Tooltip), findsNWidgets(2));
    await tester.tap(find.byType(Tooltip).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('hero chip (asChip): label + faces in one pill, tap opens the list', (tester) async {
    await tester.pumpWidget(host(_FakeRatings(_people(1)), asChip: true));
    await tester.pumpAndSettle();
    expect(find.text(t.discover.watchedBy), findsOneWidget);
    expect(find.byType(Tooltip), findsOneWidget);

    await tester.tap(find.text(t.discover.watchedBy));
    await tester.pumpAndSettle();
    expect(find.text('Friend 0'), findsOneWidget);
  });

  testWidgets('hero chip draws nothing when nobody watched it', (tester) async {
    await tester.pumpWidget(host(_FakeRatings(const []), asChip: true));
    await tester.pumpAndSettle();
    expect(find.text(t.discover.watchedBy), findsNothing);
  });

  testWidgets('preloaded watchers render without asking the provider', (tester) async {
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ScrobRatingsProvider>.value(
          value: _FakeRatings(const []),
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(body: ScrobWatchersRow(tmdbId: 1, isShow: false, asChip: true, watchers: _people(2))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(t.discover.watchedBy), findsOneWidget);
    expect(find.byType(Tooltip), findsNWidgets(2));
  });
}
