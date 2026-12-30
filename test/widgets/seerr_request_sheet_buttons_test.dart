import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/seerr_request_options.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/request_labels.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/seerr_request_sheet.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-AA90: the request sheet's two buttons (their names, the Seerr
/// permissions behind them) and the advanced options step.
class _FakeSeerr extends SeerrProvider {
  _FakeSeerr(AppDatabase db, {this.normal = true, this.fourK = false, this.auto = true, this.advanced = false})
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  final bool normal;
  final bool fourK;
  final bool auto;
  final bool advanced;

  @override
  bool canRequest(DiscoverMediaKind kind) => normal;
  @override
  bool canRequest4k(DiscoverMediaKind kind) => fourK;
  @override
  bool isAutoApproved(DiscoverMediaKind kind, {bool is4k = false}) => auto;
  @override
  bool get canUseAdvancedRequestOptions => advanced;

  @override
  Future<List<SeerrRequestServer>> fetchRequestServers(DiscoverMediaKind kind) async => const [
    SeerrRequestServer(id: 0, name: 'Movies Stream', isDefault: true, is4k: true),
    SeerrRequestServer(id: 1, name: 'Movies Download', isDefault: true, is4k: false),
  ];

  @override
  Future<SeerrRequestServerOptions> fetchRequestServerOptions(DiscoverMediaKind kind, int serverId) async =>
      const SeerrRequestServerOptions(
        profiles: [SeerrQualityProfile(id: 9, name: 'Download')],
        rootFolders: ['/media/Movies'],
        tags: [SeerrTag(id: 20, label: 'download')],
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const movie = DiscoverMediaItem(tmdbId: 1, title: 'A Movie', mediaType: DiscoverMediaKind.movie);

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  Future<SeerrRequestSheetResult?> open(WidgetTester tester, _FakeSeerr seerr) async {
    SeerrRequestSheetResult? result;
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<SeerrProvider>.value(
        value: seerr,
        child: TranslationProvider(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => result = await showSeerrRequestSheet(context, item: movie, seasons: const []),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  _FakeSeerr fake(
    WidgetTester tester, {
    bool normal = true,
    bool fourK = false,
    bool auto = true,
    bool advanced = false,
  }) {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    return _FakeSeerr(db, normal: normal, fourK: fourK, auto: auto, advanced: advanced);
  }

  testWidgets('both buttons with the standard names when the account can request in 4K', (tester) async {
    await open(tester, fake(tester, fourK: true));
    expect(find.widgetWithText(FilledButton, t.seerr.request), findsOneWidget);
    expect(find.widgetWithText(FilledButton, t.seerr.request4kLabel), findsOneWidget);
  });

  testWidgets('only the normal button without the 4K permission', (tester) async {
    await open(tester, fake(tester));
    expect(find.widgetWithText(FilledButton, t.seerr.request), findsOneWidget);
    expect(find.widgetWithText(FilledButton, t.seerr.request4kLabel), findsNothing);
  });

  Color? buttonColor(WidgetTester tester, String label) => tester
      .widget<Material>(
        find.descendant(of: find.widgetWithText(FilledButton, label), matching: find.byType(Material)).first,
      )
      .color;

  testWidgets('two buttons are both soft until the pointer is on one, which fills (feedback 2026-11-08)', (
    tester,
  ) async {
    await open(tester, fake(tester, fourK: true));
    final primary = monoTheme(dark: true).colorScheme.primary;
    expect(buttonColor(tester, t.seerr.request), isNot(primary));
    expect(buttonColor(tester, t.seerr.request4kLabel), isNot(primary));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.widgetWithText(FilledButton, t.seerr.request4kLabel)));
    await tester.pumpAndSettle();
    expect(buttonColor(tester, t.seerr.request4kLabel), primary);
    expect(buttonColor(tester, t.seerr.request), isNot(primary));
  });

  testWidgets('a single button stays filled', (tester) async {
    await open(tester, fake(tester));
    expect(buttonColor(tester, t.seerr.request), monoTheme(dark: true).colorScheme.primary);
  });

  testWidgets('renamed buttons replace both names; blank goes back to the standard wording', (tester) async {
    final settings = SettingsService.instance;
    await settings.write(RequestLabels.normalPrefFor(null), 'Download');
    await settings.write(RequestLabels.altPrefFor(null), 'Stream');
    await open(tester, fake(tester, fourK: true));
    expect(find.widgetWithText(FilledButton, 'Download'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Stream'), findsOneWidget);
    expect(find.text(t.seerr.request4kLabel), findsNothing);
  });

  testWidgets('no permission to request: a message and no button', (tester) async {
    await open(tester, fake(tester, normal: false));
    expect(find.text(t.seerr.noRequestPermission), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a request that is not auto-approved says it waits for approval', (tester) async {
    await open(tester, fake(tester, auto: false));
    expect(find.text(t.seerr.requestWaitsForApproval), findsOneWidget);
  });

  testWidgets('auto-approved: nothing about approval', (tester) async {
    await open(tester, fake(tester));
    expect(find.text(t.seerr.requestWaitsForApproval), findsNothing);
  });

  testWidgets('the 4K button sends the 4K flag and nothing else', (tester) async {
    SeerrRequestSheetResult? result;
    final seerr = fake(tester, fourK: true);
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<SeerrProvider>.value(
        value: seerr,
        child: TranslationProvider(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => result = await showSeerrRequestSheet(context, item: movie, seasons: const []),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, t.seerr.request4kLabel));
    await tester.pumpAndSettle();
    expect(result?.is4k, isTrue);
    expect(result?.choices.isEmpty, isTrue);
  });

  testWidgets('an account with the advanced options gets them after pressing a button; Default sends nothing', (
    tester,
  ) async {
    SeerrRequestSheetResult? result;
    final seerr = fake(tester, advanced: true);
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<SeerrProvider>.value(
        value: seerr,
        child: TranslationProvider(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => result = await showSeerrRequestSheet(context, item: movie, seasons: const []),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, t.seerr.request));
    await tester.pumpAndSettle();

    // The options step: Seerr's folder, quality and tags, each starting at Default.
    expect(find.text(t.seerr.requestOptionFolder), findsWidgets);
    expect(find.text(t.seerr.requestOptionQuality), findsWidgets);
    expect(find.text('download'), findsOneWidget); // the tag chip
    await tester.tap(find.widgetWithText(FilledButton, t.seerr.request));
    await tester.pumpAndSettle();
    expect(result?.choices.isEmpty, isTrue);
  });

  testWidgets('a tag ticked on the options step is sent', (tester) async {
    SeerrRequestSheetResult? result;
    final seerr = fake(tester, advanced: true);
    addTearDown(seerr.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<SeerrProvider>.value(
        value: seerr,
        child: TranslationProvider(
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => result = await showSeerrRequestSheet(context, item: movie, seasons: const []),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, t.seerr.request));
    await tester.pumpAndSettle();
    await tester.tap(find.text('download'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, t.seerr.request));
    await tester.pumpAndSettle();
    expect(result?.choices.tags, [20]);
    expect(result?.choices.rootFolder, isNull);
  });
}
