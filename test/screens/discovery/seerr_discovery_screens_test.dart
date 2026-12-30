import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/seerr_curated_catalog.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/media/studio_or_network.dart';
import 'package:scrunchee/navigation/discovery_section.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/providers/scrob_profile_provider.dart';
import 'package:scrunchee/providers/scrob_recommendations_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/providers/trakt_comments_provider.dart';
import 'package:scrunchee/providers/trakt_recommendations_provider.dart';
import 'package:scrunchee/screens/discovery/discover_kind_screen.dart';
import 'package:scrunchee/screens/discovery/discovery_screen.dart';
import 'package:scrunchee/screens/discovery/my_requests_screen.dart';
import 'package:scrunchee/screens/discovery/request_detail_screen.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/app_menu.dart';
import 'package:scrunchee/widgets/focusable_tab_chip.dart';

import '../../test_helpers/prefs.dart';

/// An unconfigured `SeerrProvider` (no base connection registered) is
/// enough to smoke-test these screens without a real server — every new
/// SeerrClient passthrough method already returns null/empty when
/// `_client` is null (see seerr_provider.dart), which is exactly this
/// state, so the screens should render their empty states without
/// crashing rather than needing a live/mocked HTTP round trip.
SeerrProvider _buildTestSeerrProvider() {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  return SeerrProvider(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));
}

/// A provider with something in every Discover Movies/TV row (Feature 44 /
/// AA21: both layouts must show the same rows).
class _FullSeerr extends SeerrProvider {
  _FullSeerr(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  static const _movie = DiscoverMediaItem(tmdbId: 1, title: 'A movie', mediaType: DiscoverMediaKind.movie);

  @override
  List<DiscoverMediaItem> get trendingMovies => const [_movie];
  @override
  List<DiscoverMediaItem> get discoverMovies => const [
    DiscoverMediaItem(tmdbId: 2, title: 'Another', mediaType: DiscoverMediaKind.movie),
  ];

  @override
  Future<(List<SeerrGenreTile>, Map<int, SeerrCompanyPage>)> fetchDiscoverCatalog(
    DiscoverMediaKind kind,
    List<SeerrCatalogEntry> catalog,
  ) async => (
    const [SeerrGenreTile(id: 28, name: 'Action')],
    {
      catalog.first.id: SeerrCompanyPage(
        company: SeerrCompany(id: catalog.first.id, name: catalog.first.fallbackName),
        items: const [],
      ),
    },
  );

  @override
  Future<List<StudioOrNetwork>> fetchWatchProviders(DiscoverMediaKind kind) async => const [
    StudioOrNetwork(name: 'Netflix', tmdbCompanyId: 8),
  ];
}

/// UI-04: Discovery's Trending has Klaus, which the library has but Seerr calls "unknown".
class _OwnedKlausSeerr extends _FullSeerr {
  _OwnedKlausSeerr(super.db) {
    libraryIndex = ({required isShow}) async => isShow ? const <int>{} : const {508965};
  }

  @override
  List<DiscoverMediaItem> get trendingMovies => const [
    DiscoverMediaItem(
      tmdbId: 508965,
      title: 'Klaus',
      mediaType: DiscoverMediaKind.movie,
      requestStatus: RequestStatus.unknown,
    ),
    DiscoverMediaItem(tmdbId: 3, title: 'To request', mediaType: DiscoverMediaKind.movie),
  ];
}

/// UI-15: one request waiting for approval, one downloading.
class _RequestsSeerr extends SeerrProvider {
  _RequestsSeerr(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  @override
  List<SeerrRequest> get myRequests => [
    SeerrRequest(
      id: 1,
      media: const DiscoverMediaItem(tmdbId: 11, title: 'Waiting film', mediaType: DiscoverMediaKind.movie),
      status: RequestStatus.pending,
      approvalStatus: RequestApprovalStatus.pending,
      requestedAt: DateTime.utc(2026, 12),
    ),
    SeerrRequest(
      id: 2,
      media: const DiscoverMediaItem(tmdbId: 12, title: 'Downloading film', mediaType: DiscoverMediaKind.movie),
      status: RequestStatus.processing,
      approvalStatus: RequestApprovalStatus.approved,
      requestedAt: DateTime.utc(2026, 12),
      progress: 0.4,
    ),
  ];
}

/// UI-31: Seerr couldn't be reached, so there is nothing in any row.
class _FailedSeerr extends SeerrProvider {
  _FailedSeerr(AppDatabase db)
    : super(registry: RequestServiceRegistry(db), profileRegistry: ProfileRequestServiceRegistry(db));

