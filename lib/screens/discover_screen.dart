import 'dart:async';
import '../navigation/profile_navigation_scope.dart';
import '../media/ids.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard, LogicalKeyboardKey;
import 'package:scrunchee/widgets/app_icon.dart';
import '../widgets/tv_clock.dart';
import '../widgets/server_activities_button.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import '../focus/focusable_action_bar.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/key_event_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';

import '../services/image_cache_service.dart';
import '../media/media_item.dart';
import '../media/media_item_types.dart';
import '../media/media_server_client.dart';
import '../media/media_hub.dart';
import '../utils/grid_size_calculator.dart';
import '../utils/media_image_helper.dart';
import '../utils/content_utils.dart';
import '../widgets/optimized_media_image.dart' show blurArtwork;
import '../widgets/overlay_sheet.dart';
import '../widgets/rasterized_gradient.dart';
import '../media/discover_media_item.dart';
import '../providers/discover_provider.dart';
import '../providers/discover_watched_cache.dart';
import '../providers/multi_server_provider.dart';
import '../providers/scrob_recommendations_provider.dart';
import '../providers/seerr_provider.dart';
import '../providers/trakt_recommendations_provider.dart';
import '../providers/watch_state_store.dart';
import '../widgets/generic_hub_row.dart';
import '../widgets/seasonal/seasonal_effects.dart';
import 'category_browse_screen.dart';
import 'discovery/request_detail_screen.dart';
import '../widgets/app_menu.dart';
import '../widgets/clickable_cursor.dart';
import '../widgets/loading_indicator_box.dart';
import '../widgets/profile_switching_overlay.dart';
import '../profiles/profile_management.dart';
import 'profile/profile_detail_screen.dart';
import 'profile/profile_switch_screen.dart';
import 'profile/profile_teardown.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/profile.dart';
import '../profiles/profile_activation.dart';
import '../profiles/profile_avatar.dart';
import '../providers/notifications_provider.dart';
import 'notifications_screen.dart';
import '../services/home_row_order.dart';
import '../services/seasonal/seasonal_content_provider.dart';
import '../services/seasonal/season_labels.dart';
import '../services/seasonal/seasons.dart';
import '../services/settings_service.dart';
import '../services/companion_remote/companion_remote_visibility.dart';
import '../widgets/pull_to_refresh.dart';
import '../widgets/settings_builder.dart';
import '../widgets/fitting_title_text.dart';
import '../widgets/hub_row_list.dart';
import '../widgets/sidebar_bleed.dart';
import '../widgets/tv_spotlight_background.dart';
import '../mixins/refreshable.dart';
import '../mixins/tab_visibility_aware.dart';
import '../i18n/strings.g.dart';
import '../utils/app_logger.dart';
import '../utils/debouncer.dart';
import '../utils/dialogs.dart';
import '../utils/formatters.dart';
import '../utils/hub_icon_matcher.dart';
import '../utils/media_navigation_helper.dart';
import '../utils/provider_extensions.dart';
import '../utils/video_player_navigation.dart';
import '../utils/layout_constants.dart';
import '../utils/platform_detector.dart';
import '../theme/mono_tokens.dart';
import 'libraries/content_state_builder.dart';
import 'main_screen.dart';
import 'settings/settings_screen.dart';
import '../providers/companion_remote_provider.dart';
import '../widgets/companion_remote/remote_session_dialog.dart';
import 'companion_remote/mobile_remote_screen.dart';
import 'package:scrunchee/widgets/tmdb_image.dart';
import '../navigation/tab_navigator.dart';

part 'discover/parts/hero.dart';
part 'discover/parts/focus_tv.dart';
part 'discover/parts/top_bar.dart';
part 'discover/parts/rows.dart';

