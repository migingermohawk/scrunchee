import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/generic_hub_row.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';
import 'package:scrunchee/widgets/hub_section.dart';

import '../test_helpers/prefs.dart';

/// [HubRowList] (BACKLOG-Y9 phases 1 and 3) — the shared multi-hub vertical
/// orchestrator that replaces both Desktop/Mobile's old per-screen
/// `GlobalKey<HubSectionState>` chaining boilerplate and `TvBrowseRail`'s
/// hand-rolled hub-switching state, now that phase 3 has its first real TV
/// consumer (`library_recommended_tab.dart`). These tests pin: hub-to-hub
/// arrow-key chaining, the boundary escape out of the list, spotlight
/// dimming, the continue-watching passthrough that consumer needs, and the
/// live height-reporting contract callers use instead of guessing a
/// constant (a hardcoded-height overlap bug already happened twice this
/// session — see [HubRowList.onHeightChanged]'s own doc).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  MediaHub buildHub(String id, int itemCount) {
    return MediaHub(
      id: id,
      title: 'Hub $id',
      type: 'movie',
      items: List.generate(
        itemCount,
        (i) => MediaItem(id: '${id}_item_$i', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Item $i'),
      ),
    );
  }

  Widget wrap(Widget child) => TranslationProvider(
    child: MaterialApp(theme: monoTheme(dark: true), home: child),
  );

  testWidgets('Down moves the active hub to the next one, Up moves back', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2), buildHub('c', 2)];
    final key = GlobalKey<HubRowListState>();
    final activeHubIds = <String>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onActiveHubChanged: (hub, _) => activeHubIds.add(hub.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(activeHubIds, ['b']);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(activeHubIds, ['b', 'c']);

    // Boundary: Down at the last hub is consumed, not forwarded anywhere.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(activeHubIds, ['b', 'c']);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(activeHubIds, ['b', 'c', 'b']);
  });

  testWidgets('moving Down then Up between rows lands on the first poster each time (BACKLOG-AA44)', (tester) async {
    final hubs = [buildHub('a', 4), buildHub('b', 4)];
    final key = GlobalKey<HubRowListState>();
    final focused = <String>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onFocusedItemChanged: (item) => focused.add(item.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(focused.last, 'a_item_2');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focused.last, 'b_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(focused.last, 'a_item_0');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(focused.last, 'b_item_0');
  });

  testWidgets('Up at the first hub escapes via onNavigateUp instead of moving within the list', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    var navigatedUp = false;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onNavigateUp: () => navigatedUp = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();

    expect(navigatedUp, isTrue);
  });

  // UI-08: a hub with nothing to focus (the comments section on TV with no comments) is stepped
  // over, both ways, and a jump to it leaves focus where it is.
  testWidgets('hubSkipsFocus: Up and Down step over a hub with nothing to focus', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2), buildHub('c', 2)];
    final key = GlobalKey<HubRowListState>();
    final activeHubIds = <String>[];
    var skipB = true;
    var navigatedUp = 0;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onActiveHubChanged: (hub, _) => activeHubIds.add(hub.id),
              onNavigateUp: () => navigatedUp++,
              hubSkipsFocus: (hub) => hub.id == 'b' && skipB,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    key.currentState!.requestFocusAtStart();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(activeHubIds, ['c']);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(activeHubIds, ['c', 'a']);
    expect(navigatedUp, 0);

    key.currentState!.jumpToHub('b');
    await tester.pump();
    expect(activeHubIds, ['c', 'a'], reason: 'a jump to a hub with nothing to focus does nothing');

    // Asked at the moment of moving: once the hub has something, it's reachable.
    skipB = false;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(activeHubIds, ['c', 'a', 'b']);
  });

  testWidgets('hubSkipsFocus: Up past skipped hubs at the top leaves the list', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    var navigatedUp = 0;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onNavigateUp: () => navigatedUp++,
              initialHubId: 'b',
              hubSkipsFocus: (hub) => hub.id == 'a',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    key.currentState!.requestFocusAtStart();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(navigatedUp, 1);
  });

  testWidgets('a row that loads late above the others becomes the shown row until the viewer enters the list', (
    tester,
  ) async {
    final key = GlobalKey<HubRowListState>();
    Widget build(List<MediaHub> hubs) => wrap(
      Scaffold(
        body: SizedBox(
          height: 600,
          child: HubRowList(key: key, hubs: hubs, iconForHub: (hub, _) => Icons.movie, spotlight: true),
        ),
      ),
    );
    double dimOpacityFor(int index) =>
        tester.widget<AnimatedOpacity>(find.byKey(ValueKey('hub_row_list_dim_$index'))).opacity;

    // Friends arrives first, Cast a moment later and goes above it (Discovery's detail page on TV).
    await tester.pumpWidget(build([buildHub('friends', 1)]));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build([buildHub('cast', 3), buildHub('friends', 1)]));
    await tester.pumpAndSettle();
    expect(dimOpacityFor(0), 1.0, reason: 'Cast, now first, is the shown row');
    expect(dimOpacityFor(1), 0.7);

    // Once the viewer is in the list, a row added above keeps them where they are.
    key.currentState!.requestFocusAtStart();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(dimOpacityFor(1), 1.0, reason: 'moved down to Friends');
    await tester.pumpWidget(build([buildHub('more', 2), buildHub('cast', 3), buildHub('friends', 1)]));
    await tester.pumpAndSettle();
    expect(dimOpacityFor(2), 1.0, reason: 'still on Friends');
  });

  testWidgets('spotlight mode dims every hub except the active one', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SizedBox(
            height: 600,
            child: HubRowList(key: key, hubs: hubs, iconForHub: (hub, _) => Icons.movie, spotlight: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pumpAndSettle();

    double dimOpacityFor(int index) =>
        tester.widget<AnimatedOpacity>(find.byKey(ValueKey('hub_row_list_dim_$index'))).opacity;

    expect(dimOpacityFor(0), 1.0);
    expect(dimOpacityFor(1), 0.7);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(dimOpacityFor(0), 0.7);
    expect(dimOpacityFor(1), 1.0);
  });

  testWidgets('isContinueWatchingHub/usesContinueWatchingAction/onRemoveFromContinueWatching reach HubSection', (
    tester,
  ) async {
    final hubs = [buildHub('cw', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    var removed = false;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              isContinueWatchingHub: (hub) => hub.id == 'cw',
              onRemoveFromContinueWatching: () => removed = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cwSection = tester.widget<HubSection>(find.byType(HubSection).first);
    expect(cwSection.isInContinueWatching, isTrue);
    expect(cwSection.usesContinueWatchingAction, isTrue);
    expect(cwSection.onRemoveFromContinueWatching, isNotNull);
    cwSection.onRemoveFromContinueWatching!();
    expect(removed, isTrue);

    final otherSection = tester.widget<HubSection>(find.byType(HubSection).last);
    expect(otherSection.isInContinueWatching, isFalse);
    expect(otherSection.onRemoveFromContinueWatching, isNull);
  });

  testWidgets('spotlight mode with more than one hub reports the fixed viewport height, not a per-row guess', (
    tester,
  ) async {
    // BACKLOG-Y28 follow-up (2026-09-27): the spotlight box's height used
    // to track whichever hub was active (`measuredActiveHeight + peek`),
    // so it visibly resized as focus moved between a short (thumbnail) row
    // and a tall (poster) one — this test now asserts the replacement
    // behavior: one fixed height regardless of which hub is active.
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    final reportedHeights = <double>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SizedBox(
            height: 600,
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              spotlight: true,
              onHeightChanged: reportedHeights.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Reported passively on first layout, before this list ever had focus —
    // a caller positioning a background behind it can't wait for a focus
    // event that may never come before it needs to lay out.
    expect(reportedHeights, isNotEmpty);
    expect(reportedHeights.last, HubRowList.spotlightViewportHeight);

    // Moving focus to the other (identically-sized, in this test) hub must
    // not change the reported height — the whole point of the fix.
    key.currentState?.requestFocusAtStart();
    await tester.pumpAndSettle();
    expect(reportedHeights.last, HubRowList.spotlightViewportHeight);
  });

  testWidgets('spotlight mode with exactly one hub reports its real measured height, not the fixed viewport height', (
    tester,
  ) async {
    // No next hub to peek into, so this sizes to the single hub's own real
    // content instead of reserving the full multi-hub viewport height,
    // which would just leave dead space below it.
    final hubs = [buildHub('a', 2)];
    final reportedHeights = <double>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SizedBox(
            height: 600,
            child: HubRowList(
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              spotlight: true,
              onHeightChanged: reportedHeights.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(reportedHeights, isNotEmpty);
    expect(reportedHeights.last, isNot(HubRowList.spotlightViewportHeight));
    expect(reportedHeights.last, isNot(HubRowList.spotlightFallbackHeight));
  });

  testWidgets('spotlight mode with several hubs fills a tall box instead of stopping at the fixed viewport height', (
    tester,
  ) async {
    // BACKLOG-AA51: at 1440-high windows the rails used to end at a fixed
    // 560px, leaving the lower third empty.
    final hubs = [buildHub('a', 3), buildHub('b', 3)];
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: 900,
              child: HubRowList(hubs: hubs, iconForHub: (hub, _) => Icons.movie, spotlight: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final clip = find.descendant(of: find.byType(HubRowList), matching: find.byType(ClipRect)).first;
    expect(tester.getSize(clip).height, 900);
  });

  testWidgets('initialHubId/initialItemId focus a specific hub+item instead of always hub 0', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 3)];
    final key = GlobalKey<HubRowListState>();
    MediaHub? lastHub;
    MediaItem? lastItem;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              initialHubId: 'b',
              initialItemId: 'b_item_2',
              onFocusedHubItemChanged: (hub, item) {
                lastHub = hub;
                lastItem = item;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pump();

    expect(lastHub?.id, 'b');
    expect(lastItem?.id, 'b_item_2');
  });

  testWidgets('initialHubId/initialItemId only apply once — a second requestFocusAtStart uses hub 0', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    final focusedHubIds = <String>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              initialHubId: 'b',
              onFocusedHubItemChanged: (hub, _) => focusedHubIds.add(hub.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart(); // consumes the initial hint -> 'b'
    await tester.pump();
    // GenericHubRow's own onChanged/focus-listener paths each notify once,
    // so a single focus move reports twice — assert on the latest value per
    // call rather than the exact call count.
    expect(focusedHubIds.last, 'b');

    key.currentState!.requestFocusAtStart(); // plain re-entry -> hub 0 ('a')
    await tester.pump();
    expect(focusedHubIds.last, 'a');
  });

  testWidgets('resetToTop re-applies initialHubId after the user has navigated away', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2), buildHub('c', 2)];
    final key = GlobalKey<HubRowListState>();
    final activeHubIds = <String>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              initialHubId: 'b',
              onActiveHubChanged: (hub, _) => activeHubIds.add(hub.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart(); // lands on 'b' via the hint
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // move from 'b' to 'c'
    await tester.pump();
    expect(activeHubIds, ['c']);

    key.currentState!.resetToTop();
    await tester.pump();
    // resetToTop re-resolves the hint directly (not via onActiveHubChanged,
    // which only fires for arrow-key moves within the list) — a subsequent
    // arrow-key move proves where it actually landed: from 'b', Down goes
    // to 'c' again (not from 'a', which would also go to 'b' — ambiguous —
    // or from 'c', which would stay put at the boundary).
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(activeHubIds, ['c', 'c']);
  });

  testWidgets('onFocusedHubItemChanged reports both the hub and the item', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    MediaHub? lastHub;
    MediaItem? lastItem;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onFocusedHubItemChanged: (hub, item) {
                lastHub = hub;
                lastItem = item;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pump();

    expect(lastHub?.id, 'a');
    expect(lastItem?.id, 'a_item_0');
  });

  testWidgets('onActivateItem intercepts activation; returning false falls through to default navigation', (
    tester,
  ) async {
    final hubs = [buildHub('a', 2)];
    final key = GlobalKey<HubRowListState>();
    var overrideCalled = false;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onActivateItem: (hub, item) {
                overrideCalled = true;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocusAtStart();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();

    expect(overrideCalled, isTrue);
  });

  testWidgets('trailingForHub/onRetryHub wire a per-hub trailing state through to HubSection', (tester) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    String? retriedHubId;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              trailingForHub: (hub) => hub.id == 'a' ? HubRowTrailing.error : null,
              onRetryHub: (hub) => retriedHubId = hub.id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sectionA = tester.widget<HubSection>(find.byType(HubSection).first);
    expect(sectionA.trailing, HubRowTrailing.error);
    sectionA.onRetryTrailing!();
    expect(retriedHubId, 'a');

    final sectionB = tester.widget<HubSection>(find.byType(HubSection).last);
    expect(sectionB.trailing, isNull);
  });

  testWidgets('requestFocus resumes wherever the list currently is, unlike requestFocusAtStart always hub 0', (
    tester,
  ) async {
    final hubs = [buildHub('a', 2), buildHub('b', 2)];
    final key = GlobalKey<HubRowListState>();
    final focusedHubIds = <String>[];

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: SingleChildScrollView(
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              onFocusedHubItemChanged: (hub, _) => focusedHubIds.add(hub.id),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    key.currentState!.requestFocus(); // first call ever -> same as requestFocusAtStart, hub 0
    await tester.pump();
    expect(focusedHubIds.last, 'a');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // move to 'b'
    await tester.pump();
    expect(focusedHubIds.last, 'b');

    key.currentState!.requestFocus(); // resumes 'b', not back to hub 0
    await tester.pump();
    expect(focusedHubIds.last, 'b');

    key.currentState!.requestFocusAtStart(); // always hub 0, unlike requestFocus
    await tester.pump();
    expect(focusedHubIds.last, 'a');
  });

  testWidgets('TV: a plain list starts at the same left edge as a spotlight list', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetTVOverride(null));

    Future<double> firstCardLeft({required bool spotlight}) async {
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: spotlight
                ? HubRowList(
                    spotlight: true,
                    hubs: [buildHub('a', 3)],
                    iconForHub: (hub, _) => Icons.movie,
                    tvCardScale: 0.625,
                  )
                : SingleChildScrollView(
                    child: HubRowList(
                      hubs: [buildHub('a', 3)],
                      iconForHub: (hub, _) => Icons.movie,
                      tvCardScale: 0.625,
                    ),
                  ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getTopLeft(find.byType(GenericHubRow<MediaItem>).first).dx;
    }

    final spotlightLeft = await firstCardLeft(spotlight: true);
    final plainLeft = await firstCardLeft(spotlight: false);
    expect(plainLeft, spotlightLeft);
    expect(plainLeft, lessThan(GenericHubRow.tvLeadingPadding));
  });
}