  int retries = 0;

  @override
  String? get errorMessage => 'Failed to load Seerr content';

  @override
  Future<void> retry() async => retries++;
}

/// No servers registered — `DiscoverWatchedCache.isWatched` always returns
/// null (never hides anything), same safe default as a real Plex-only/
/// offline server.
DiscoverWatchedCache _buildTestWatchedCache() {
  final manager = MultiServerManager();
  return DiscoverWatchedCache(MultiServerProvider(manager, DataAggregationService(manager)));
}

/// For screens that still own their own `Scaffold` (`RequestDetailScreen`,
/// `SeerrDiscoveryScreen`). [platform] defaults to null, which leaves
/// `ThemeData`'s own platform (`defaultTargetPlatform`, android under
/// `flutter_test`) in place — i.e. `shouldUseSideNavigation` is false
/// unless a desktop platform (e.g. `TargetPlatform.linux`) is passed
/// explicitly. Pass `TargetPlatform.android` to be explicit about the
/// mobile layout instead of relying on that default.
Widget _wrap(Widget child, SeerrProvider seerr, {TargetPlatform? platform}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
      ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
      ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
      ChangeNotifierProvider<TraktCommentsProvider>.value(value: TraktCommentsProvider()),
      ChangeNotifierProvider<ScrobProfileProvider>.value(value: ScrobProfileProvider()),
      ChangeNotifierProvider<DiscoverWatchedCache>.value(value: _buildTestWatchedCache()),
    ],
    child: MaterialApp(
      theme: monoTheme(dark: true).copyWith(platform: platform),
      home: child,
    ),
  );
}