/// The desktop Home hero's size factor for a window [height] (see
/// `_heroScale`): 1.0 at 900 px and below, up to 2.0 from 1800 px.
@visibleForTesting
double desktopHeroScale(double height) => (height / 900).clamp(1.0, 2.0);

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen>
    with Refreshable, FullRefreshable, TabVisibilityAware, FocusableTab, WidgetsBindingObserver {
  static const Duration _heroAutoScrollDuration = Duration(seconds: 8);
  static const Duration _indicatorUpdateInterval = Duration(milliseconds: 200);

  /// Data + refresh policy live in [DiscoverProvider]; this state keeps only
  /// UI concerns (hero carousel, focus, spotlight). The proxy getters keep
  /// the build code reading naturally.
  late final DiscoverProvider _discover;
  int _seenLoadGeneration = 0;

  List<MediaItem> get _onDeck => _discover.onDeck;

  /// Feature 48 / BACKLOG-AA31: each active season's "in your library" row
  /// rides along as a hub ahead of the provider's own, so ordering, focus
  /// chaining and the TV rail treat it like any other Home row. Memoized on
  /// both list identities so unchanged rebuilds keep the same instance
  /// (see [_homeHubs]).
  late final SeasonalContentProvider? _seasonal;
  List<MediaHub>? _hubsCache;
  (List<MediaHub>, List<SeasonalTitles>, bool)? _hubsCacheKey;

  /// BACKLOG-Q2 follow-up: scopes the Seerr display prefs below to the
  /// active profile, same as the tagged-row settings.
  String? get _activeProfileId => context.read<ActiveProfileProvider>().activeId;

  /// BACKLOG-U1: the signed-in Plex/Jellyfin profile's own name, used to
  /// personalize the Trakt recommendations row title — deliberately never
  /// Trakt's own username.
  String? get _activeProfileDisplayName => context.read<ActiveProfileProvider>().active?.displayName;

  bool get _hasMoreContinueWatching => _discover.hasMoreContinueWatching;
  bool get _isLoading => _discover.isLoading;
  String? get _errorMessage {
    final raw = _discover.errorMessage;
    return raw == null ? null : t.errors.failedToLoad(context: t.common.home, error: raw);
  }

  bool _switchingProfile = false;
  final PageController _heroController = PageController();
  final ScrollController _scrollController = ScrollController();
  int _currentHeroIndex = 0;
  Timer? _autoScrollTimer;
  Timer? _indicatorTimer;
  final ValueNotifier<double> _indicatorProgress = ValueNotifier(0.0);
  bool _isAutoScrollPaused = false;
  bool _heroFocusPausedAutoScroll = false;
  // ValueNotifier (not setState) so a spotlight swap rebuilds only the
  // TvSpotlightBackground subtree, never the rail/rows.
  final ValueNotifier<MediaItem?> _spotlightItem = ValueNotifier(null);
  // Settle delay so d-pad scrubbing across a row doesn't fetch/decode a
  // full-screen backdrop for every intermediate item.
  final Debouncer _spotlightDebouncer = Debouncer(const Duration(milliseconds: 150));
  bool _isTabVisible = true;

  // Track initial load so we can focus hero when content first appears
  bool _initialLoadComplete = false;
  bool _pendingTvHubRailFocus = false;

  // Home's one row list (Feature 45 step 3): TV's spotlight rail and the
  // phone/desktop rows alike.
  final _homeRowListKey = GlobalKey<HubRowListState>();
  // BACKLOG-Y9 phase 3.3: the rail's real, live-measured spotlight height
  // (see HubRowList.onHeightChanged's own doc) — replaces
  // TvBrowseRailLayout.estimateHeight's guess, same reasoning as phases
  // 3.1/3.2. Defaults to the same pre-measurement fallback HubRowList
  // itself uses, so both sides agree on the guess before the first report.
  double _tvRailHeight = HubRowList.spotlightFallbackHeight;

  // BACKLOG-Y24/Y26 (2026-09-26, real device report): the hero's real,
  // live-measured content height (see TvSpotlightBackground's own
  // onContentHeightChanged doc) — replaces the fixed `heroContentHeight =
  // 230.0` estimate previously used unconditionally, which left dead space
  // below the hero whenever a real title's actual title/metadata/
  // description rendered shorter than that guess. Starts at the same 230
  // estimate so first paint (before any real measurement lands) looks
  // exactly like it did before this change.
  double _tvHeroContentHeight = 230.0;

  // Hero and app bar focus
  late FocusNode _heroFocusNode;
  final _actionBarKey = GlobalKey<FocusableActionBarState>();
  final _serverActivitiesButtonKey = GlobalKey<ServerActivitiesButtonState>();
  final _userMenuKey = GlobalKey<AppMenuButtonState<String>>();

  // Memoized on provider list identity (the provider always replaces _onDeck/
  // _hubs with fresh instances on change, never mutates in place) so unrelated
  // rebuilds hand HubRowList the same hubs list instance, letting its own
  // didUpdateWidget fast path recognize nothing actually changed.
  List<MediaHub>? _homeHubsCache;
  (List<MediaItem>, List<MediaHub>, bool, String, String, String, bool)? _homeHubsCacheKey;

  /// Seerr is set up and on for Home, but its fetch failed with nothing
  /// cached — shown as one Trending row with a retry card.
  bool get _showSeerrError {
    final seerr = context.read<SeerrProvider>();
    return seerr.isConfigured &&
        _showSeerrRowsOnHome(SettingsService.instance) &&
        seerr.errorMessage != null &&
        seerr.trendingMovies.isEmpty &&
        seerr.trendingTv.isEmpty;
  }

  bool get _isSelectKeyPressed {
    return HardwareKeyboard.instance.logicalKeysPressed.any(
      (key) =>
          key == LogicalKeyboardKey.enter ||
          key.keyId == 0x0d ||
          key == LogicalKeyboardKey.numpadEnter ||
          key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.gameButtonA,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _heroFocusNode = FocusNode(debugLabel: 'hero_section');
    _heroFocusNode.addListener(_onHeroFocusChanged);
    _discover = context.read<DiscoverProvider>();
    _seenLoadGeneration = _discover.loadGeneration;
    _discover.addListener(_onDiscoverChanged);
    _seasonal = context.read<SeasonalContentProvider?>();
    _seasonal?.addListener(_onDiscoverChanged);
    _seasonal?.ensureFresh();
    unawaited(_discover.load());
    // After the first frame: the start checks the route (SP-19), which
    // initState can't look up.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startAutoScroll());
  }

  /// Mirror provider changes into this state's UI concerns: rebuild, apply
  /// pending TV-rail focus, and keep the hero carousel index in sync — a
  /// fresh [DiscoverProvider.load] resets it, a background Continue Watching
  /// refresh only clamps it.
  /// Everything the build reads from the provider (list identities — the
  /// provider replaces lists on change — plus the scalar flags). Notifies
  /// that leave this unchanged (e.g. a watch-state-driven Continue Watching
  /// refresh that found nothing new) skip the setState so the whole screen —
  /// TV rail included — is not rebuilt for nothing.
  (List<MediaItem>, List<MediaHub>, bool, bool, bool, String?) get _renderSignature =>
      (_onDeck, _hubs, _hasMoreContinueWatching, _isLoading, _areHubsLoading, _discover.errorMessage);

  (List<MediaItem>, List<MediaHub>, bool, bool, bool, String?)? _seenRenderSignature;

  void _onDiscoverChanged() {
    if (!mounted) return;
    final generation = _discover.loadGeneration;
    final isNewLoad = generation != _seenLoadGeneration;
    _seenLoadGeneration = generation;
    final heroOutOfBounds = _currentHeroIndex >= _heroSlideCount;
    final signature = _renderSignature;
    final renderChanged = isNewLoad || heroOutOfBounds || signature != _seenRenderSignature;
    _seenRenderSignature = signature;

    if (renderChanged) {
      setState(() {
        if (isNewLoad || heroOutOfBounds) {
          _currentHeroIndex = 0;
        }
      });
    }
    _applyPendingTvHubRailFocus();

    if ((isNewLoad || heroOutOfBounds) && _heroController.hasClients && _heroSlideCount > 0) {
      _heroController.jumpToPage(0);
    }
    // Focus hero when fresh content lands, but only if no modal route is on top
    if (isNewLoad && !PlatformDetector.isTV() && _heroSlideCount > 0 && isRouteOnTop(context)) {
      _heroFocusNode.requestFocus();
    }

    // On initial load, focus content so the user doesn't start on the toolbar
    if (!_initialLoadComplete) {
      if (PlatformDetector.isTV() && (_onDeck.isNotEmpty || _hubs.isNotEmpty)) {
        _initialLoadComplete = true;
        _focusTvHubRailWhenReady();
      } else if (!PlatformDetector.isTV() && _heroSlideCount > 0) {
        _initialLoadComplete = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !isRouteOnTop(context)) return;
          if (_heroFocusNode.canRequestFocus) {
            _heroFocusNode.requestFocus();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _discover.removeListener(_onDiscoverChanged);
    _seasonal?.removeListener(_onDiscoverChanged);
    WidgetsBinding.instance.removeObserver(this);
    _autoScrollTimer?.cancel();
    _indicatorTimer?.cancel();
    _spotlightDebouncer.dispose();
    _spotlightItem.dispose();
    _indicatorProgress.dispose();
    _heroController.dispose();
    _scrollController.dispose();
    _heroFocusNode.removeListener(_onHeroFocusChanged);
    _heroFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Restart auto-scroll only if discover tab is visible
      if (_isTabVisible && !_isAutoScrollPaused) _startAutoScroll();
      // Refresh continue watching on mobile only
      // (on desktop, "resumed" fires on every window focus gain)
      if (Platform.isAndroid) {
        unawaited(_discover.refreshContinueWatching());
      }
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      // Stop animations to prevent scroll state corruption while backgrounded
      _autoScrollTimer?.cancel();
      _stopIndicatorProgress();
    }
  }

  @override
  void onTabHidden() {
    _isTabVisible = false;
    _pendingTvHubRailFocus = false;
    _autoScrollTimer?.cancel();
    _stopIndicatorProgress();
  }

  @override
  void onTabShown() {
    _isTabVisible = true;
    // A day rolling over or a seasonal setting changing since last shown.
    _seasonal?.ensureFresh();
    if (!_isAutoScrollPaused) {
      _startAutoScroll();
    }
  }

  @override
  bool get resetsFocusOnReturn => PlatformDetector.isTV();

  @override
  void focusActiveTabIfReady() {
    if (PlatformDetector.isTV()) {
      _focusTvHubRailWhenReady();
      return;
    }
    _focusTopBoundary();
  }

  // Helper method to calculate visible dot range (max 5 dots)
  ({int start, int end}) _getVisibleDotRange() {
    final totalDots = _heroSlideCount;
    if (totalDots <= 5) {
      return (start: 0, end: totalDots - 1);
    }

    // Center the active dot when possible
    final center = _currentHeroIndex;
    final int start = (center - 2).clamp(0, totalDots - 5);
    final int end = start + 4; // 5 dots total (0-4 inclusive)

    return (start: start, end: end);
  }

  // Public method to refresh content (for normal navigation)
  @override
  void refresh() {
    // Only refresh Continue Watching in background, not full screen reload
    unawaited(_discover.refreshContinueWatching());
  }

  // Public method to fully reload all content (for profile switches)
  @override
  void fullRefresh() {
    unawaited(_discover.load());
    unawaited(_seasonal?.refresh());
  }

  @override
  Widget build(BuildContext context) {
    final profileId = _activeProfileId;
    return SettingsBuilder(
      prefs: [
        SettingsService.showServerNameOnHubs,
        SettingsService.showHeroSection,
        profileId == null
            ? SettingsService.showSeerrRowsOnHome
            : SettingsService.showSeerrRowsOnHomeForProfile(profileId),
        SettingsService.hideSpoilers,
        CompanionRemoteVisibility.prefFor(profileId),
        SettingsService.libraryDensity,
        SettingsService.episodePosterMode,
        // BACKLOG-D20: without these, HomeRowOrderScreen's reorder/hide
        // writes never trigger a rebuild here — navigating back from
        // Settings doesn't itself rebuild this already-mounted screen.
        profileId == null ? SettingsService.homeRowOrder : SettingsService.homeRowOrderForProfile(profileId),
        profileId == null ? SettingsService.homeHiddenRows : SettingsService.homeHiddenRowsForProfile(profileId),
        seasonalRowsPref(profileId),
        seasonalRequestRowsPref(profileId),
        seasonalEffectsPref(profileId),
      ],
      builder: (context) {
        // Seasonal rows switched on in Settings: fetch now (cheap no-op
        // otherwise).
        _seasonal?.ensureFresh();
        return SeasonalEffectsLayer(child: _buildContent(context));
      },
    );
  }

  // Scales GenericHubRow's own default TV poster size for every row in
  // Home's rail — library and Discovery rows alike (Feature 40).
  // Same value as every other compact TV rail app-wide (detail screens'
  // More Like This, Library Recommended, DiscoverKindScreen).
  static const _tvRailCardScale = 0.625;

  static String? _requestIdFor(String libraryRowId) {
    for (final season in Season.values) {
      if (libraryRowId == seasonalLibraryRowId(season.key)) return seasonalRequestRowId(season.key);
    }
    return null;
  }

  static String? _libraryIdFor(String requestRowId) {
    for (final season in Season.values) {
      if (requestRowId == seasonalRequestRowId(season.key)) return seasonalLibraryRowId(season.key);
    }
    return null;
  }

  /// setState for the part files: it is protected on State, so they call
  /// this instead (the same as the video player's parts).
  void _setDiscoverState(VoidCallback fn) => setState(fn);
}
