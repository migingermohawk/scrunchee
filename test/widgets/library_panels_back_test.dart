import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/connection_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/focus/focus_ring.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_library.dart';
import 'package:scrunchee/profiles/active_profile_provider.dart';
import 'package:scrunchee/profiles/jellyfin_public_users_service.dart';
import 'package:scrunchee/profiles/plex_home_service.dart';
import 'package:scrunchee/profiles/profile_connection_registry.dart';
import 'package:scrunchee/profiles/profile_registry.dart';
import 'package:scrunchee/providers/hidden_libraries_provider.dart';
import 'package:scrunchee/providers/libraries_provider.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/library_management_sheet.dart';
import 'package:scrunchee/widgets/library_tab_order_sheet.dart';
import 'package:scrunchee/widgets/main_nav_tab_order_sheet.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';

import '../test_helpers/prefs.dart';

/// AB14: on TV (and desktop) the Libraries tab's Manage Libraries and Library tabs panels, and
/// Settings' Navigation Tab Order, open as a route above the main screen's sheet host. Back then
/// asked the host to close a sheet it wasn't showing, so the panel could not be left. These open
/// the panels the way the app does (a tab's own navigator inside the host) and check Back, the
/// focus on open and the shared focus ring.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TvDetectionService.debugSetTVOverride(true);
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  late BuildContext tabContext;

  Future<void> pumpTab(WidgetTester tester, {bool keyboard = true}) async {
    // The providers read storage and the database: real async, outside the test's fake clock.
    final (activeProfile, libraries, hidden) = (await tester.runAsync(() async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final connections = ConnectionRegistry(db);
      final profileConnections = ProfileConnectionRegistry(db);
      final activeProfile = ActiveProfileProvider(
        registry: ProfileRegistry(db),
        plexHome: PlexHomeService(
          connections: connections,
          profileConnections: profileConnections,
          plexHomeUserFetcher: (_) async => const [],
        ),
        connections: connections,
        profileConnections: profileConnections,
        jellyfinPublicUsers: JellyfinPublicUsersService(
          connections: connections,
          publicUserFetcher: (_) async => const [],
        ),
      );
      addTearDown(activeProfile.dispose);
      final libraries = LibrariesProvider();
      await libraries.updateLibraryOrder(const [
        MediaLibrary(id: '1', backend: MediaBackend.jellyfin, title: 'Movies', kind: MediaKind.movie, serverId: 's'),
        MediaLibrary(id: '2', backend: MediaBackend.jellyfin, title: 'TV Shows', kind: MediaKind.show, serverId: 's'),
      ]);
      addTearDown(libraries.dispose);
      final hidden = HiddenLibrariesProvider();
      await hidden.ensureInitialized();
      addTearDown(hidden.dispose);
      return (activeProfile, libraries, hidden);
    }))!;

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<ActiveProfileProvider>.value(value: activeProfile),
            ChangeNotifierProvider<LibrariesProvider>.value(value: libraries),
            ChangeNotifierProvider<HiddenLibrariesProvider>.value(value: hidden),
          ],
          child: InputModeTracker(
            child: MaterialApp(
              theme: monoTheme(dark: true),
              // The main screen's sheet host, with a tab's own navigator inside it.
              home: OverlaySheetHost(
                child: Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (context) {
                      tabContext = context;
                      return const Scaffold(body: SizedBox.expand());
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (keyboard) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // keyboard (remote) mode
      await tester.pump();
    }
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  /// How strongly the focus ring shows around the row whose title is [label] (0 to 1).
  double ringAround(WidgetTester tester, String label) {
    final box = tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is DecoratedBox && w.decoration is FocusRingDecoration),
          )
          .first,
    );
    return (box.decoration as FocusRingDecoration).visible;
  }

  final panels = <String, ({Future<void> Function(BuildContext) open, String title, String firstRow})>{
    'Manage libraries': (
      open: (context) => showLibraryManagementSheet(context),
      title: 'Manage libraries',
      firstRow: 'Movies',
    ),
    'Library tabs': (
      open: (context) => showLibraryTabOrderSheet(context),
      title: 'Library tabs',
      firstRow: 'Recommended',
    ),
    'Navigation tab order': (
      open: (context) => showMainNavTabOrderSheet(context),
      title: 'Navigation tab order',
      firstRow: '',
    ),
  };

  for (final MapEntry(key: name, value: panel) in panels.entries) {
    group(name, () {
      Future<void> open(WidgetTester tester) async {
        await pumpTab(tester);
        unawaited(panel.open(tabContext));
        await tester.pumpAndSettle();
        expect(find.text(panel.title), findsOneWidget);
      }

      testWidgets('Back closes it', (tester) async {
        await open(tester);
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.text(panel.title), findsNothing);
      });

      testWidgets('Back closes it after opening it with the mouse (desktop)', (tester) async {
        TvDetectionService.debugSetTVOverride(false); // a desktop starts in pointer mode
        await pumpTab(tester, keyboard: false);
        unawaited(panel.open(tabContext));
        await tester.pumpAndSettle();
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.text(panel.title), findsNothing);
      });

      testWidgets('Back closes it from the header buttons too', (tester) async {
        await open(tester);
        await press(tester, LogicalKeyboardKey.arrowUp); // first row -> header
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.text(panel.title), findsNothing);
      });

      testWidgets('Back leaves move mode first, then closes', (tester) async {
        await open(tester);
        await press(tester, LogicalKeyboardKey.enter); // pick up the first row
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.text(panel.title), findsOneWidget, reason: 'the first Back only cancels the move');
        await press(tester, LogicalKeyboardKey.escape);
        expect(find.text(panel.title), findsNothing);
      });

      if (panel.firstRow.isNotEmpty) {
        testWidgets('opens with focus on the first row, shown by the accent ring', (tester) async {
          await open(tester);
          expect(ringAround(tester, panel.firstRow), 1);

          // On the header buttons the row loses its ring.
          await press(tester, LogicalKeyboardKey.arrowUp);
          expect(ringAround(tester, panel.firstRow), 0);
        });
      }
    });
  }

  testWidgets("Manage Libraries: a library's options menu opens, and Back closes just the menu", (tester) async {
    await pumpTab(tester);
    unawaited(showLibraryManagementSheet(tabContext));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowRight); // the row's options button
    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text(t.libraries.customizeTabs), findsOneWidget, reason: 'the menu opens (it did nothing before)');

    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text(t.libraries.customizeTabs), findsNothing);
    expect(find.text('Manage libraries'), findsOneWidget);
  });

  testWidgets('popAdaptive inside a sheet the host shows still closes that sheet', (tester) async {
    await pumpTab(tester);
    late BuildContext sheetContext;
    unawaited(
      OverlaySheetController.showAdaptive<void>(
        tabContext,
        builder: (context) {
          sheetContext = context;
          return const Text('In a sheet');
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('In a sheet'), findsOneWidget);

    OverlaySheetController.popAdaptive(sheetContext);
    await tester.pumpAndSettle();
    expect(find.text('In a sheet'), findsNothing);
    expect(Navigator.of(tabContext).canPop(), isFalse, reason: "the tab's own page stays");
  });
}
