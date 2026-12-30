import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/navigation/profile_navigation_scope.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/genre_tile.dart';
import 'package:scrunchee/widgets/hub_section.dart';

import '../test_helpers/prefs.dart';

/// Characterization tests for `HubSection`'s "locked focus" D-pad engine —
/// written ahead of BACKLOG-Y2 (extracting this engine into a reusable
/// primitive for Discovery/Profile) since none existed before: this is the
/// pattern Y2 wants Discovery/Profile to match, so its current real
/// behavior needs to be pinned down before anything here gets refactored.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  MediaHub buildHub(String id, int itemCount, {bool more = false}) {
    return MediaHub(
      id: id,
      title: 'Hub $id',
      type: 'movie',
      more: more,
      items: List.generate(
        itemCount,
        (i) => MediaItem(id: '${id}_item_$i', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Item $i'),
      ),
    );
  }

  Widget wrap(Widget child) => TranslationProvider(
    child: MaterialApp(theme: monoTheme(dark: true), home: child),
  );

  testWidgets('row title is bold on phone/desktop, not just TV (2026-09-20 regression)', (tester) async {
    // GenericHubRow's own titleStyle only bolded on TV before this fix —
    // this is the one shared engine every hub row in the app renders
    // through (Library Home rows, Library detail's related hubs, Discovery's
    // "More Like This" via this exact HubSection), so the bug was invisible
    // to a passing-count check and only caught by a real mobile screenshot
    // showing it next to an already-bold sibling title on the same screen.
    final hub = buildHub('h1', 2);
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(hub: hub, icon: Icons.movie),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleWidget = tester.widget<Text>(find.text('Hub h1'));
    expect(titleWidget.style?.fontWeight, FontWeight.bold);
    expect(titleWidget.style?.shadows, anyOf(isNull, isEmpty));
  });

  testWidgets('row title has a contrast shadow on TV (2026-09-20 real device report)', (tester) async {
    // A TV rail header has no scrim of its own behind it (unlike the hero
    // title above it) — its contrast against raw backdrop art depends
    // entirely on where the rail's live-measured height happens to land
    // it. Reported live: a header over a bright patch of key art read as
    // genuinely missing, not just low-contrast. A shadow — same fix as the
    // hero's own title already has — holds up regardless of what's behind it.
    TvDetectionService.debugSetTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetTVOverride(null));

    final hub = buildHub('h1', 2);
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(hub: hub, icon: Icons.movie),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleWidget = tester.widget<Text>(find.text('Hub h1'));
    expect(titleWidget.style?.shadows, isNotNull);
    expect(titleWidget.style!.shadows, isNotEmpty);
  });

  testWidgets('Right/Left move the locked focus index and report the newly-focused item', (tester) async {
    final hub = buildHub('h1', 4);
    final key = GlobalKey<HubSectionState>();
    MediaItem? lastFocused;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(key: key, hub: hub, icon: Icons.movie, onFocusedItemChanged: (item) => lastFocused = item),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(0);
    await tester.pump();
    expect(lastFocused?.id, 'h1_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(lastFocused?.id, 'h1_item_1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(lastFocused?.id, 'h1_item_2');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(lastFocused?.id, 'h1_item_1');
  });

  testWidgets('Right stops at the last item instead of wrapping or escaping', (tester) async {
    final hub = buildHub('h2', 2);
    final key = GlobalKey<HubSectionState>();
    MediaItem? lastFocused;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(key: key, hub: hub, icon: Icons.movie, onFocusedItemChanged: (item) => lastFocused = item),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(1);
    await tester.pump();
    expect(lastFocused?.id, 'h2_item_1');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    // Still on the last item — Right at the right edge is consumed, not
    // escaped to the next focusable widget (the whole point of "locked").
    expect(lastFocused?.id, 'h2_item_1');
  });

  testWidgets('Left at index 0 calls onNavigateToSidebar instead of moving', (tester) async {
    final hub = buildHub('h3', 3);
    final key = GlobalKey<HubSectionState>();
    var sidebarCalls = 0;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(key: key, hub: hub, icon: Icons.movie, onNavigateToSidebar: () => sidebarCalls++),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(0);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();

    expect(sidebarCalls, 1);
  });

  testWidgets('Down delegates to onVerticalNavigation; Up delegates too, falling back to onNavigateUp', (tester) async {
    final hub = buildHub('h4', 2);
    final key = GlobalKey<HubSectionState>();
    final verticalCalls = <bool>[];
    var navigateUpCalls = 0;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(
            key: key,
            hub: hub,
            icon: Icons.movie, // Returning false simulates "no hub above/below to move to" —
            // the boundary case onNavigateUp exists to handle.
            onVerticalNavigation: (isUp) {
              verticalCalls.add(isUp);
              return false;
            },
            onNavigateUp: () => navigateUpCalls++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(0);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(verticalCalls, [false]);
    expect(navigateUpCalls, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(verticalCalls, [false, true]);
    // onVerticalNavigation returned false (unhandled) for the Up press too,
    // so the boundary fallback fires.
    expect(navigateUpCalls, 1);
  });

  testWidgets('re-entering a row lands on its first item, not the one last focused (BACKLOG-AA44)', (tester) async {
    final hub = buildHub('h5', 4);
    final key = GlobalKey<HubSectionState>();
    MediaItem? lastFocused;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(key: key, hub: hub, icon: Icons.movie, onFocusedItemChanged: (item) => lastFocused = item),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(2);
    await tester.pump();
    expect(lastFocused?.id, 'h5_item_2');

    key.currentState!.requestFocusAtStart();
    await tester.pump();
    expect(lastFocused?.id, 'h5_item_0');
  });

  testWidgets('Back from a pushed page lands on the first item, a closed dialog does not (BACKLOG-AA44)', (
    tester,
  ) async {
    final hub = buildHub('h6', 4);
    final key = GlobalKey<HubSectionState>();
    final navigatorKey = GlobalKey<NavigatorState>();
    final observer = RouteObserver<PageRoute<dynamic>>();
    MediaItem? lastFocused;

    await tester.pumpWidget(
      ProfileNavigationScope(
        navigatorKey: navigatorKey,
        routeObserver: observer,
        mainScaffoldMessengerKey: GlobalKey<ScaffoldMessengerState>(),
        child: TranslationProvider(
          child: MaterialApp(
            navigatorKey: navigatorKey,
            navigatorObservers: [observer],
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: HubSection(
                key: key,
                hub: hub,
                icon: Icons.movie,
                onFocusedItemChanged: (item) => lastFocused = item,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAt(2);
    await tester.pump();

    // A dialog closing leaves the row where it was.
    showDialog<void>(context: navigatorKey.currentContext!, builder: (_) => const Text('dialog'));
    await tester.pumpAndSettle();
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(lastFocused?.id, 'h6_item_3');

    // Back from a page (a title's detail screen) resets it to the first item.
    navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('detail'))));
    await tester.pumpAndSettle();
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(lastFocused?.id, 'h6_item_1');
  });

  testWidgets('chip (genre/studio) tiles render at a real 16:9 ratio, not stretched by a dead caption budget '
      '(2026-09-30 real device report)', (tester) async {
    // BACKLOG-Y28 follow-up: GenreTile draws its own label inside the box,
    // so the row's `showsCaption` budget below it is always dead space —
    // but a horizontal ListView gives every item a *tight* cross-axis
    // constraint equal to the row's own height, so that dead space still
    // inflated the tile's actual rendered height regardless of what was
    // requested (confirmed via a widget-test size probe against a real
    // mobile screenshot measurement, back when this used a fixed 144x81
    // override). Pins `showsCaption: false` for chip hubs specifically —
    // tiles now use `forceWideAspectRatio`'s density-responsive sizing
    // (matching Continue Watching's own card size, explicit user
    // direction) rather than a fixed override, so this checks the *ratio*
    // stays a real 16:9 rather than an absolute size.
    final hub = MediaHub(
      id: 'genre_hub',
      title: 'Genres',
      type: 'genre',
      items: [MediaItem(id: 'g1', backend: MediaBackend.plex, kind: MediaKind.unknown, title: 'Action')],
    );
    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: HubSection(hub: hub, icon: Icons.movie),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Not exactly 16/9 — the tile's own width is shrunk by half the
    // inter-tile gap on each side for visual spacing (`width - chipGap`
    // in hub_section.dart), while height stays the row's raw computed
    // poster height; a wider tolerance absorbs that expected deviation
    // without losing the real invariant this pins (nowhere near the old
    // near-square ~1.1:1 the caption-budget bug produced).
    final size = tester.getSize(find.byType(GenreTile).first);
    expect(size.width / size.height, closeTo(16 / 9, 0.15));
  });

  for (final type in ['person', 'genre']) {
    testWidgets('a touch/mouse tap on a $type card activates it (2026-10-18 real device report)', (tester) async {
      // Cast/genre/studio cards have no tap surface of their own, and
      // GenericHubRow's wrapper only taps in keyboard mode — so a tap on
      // the card itself did nothing on mobile and desktop.
      final hub = MediaHub(
        id: '${type}_hub',
        title: 'Hub',
        type: type,
        items: [MediaItem(id: 'x1', backend: MediaBackend.plex, kind: MediaKind.unknown, title: 'Someone')],
      );
      MediaItem? activated;
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: HubSection(
              hub: hub,
              icon: Icons.movie,
              onActivateOverride: (item) {
                activated = item;
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Someone').first);
      await tester.pumpAndSettle();
      expect(activated?.id, 'x1');
    });
  }
}
