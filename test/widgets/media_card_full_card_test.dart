import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/focus_ring.dart';
import 'package:scrunchee/focus/focus_glow_overlay.dart';
import 'package:scrunchee/focus/focus_theme.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/layout_constants.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/widgets/discovery_media_card.dart';
import 'package:scrunchee/widgets/focusable_media_card.dart';
import 'package:scrunchee/widgets/media_card.dart';
import 'package:scrunchee/widgets/media_grid_delegate.dart';
import 'package:scrunchee/services/seasonal/seasons.dart';
import 'package:scrunchee/widgets/seasonal/seasonal_effects.dart';
import 'package:scrunchee/widgets/watched_indicator.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });

  test('full bleed grid delegates use image aspect ratios', () {
    expect(MediaGridDelegate.aspectRatioFor(fullBleedImage: true), GridLayoutConstants.fullCardPosterAspectRatio);
    expect(
      MediaGridDelegate.aspectRatioFor(useWideAspectRatio: true, fullBleedImage: true),
      GridLayoutConstants.episodeThumbnailAspectRatio,
    );
    expect(MediaGridDelegate.aspectRatioFor(useWideAspectRatio: true), GridLayoutConstants.episodeGridCellAspectRatio);
  });

  testWidgets('full bleed grid delegates use scaled gutters', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 720);
    addTearDown(() {
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
    });

    late SliverGridDelegateWithMaxCrossAxisExtent delegate;
    await tester.pumpWidget(
      _TestApp(
        child: Builder(
          builder: (context) {
            delegate = MediaGridDelegate.createDelegate(
              context: context,
              density: LibraryDensity.defaultValue,
              fullBleedImage: true,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(delegate.crossAxisSpacing, greaterThan(0));
    expect(delegate.mainAxisSpacing, delegate.crossAxisSpacing);
    expect(delegate.crossAxisSpacing, GridLayoutConstants.fullCardGridSpacingForScale(0.85));
  });

  testWidgets('full bleed grid media cards hide text when constrained by a grid cell', (tester) async {
    final item = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Hidden Movie',
      year: 2024,
    );

    await tester.pumpWidget(
      _TestApp(
        child: SizedBox(
          width: 200,
          height: 300,
          child: MediaCard(item: item, forceGridMode: true, fullBleedImage: true, isOffline: true),
        ),
      ),
    );

    expect(find.text('Hidden Movie'), findsNothing);
    expect(find.text('2024'), findsNothing);
    expect(tester.getSize(find.byType(InkWell)), const Size(200, 300));
  });

  testWidgets('standard grid media cards still show text', (tester) async {
    final item = MediaItem(id: 'movie_1', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Visible Movie');

    await tester.pumpWidget(
      _TestApp(
        child: SizedBox(width: 200, height: 330, child: MediaCard(item: item, forceGridMode: true, isOffline: true)),
      ),
    );

    expect(find.text('Visible Movie'), findsOneWidget);
  });

  // Feature 40: My/Server Requests moved onto the shared library grid, so
  // MediaCard now carries Discovery's request-status corner badge.
  testWidgets('Discovery stand-in items show their request-status badge', (tester) async {
    MediaItem standIn(RequestStatus status) => DiscoverMediaItem(
      tmdbId: 1,
      title: 'Requested Movie',
      mediaType: DiscoverMediaKind.movie,
      requestStatus: status,
    ).toMediaItem();

    await tester.pumpWidget(
      _TestApp(
        child: SizedBox(
          width: 200,
          height: 330,
          child: MediaCard(item: standIn(RequestStatus.pending), forceGridMode: true, isOffline: true),
        ),
      ),
    );
    Finder badgeIcon() => find.descendant(of: find.byType(DiscoveryStatusBadge), matching: find.byType(AppIcon));
    expect(badgeIcon(), findsOneWidget);

    // UI-04: "not requested" and Seerr's "unknown" draw no badge (no library match known here).
    for (final status in [RequestStatus.notRequested, RequestStatus.unknown]) {
      await tester.pumpWidget(
        _TestApp(
          child: SizedBox(
            width: 200,
            height: 330,
            child: MediaCard(item: standIn(status), forceGridMode: true, isOffline: true),
          ),
        ),
      );
      expect(badgeIcon(), findsNothing, reason: '$status');
    }
  });

  // UI-02: the seasonal snow/cobweb is drawn under the badges, not over them.
  testWidgets('the seasonal decoration sits under the poster badges', (tester) async {
    final item = MediaItem(
      id: 'movie_1',
      backend: MediaBackend.plex,
      kind: MediaKind.movie,
      title: 'Watched Movie',
      viewCount: 1,
    );
    for (final fullBleed in [true, false]) {
      await tester.pumpWidget(
        _TestApp(
          child: SeasonalEffectScope(
            season: Season.christmas,
            child: SizedBox(
              width: 200,
              height: 330,
              child: MediaCard(item: item, forceGridMode: true, fullBleedImage: fullBleed, isOffline: true),
            ),
          ),
        ),
      );
      final stack = tester.widget<Stack>(
        find.ancestor(of: find.byType(SeasonalCardDecoration), matching: find.byType(Stack)).first,
      );
      final order = stack.children.map((w) => w.runtimeType).toList();
      expect(order, contains(WatchedIndicator), reason: 'fullBleed=$fullBleed');
      expect(
        order.indexOf(SeasonalCardDecoration),
        lessThan(order.indexOf(WatchedIndicator)),
        reason: 'fullBleed=$fullBleed',
      );
    }
  });

  testWidgets('full bleed flag does not hide list media card text', (tester) async {
    final item = MediaItem(id: 'movie_1', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'List Movie');

    await tester.pumpWidget(
      _TestApp(
        child: SizedBox(
          width: 420,
          height: 160,
          child: MediaCard(item: item, forceListMode: true, fullBleedImage: true, isOffline: true),
        ),
      ),
    );

    expect(find.text('List Movie'), findsOneWidget);
  });

  testWidgets('imageScale shrinks the list-mode poster proportionally (BACKLOG-X1 follow-up)', (tester) async {
    // search_screen.dart is the first (and so far only) caller of this -
    // real-device feedback that the normal density-driven list poster size
    // reads too large once search results are a page of their own.
    final item = MediaItem(id: 'movie_1', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Scaled Movie');

    SizedBox findPosterBox() =>
        tester.widget<SizedBox>(find.byWidgetPredicate((w) => w is SizedBox && w.width != null && w.child is Stack));

    await tester.pumpWidget(
      _TestApp(
        child: SizedBox(width: 420, height: 160, child: MediaCard(item: item, forceListMode: true, isOffline: true)),
      ),
    );
    final fullWidth = findPosterBox().width!;
    final fullHeight = findPosterBox().height!;

    await tester.pumpWidget(
      _TestApp(
        child: SizedBox(
          width: 420,
          height: 160,
          child: MediaCard(item: item, forceListMode: true, isOffline: true, imageScale: 0.7),
        ),
      ),
    );
    final scaledWidth = findPosterBox().width!;
    final scaledHeight = findPosterBox().height!;

    expect(scaledWidth, closeTo(fullWidth * 0.7, 0.01));
    expect(scaledHeight, closeTo(fullHeight * 0.7, 0.01));
    // Text/list layout otherwise unaffected - only the poster shrinks.
    expect(find.text('Scaled Movie'), findsOneWidget);
  });

  testWidgets('a list card says which library after the year, at the same height (UI-20)', (tester) async {
    MediaItem movie() => MediaItem(
      id: 'm1',
      backend: MediaBackend.jellyfin,
      kind: MediaKind.movie,
      title: 'Dune',
      year: 2024,
      durationMs: 7200000,
    );
    Future<Size> pumpCard(String? libraryName) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: monoTheme(dark: true),
          home: Scaffold(
            body: ListView(
              children: [
                MediaCard(
                  item: movie(),
                  forceListMode: true,
                  imageScale: 0.7,
                  showSummary: false,
                  libraryName: libraryName,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.getSize(find.byType(MediaCard));
    }

    final without = await pumpCard(null);
    expect(find.textContaining('Movies 4K'), findsNothing);
    final named = await pumpCard('Movies 4K');

    expect(find.textContaining('2024 • Movies 4K • '), findsOneWidget);
    expect(named, without);
  });

  testWidgets('full bleed focusable media card lifts the glow into an overlay above siblings', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final focusNode = FocusNode(debugLabel: 'full_bleed_card');
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(_fullCardHarness(focusNode: focusNode, fullBleed: true));

    // Unfocused: the overlay glow (and its leader) is not mounted.
    expect(find.byType(CompositedTransformTarget), findsNothing);
    expect(find.byType(CompositedTransformFollower), findsNothing);

    focusNode.requestFocus();
    await tester.pump(); // focus change mounts the overlay portal + leader
    await tester.pump(); // leaderSize resolves, glow fades in
    await tester.pump(const Duration(milliseconds: 200));

    // The glow now follows the card from the overlay, so it paints above siblings.
    expect(find.byType(FocusGlowOverlay), findsOneWidget);
    expect(find.byType(CompositedTransformTarget), findsOneWidget);
    expect(find.byType(CompositedTransformFollower), findsOneWidget);
    expect(
      find.descendant(of: find.byType(CompositedTransformFollower), matching: find.byType(CustomPaint)),
      findsOneWidget,
    );

    // The crisp focus border stays in-card as a foreground decoration; the glow
    // is no longer in the background decoration.
    final borderContainer = tester.widget<AnimatedContainer>(
      find.descendant(of: find.byType(FocusGlowOverlay), matching: find.byType(AnimatedContainer)).first,
    );
    expect(borderContainer.decoration, isNull);
    // Feature 75: the focus ring sits flush on the card's edge (no gap; TV feedback 2026-11-07),
    // fully shown while focused.
    final ring = borderContainer.foregroundDecoration as FocusRingDecoration;
    expect(ring.gap, 0);
    expect(ring.visible, 1);

    // The glow itself is two shadows.
    expect(FocusTheme.focusGlowShadows(const Color(0xFFFFFFFF)), hasLength(2));
  });

  testWidgets('non full bleed card also uses the overlay glow (glow is unconditional, #29 follow-up)', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(_fullCardHarness(focusNode: focusNode, fullBleed: false));
    focusNode.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(FocusGlowOverlay), findsOneWidget);
    expect(find.byType(CompositedTransformFollower), findsOneWidget);
  });

  testWidgets('overlay glow fades out and unmounts when focus is lost', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(_fullCardHarness(focusNode: focusNode, fullBleed: true));
    focusNode.requestFocus();
    await tester.pump();
    await tester.pump();
    expect(find.byType(CompositedTransformFollower), findsOneWidget);

    focusNode.unfocus();
    await tester.pump(); // begin fade-out
    await tester.pump(const Duration(milliseconds: 300)); // fade completes -> hide
    await tester.pump(); // rebuild drops the gated-out leader/portal
    expect(find.byType(CompositedTransformFollower), findsNothing);
  });

  testWidgets('touch mode shows no overlay glow on a full bleed card', (tester) async {
    TvDetectionService.debugSetTVOverride(false); // pointer mode
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(_fullCardHarness(focusNode: focusNode, fullBleed: true));
    focusNode.requestFocus();
    await tester.pump();
    await tester.pump();

    expect(find.byType(CompositedTransformFollower), findsNothing);
  });
}

Widget _fullCardHarness({required FocusNode focusNode, required bool fullBleed}) {
  final item = MediaItem(id: 'movie_1', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'Focused Movie');
  return InputModeTracker(
    child: _TestApp(
      child: SizedBox(
        width: 200,
        height: 300,
        child: FocusableMediaCard(
          item: item,
          forceGridMode: true,
          fullBleedImage: fullBleed,
          focusNode: focusNode,
          isOffline: true,
        ),
      ),
    ),
  );
}

class _TestApp extends StatelessWidget {
  final Widget child;

  const _TestApp({required this.child});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: monoTheme(dark: true),
      home: Scaffold(body: Center(child: child)),
    );
  }
}