/// For sliver-only content (`DiscoverKindScreen`, `MyRequestsScreen`) —
/// these no longer own a `Scaffold`/`CustomScrollView` themselves (see
/// their doc comments: `SeerrDiscoveryScreen` supplies that in the real
/// app), so tests must supply one directly.
Widget _wrapSliver(Widget sliver, SeerrProvider seerr) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SeerrProvider>.value(value: seerr),
      ChangeNotifierProvider<TraktRecommendationsProvider>.value(value: TraktRecommendationsProvider()),
      ChangeNotifierProvider<ScrobRecommendationsProvider>.value(value: ScrobRecommendationsProvider()),
      ChangeNotifierProvider<TraktCommentsProvider>.value(value: TraktCommentsProvider()),
      ChangeNotifierProvider<DiscoverWatchedCache>.value(value: _buildTestWatchedCache()),
    ],
    child: MaterialApp(
      theme: monoTheme(dark: true),
      home: Scaffold(body: CustomScrollView(slivers: [sliver])),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('RequestDetailScreen', () {
    testWidgets('renders the lightweight item fields and a Request button when not requested', (tester) async {
      final seerr = _buildTestSeerrProvider();
      const item = DiscoverMediaItem(
        tmdbId: 1339713,
        title: 'Obsession',
        mediaType: DiscoverMediaKind.movie,
        overview: 'A movie about obsession.',
        year: 2026,
      );

      await tester.pumpWidget(_wrap(const RequestDetailScreen(item: item), seerr));
      await tester.pumpAndSettle();

      expect(find.text('Obsession'), findsWidgets);
      expect(find.text('A movie about obsession.'), findsOneWidget);
      // BACKLOG-U1 follow-up: the Request button is icon-only now (matches
      // the native library detail screen's own action-row convention) —
      // its label survives as the IconButton's tooltip, not on-screen text.
      expect(find.byTooltip(t.seerr.request), findsOneWidget);
    });
  });

  group('MyRequestsScreen', () {
    testWidgets('shows the empty state when there are no requests', (tester) async {
      final seerr = _buildTestSeerrProvider();

      await tester.pumpWidget(_wrapSliver(const MyRequestsScreen(), seerr));
      await tester.pumpAndSettle();

      expect(find.text(t.seerr.noRequestsYet), findsOneWidget);
    });

    // UI-15: a line under each poster says where the request has got to.
    testWidgets('each request says where it has got to under its poster', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final seerr = _RequestsSeerr(db);
      await tester.pumpWidget(_wrapSliver(const MyRequestsScreen(), seerr));
      await tester.pumpAndSettle();

      expect(find.text(t.seerr.captionWaitingForApproval, skipOffstage: false), findsOneWidget);
      expect(find.text(t.seerr.captionDownloadingPercent(percent: 40), skipOffstage: false), findsOneWidget);
    });

    test('the line: waiting, approved, downloading, or who asked on Server Requests', () {
      SeerrRequest request({
        RequestStatus status = RequestStatus.pending,
        RequestApprovalStatus approval = RequestApprovalStatus.approved,
        double? progress,
        String? by,
      }) => SeerrRequest(
        id: 1,
        media: const DiscoverMediaItem(tmdbId: 1, title: 'Film', mediaType: DiscoverMediaKind.movie),
        status: status,
        approvalStatus: approval,
        requestedAt: DateTime.utc(2026, 12),
        progress: progress,
        requestedByName: by,
      );

      expect(
        requestCaption(request(approval: RequestApprovalStatus.pending), showRequester: false),
        t.seerr.captionWaitingForApproval,
      );
      expect(requestCaption(request(status: RequestStatus.approved), showRequester: false), t.seerr.captionApproved);
      expect(
        requestCaption(request(status: RequestStatus.processing), showRequester: false),
        t.seerr.captionDownloading,
      );
      expect(
        requestCaption(request(status: RequestStatus.processing, by: 'Profile 2'), showRequester: true),
        t.seerr.captionRequestedBy(name: 'Profile 2'),
      );
      expect(
        requestCaption(request(status: RequestStatus.approved, by: ' '), showRequester: true),
        t.seerr.captionApproved,
      );
    });
  });

  group('DiscoverKindScreen', () {
    testWidgets('movie variant renders without crashing when Seerr is unconfigured', (tester) async {
      final seerr = _buildTestSeerrProvider();

      await tester.pumpWidget(_wrapSliver(const DiscoverKindScreen(kind: DiscoverMediaKind.movie), seerr));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    // Feature 44 / BACKLOG-AA21 (Y40): the rows come from one list, so TV
    // can't miss one the phone has (AA2's Streaming Platforms row did).
    testWidgets('TV shows exactly the rows phone/desktop shows', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final seerr = _FullSeerr(db);
      await tester.pumpWidget(_wrapSliver(const DiscoverKindScreen(kind: DiscoverMediaKind.movie), seerr));
      await tester.pumpAndSettle();
      final phoneRows = tester.state<DiscoverKindScreenState>(find.byType(DiscoverKindScreen)).lastBuiltRowIds;
      expect(phoneRows, [
        'trending',
        'popular',
        'discover-kind-tv-genre',
        'discover-kind-tv-studio',
        'discover-kind-tv-platform',
      ]);

      TvDetectionService.debugSetTVOverride(true);
      addTearDown(() => TvDetectionService.debugSetTVOverride(null));
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1920, 1080);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _wrap(const DiscoverKindScreen(key: ValueKey('tv'), kind: DiscoverMediaKind.movie), seerr),
      );
      await tester.pumpAndSettle();
      expect(tester.state<DiscoverKindScreenState>(find.byType(DiscoverKindScreen)).lastBuiltRowIds, phoneRows);
    });

    // UI-04 (revised): a title the library has is hidden from a Discovery row even when Seerr
    // still calls it "unknown"; the index is in before the first rows are built.
    testWidgets('an owned title Seerr calls unknown is left out of a Discovery row', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final seerr = _OwnedKlausSeerr(db);
      await seerr.loadLibraryIndex();
      await tester.pumpWidget(_wrapSliver(const DiscoverKindScreen(kind: DiscoverMediaKind.movie), seerr));
      await tester.pumpAndSettle();
      expect(find.text('To request', skipOffstage: false), findsWidgets);
      expect(find.text('Klaus', skipOffstage: false), findsNothing);
    });

    testWidgets('Seerr unreachable: an empty Trending row with a retry card, on phone and TV (UI-31)', (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final seerr = _FailedSeerr(db);
      await tester.pumpWidget(_wrapSliver(const DiscoverKindScreen(kind: DiscoverMediaKind.movie), seerr));
      await tester.pumpAndSettle();
      expect(tester.state<DiscoverKindScreenState>(find.byType(DiscoverKindScreen)).lastBuiltRowIds, ['trending']);
      await tester.tap(find.text(t.common.retry));
      await tester.pumpAndSettle();
      expect(seerr.retries, 1);

      TvDetectionService.debugSetTVOverride(true);
      addTearDown(() => TvDetectionService.debugSetTVOverride(null));
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1920, 1080);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _wrap(const DiscoverKindScreen(key: ValueKey('tv'), kind: DiscoverMediaKind.movie), seerr),
      );
      await tester.pumpAndSettle();
      expect(find.text(t.common.retry), findsOneWidget);
    });

    testWidgets('tv variant renders without crashing when Seerr is unconfigured', (tester) async {
      final seerr = _buildTestSeerrProvider();

      await tester.pumpWidget(_wrapSliver(const DiscoverKindScreen(kind: DiscoverMediaKind.tv), seerr));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('SeerrDiscoveryScreen', () {
    testWidgets('defaults to the Movies section and shows its title', (tester) async {
      final seerr = _buildTestSeerrProvider();

      await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr));
      await tester.pumpAndSettle();

      expect(find.text(t.seerr.discoverMovies), findsWidgets);
    });

    testWidgets(
      'mobile shows a dropdown title (BACKLOG-Y13, mirrors LibrariesScreen) and switches section via the menu',
      (tester) async {
        final seerr = _buildTestSeerrProvider();
        await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr, platform: TargetPlatform.android));
        await tester.pumpAndSettle();

        // No chip row on mobile — the section switcher is the dropdown title only.
        expect(find.byType(FocusableTabChip), findsNothing);
        expect(find.byType(AppMenuButton<DiscoverySection>), findsOneWidget);

        await tester.tap(find.byType(AppMenuButton<DiscoverySection>));
        await tester.pumpAndSettle();

        expect(find.widgetWithText(AppMenuItemTile<DiscoverySection>, t.seerr.myRequests), findsOneWidget);
        await tester.tap(find.widgetWithText(AppMenuItemTile<DiscoverySection>, t.seerr.myRequests));
        await tester.pumpAndSettle();

        expect(find.text(t.seerr.noRequestsYet), findsOneWidget);
      },
    );

    testWidgets('Friends moved to the Social tab: no Friends entry in the Discovery menu (Feature 55)', (tester) async {
      final seerr = _buildTestSeerrProvider();
      await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr, platform: TargetPlatform.android));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppMenuButton<DiscoverySection>));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppMenuItemTile<DiscoverySection>, t.seerr.discoverMovies), findsOneWidget);
      expect(find.widgetWithText(AppMenuItemTile<DiscoverySection>, t.seerr.friends), findsNothing);
    });

    testWidgets('desktop/TV shows tab chips, not the mobile dropdown (BACKLOG-Y13)', (tester) async {
      final seerr = _buildTestSeerrProvider();
      await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr, platform: TargetPlatform.linux));
      await tester.pumpAndSettle();

      expect(find.byType(AppMenuButton<DiscoverySection>), findsNothing);
      expect(find.widgetWithText(FocusableTabChip, t.seerr.discoverMovies), findsOneWidget);
      expect(find.widgetWithText(FocusableTabChip, t.seerr.discoverTv), findsOneWidget);
      expect(find.widgetWithText(FocusableTabChip, t.seerr.myRequests), findsOneWidget);

      await tester.tap(find.widgetWithText(FocusableTabChip, t.seerr.myRequests));
      await tester.pumpAndSettle();

      expect(find.text(t.seerr.noRequestsYet), findsOneWidget);
    });

    testWidgets('desktop/TV has the refresh icon, mobile relies on pull-to-refresh (AA33)', (tester) async {
      final seerr = _buildTestSeerrProvider();
      await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr, platform: TargetPlatform.linux));
      await tester.pumpAndSettle();
      expect(find.byTooltip(t.common.refresh), findsOneWidget);
      expect(find.widgetWithText(FocusableTabChip, t.common.refresh), findsNothing);

      await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr, platform: TargetPlatform.android));
      await tester.pumpAndSettle();
      expect(find.byTooltip(t.common.refresh), findsNothing);
      expect(find.byType(RefreshIndicator), findsOneWidget);
    });

    testWidgets('switching Movies <-> TV remounts DiscoverKindScreen instead of reusing stale state', (tester) async {
      // Regression test: without an explicit key differentiating the two
      // kinds, Flutter patches the *same* DiscoverKindScreen element via
      // didUpdateWidget on a section switch instead of remounting it, so
      // its cached _genres/_companyPages stay whatever was fetched for the
      // *previous* kind — exactly the bug reported (Discover TV's Networks
      // row rendered empty because its stale-from-Movies _companyPages
      // keys didn't match the TV catalog's network ids).
      final seerr = _buildTestSeerrProvider();
      // Desktop/chip platform — the regression being guarded (stale
      // _genres/_companyPages on remount) is in the GlobalKey/element
      // identity, not the section-switcher widget, so either selector UI
      // exercises it equally; chips are simpler to drive here.
      await tester.pumpWidget(_wrap(const SeerrDiscoveryScreen(), seerr, platform: TargetPlatform.linux));
      await tester.pumpAndSettle();

      // skipOffstage: false — CustomScrollView slivers are commonly
      // reported "offstage" under the test binding's default viewport,
      // which is unrelated to whether they're actually mounted/live.
      // DiscoverKindScreen is now keyed per-section by a stable GlobalKey
      // (so DiscoverKindScreenState.focusFirst() can be called from the
      // parent), not by kind — so identify the mounted instance by its
      // `kind` field instead of by key.
      expect(_findDiscoverKindScreen(DiscoverMediaKind.movie), findsOneWidget);
      expect(_findDiscoverKindScreen(DiscoverMediaKind.tv), findsNothing);

      await tester.tap(find.widgetWithText(FocusableTabChip, t.seerr.discoverTv));
      await tester.pumpAndSettle();

      expect(_findDiscoverKindScreen(DiscoverMediaKind.tv), findsOneWidget);
      expect(_findDiscoverKindScreen(DiscoverMediaKind.movie), findsNothing);
    });
  });
}

Finder _findDiscoverKindScreen(DiscoverMediaKind kind) {
  return find.byWidgetPredicate((widget) => widget is DiscoverKindScreen && widget.kind == kind, skipOffstage: false);
}
