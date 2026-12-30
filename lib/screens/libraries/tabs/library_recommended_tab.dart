import 'dart:async';
import '../../../media/ids.dart';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_hub.dart';
import '../../../media/media_item.dart';
import '../../../media/media_kind.dart';
import '../../../media/media_server_client.dart';
import '../../../mixins/deletion_aware.dart';
import '../../../mixins/item_updatable.dart';
import '../../../mixins/watch_state_aware.dart';
import '../../../profiles/active_profile_provider.dart';
import '../../../services/jellyfin_client.dart';
import '../../../services/settings_service.dart';
import '../../../services/tagged_collection_filter.dart';
import '../../../services/tagged_collection_hub_builder.dart';
import '../../../utils/debouncer.dart';
import '../../../utils/deletion_notifier.dart';
import '../../../utils/global_key_utils.dart';
import '../../../utils/hub_icon_matcher.dart';
import '../../../utils/layout_constants.dart';
import '../../../utils/platform_detector.dart';
import '../../../utils/provider_extensions.dart';
import '../../../utils/watch_state_notifier.dart';
import '../../../widgets/hub_row_list.dart';
import '../../../widgets/settings_builder.dart';
import '../../../widgets/tv_spotlight_background.dart';
import '../../main_screen.dart';
import 'base_library_tab.dart';
import '../../../services/row_item_limit.dart';

/// Recommended tab for library screen
/// Shows library-specific hubs and recommendations, including dedicated Continue Watching
class LibraryRecommendedTab extends BaseLibraryTab<MediaHub> {
  final VoidCallback? onNavigateToChrome;

  const LibraryRecommendedTab({
    super.key,
    required super.library,
    super.onDataLoaded,
    super.isActive,
    super.suppressAutoFocus,
    super.onBack,
    this.onNavigateToChrome,
  });

  @override
  State<LibraryRecommendedTab> createState() => _LibraryRecommendedTabState();
}

class _LibraryRecommendedTabState extends BaseLibraryTabState<MediaHub, LibraryRecommendedTab>
    with ItemUpdatable, WatchStateAware, DeletionAware {
  final _hubRowListKey = GlobalKey<HubRowListState>();

  // ValueNotifier (not setState) so a spotlight swap rebuilds only the
  // TvSpotlightBackground subtree, never the rail/rows.
  final ValueNotifier<MediaItem?> _spotlightItem = ValueNotifier(null);
  // Settle delay so d-pad scrubbing across a row doesn't fetch/decode a
  // full-screen backdrop for every intermediate item.
  final Debouncer _spotlightDebouncer = Debouncer(const Duration(milliseconds: 150));

  // Live-measured TV hero height, same technique as Home's own
  // `_tvHeroContentHeight` (discover_screen.dart). 230 is only the
  // pre-measurement fallback (the old fixed estimate).
  double _tvHeroContentHeight = 230.0;

  MediaItem? get _defaultSpotlightItem {
    for (final hub in items) {
      if (hub.items.isNotEmpty) return hub.items.first;
    }
    return null;
  }

  MediaItem? get _effectiveSpotlightItem {
    final current = _spotlightItem.value;
    if (current == null) return _defaultSpotlightItem;
    for (final hub in items) {
      if (hub.items.any((item) => item.globalKey == current.globalKey)) return current;
    }
    return _defaultSpotlightItem;
  }

  void _setSpotlightItem(MediaItem item) {
    // Same-key check lives inside the callback: an A→B→A scrub must cancel
    // the pending B, not early-return and let it fire.
    _spotlightDebouncer.run(() {
      if (!mounted) return;
      if (_spotlightItem.value?.globalKey == item.globalKey) return;
      _spotlightItem.value = item;
    });
  }

  @override
  void dispose() {
    _spotlightDebouncer.dispose();
    _spotlightItem.dispose();
    super.dispose();
  }

  @override
  String? get itemServerId => widget.library.serverId;

  @override
  String? get watchStateServerId => widget.library.serverId;

  @override
  String? get deletionServerId => widget.library.serverId;

  // Deletion filtering needs the same id sets as watch state: each visible
  // item plus its parents, so deleting a season/show also matches the
  // episodes it contains here.
  @override
  Set<String>? get deletionIds => watchedIds;

  @override
  Set<String>? get deletionGlobalKeys => watchedGlobalKeys;

  @override
  Set<String>? get watchedIds {
    final keys = <String>{};
    for (final hub in items) {
      for (final item in hub.items) {
        keys.add(item.id);
        if (item.parentId != null) keys.add(item.parentId!);
        if (item.grandparentId != null) keys.add(item.grandparentId!);
      }
    }
    return keys;
  }

  @override
  Set<String>? get watchedGlobalKeys {
    final keys = <String>{};
    for (final hub in items) {
      for (final item in hub.items) {
        final serverId = item.serverId ?? widget.library.serverId;
        if (serverId == null) return null;
        keys.add(buildGlobalKey(ServerId(serverId), item.id));
        if (item.parentId != null) keys.add(buildGlobalKey(ServerId(serverId), item.parentId!));
        if (item.grandparentId != null) keys.add(buildGlobalKey(ServerId(serverId), item.grandparentId!));
      }
    }
    return keys;
  }

  @override
  void updateItemInLists(String itemId, MediaItem updatedItem) {
    // Update the item in any hub that contains it. MediaHub items are
    // immutable lists; rebuild the affected hub in-place.
    for (var i = 0; i < items.length; i++) {
      final hub = items[i];
      final itemIndex = hub.items.indexWhere((item) => item.id == itemId);
      if (itemIndex != -1) {
        final newItems = List<MediaItem>.from(hub.items);
        newItems[itemIndex] = updatedItem;
        items[i] = hub.copyWith(items: newItems);
      }
    }
  }

  @override
  void onWatchStateChanged(WatchStateEvent event) {
    if (event.changeType == WatchStateChangeType.progressUpdate) return;

    if (event.changeType == WatchStateChangeType.removedFromContinueWatching) {
      _removeContinueWatchingItem(event.itemId);
      unawaited(loadItems());
      return;
    }

    final affectedIds = {event.itemId, ...event.parentChain};
    final refreshIds = <String>{};
    for (final hub in items) {
      for (final item in hub.items) {
        if (affectedIds.contains(item.id)) {
          refreshIds.add(item.id);
        }
      }
    }
    for (final itemId in refreshIds) {
      unawaited(updateItem(itemId));
    }
  }

  void _removeContinueWatchingItem(String itemId) {
    _removeItemsFromHubs(hubMatches: _isContinueWatchingHub, itemMatches: (item) => item.id == itemId);
  }

  @override
  void onDeletionEvent(DeletionEvent event) {
    // This tab is server-backed: a download-only deletion leaves the server
    // item in place, so it must not evict anything here.
    if (event.isDownloadOnly) return;

    // Drop the item and any descendants (season/show deletions take their
    // episodes with them) from every hub, then resync with the server for
    // parent leaf counts and replacement on-deck items — same
    // remove-in-place-then-reload shape as the removedFromContinueWatching
    // path above.
    _removeItemsFromHubs(
      hubMatches: (_) => true,
      itemMatches: (item) =>
          item.id == event.itemId || item.parentId == event.itemId || item.grandparentId == event.itemId,
    );
    unawaited(loadItems());
  }

  void _removeItemsFromHubs({
    required bool Function(MediaHub) hubMatches,
    required bool Function(MediaItem) itemMatches,
  }) {
    setState(() {
      for (var i = 0; i < items.length; i++) {
        final hub = items[i];
        if (!hubMatches(hub)) continue;
        final newItems = hub.items.where((item) => !itemMatches(item)).toList();
        if (newItems.length != hub.items.length) {
          items[i] = hub.copyWith(items: newItems, size: newItems.length);
        }
      }
    });
  }

  @override
  IconData get emptyIcon => Symbols.recommend_rounded;

  @override
  String get emptyMessage => t.libraries.noRecommendations;

  @override
  String get errorContext => t.libraries.tabs.recommended;

  /// Detects Continue Watching hubs by hub identifier.
  /// Section-specific CW hubs use identifiers like "movie.inprogress.1".
  static bool _isContinueWatchingHub(MediaHub hub) => hub.isContinueWatchingHub;

  static bool _usesContinueWatchingAction(MediaHub hub) => hub.usesContinueWatchingAction;

  /// BACKLOG-P3: maps a library's kind to its tagged-collection row context.
  /// Only movie/show libraries have one — the spec doesn't define a
  /// `lib-*` tag for other kinds (music, photo, clip, mixed, ...).
  static TaggedCollectionContext? _taggedContextFor(MediaKind kind) => switch (kind) {
    MediaKind.movie => TaggedCollectionContext.libraryMovies,
    MediaKind.show => TaggedCollectionContext.libraryTv,
    _ => null,
  };

  /// UI-17: the rows still on their way for the load in progress, and which
  /// load that is, so a slow answer never lands on a newer one's rows.
  Future<List<MediaHub>>? _pendingSuggestions;
  int _loads = 0;

  /// A movie library's extra rows ("Because you watched…", Unwatched, Top
  /// rated, Favourites) are added under the others when they arrive, so
  /// Jellyfin's slower recommendations never hold up the tab (UI-17).
  @override
  Future<void> loadItems() async {
    final load = ++_loads;
    _pendingSuggestions = null;
    await super.loadItems();
    final pending = _pendingSuggestions;
    if (pending == null || load != _loads || errorMessage != null) return;
    final suggestions = await pending;
    if (!mounted || load != _loads || suggestions.isEmpty) return;
    setState(() => items = [...items, ...suggestions]);
  }

  @override
  Future<List<MediaHub>> loadData() async {
    final load = _loads;
    // Backend-aware fetch: Plex hits /hubs/sections, Jellyfin synthesises
    // Continue Watching + Next Up + Recently Added.
    final client = context.tryGetMediaClientForServer(serverIdOrNull(widget.library.serverId));
    final suggestions = client is JellyfinClient && widget.library.kind == MediaKind.movie
        ? client
              .fetchMovieLibrarySuggestionHubs(
                widget.library.id,
                libraryName: widget.library.title,
                limit: RowItemLimit.fetchSize(),
              )
              // Extra rows: a failure leaves them out, never the tab.
              .then((hubs) => hubs, onError: (Object _) => const <MediaHub>[])
        : null;
    final hubs = client == null
        ? <MediaHub>[]
        : List.of(
            await client.fetchLibraryHubs(
              widget.library.id,
              libraryName: widget.library.title,
              limit: RowItemLimit.fetchSize(),
              libraryKind: widget.library.kind,
            ),
          );

    // BACKLOG-P3/P4: fetch this library's tagged-collection rows, if any
    // and if the user hasn't turned the feature off. Best-effort — a
    // failure here shouldn't sink the rest of the tab's already-loaded
    // native hubs.
    List<MediaHub> taggedHubs = const [];
    final taggedContext = _taggedContextFor(widget.library.kind);
    final showTaggedCollections = SettingsService.instance.read(SettingsService.showJellyfinCollectionRows);
    if (client is JellyfinClient && taggedContext != null && showTaggedCollections && mounted) {
      try {
        // BACKLOG-Q2: scoped to the active profile so one profile's tag
        // choice doesn't bleed into another's library rows. Guarded by
        // `mounted` above — fetchLibraryHubs already awaited once, so the
        // widget may have been disposed before this read.
        final profileId = context.read<ActiveProfileProvider>().activeId;
        final source = profileId == null
            ? SettingsService.instance.read(SettingsService.taggedRowSource)
            : SettingsService.instance.read(SettingsService.taggedRowSourceForProfile(profileId));
        final tagName = profileId == null
            ? SettingsService.instance.read(SettingsService.taggedRowTagName)
            : SettingsService.instance.read(SettingsService.taggedRowTagNameForProfile(profileId));
        final tagLimit = profileId == null
            ? SettingsService.instance.read(SettingsService.taggedRowTagLimit)
            : SettingsService.instance.read(SettingsService.taggedRowTagLimitForProfile(profileId));
        taggedHubs = await fetchTaggedCollectionHubs(
          client,
          context: taggedContext,
          source: source,
          tagName: tagName,
          limit: source == TaggedRowSource.tags ? tagLimit : RowItemLimit.fetchSize(),
          serverId: widget.library.serverId,
          libraryId: widget.library.id,
        );
      } catch (_) {
        // Native hubs already fetched successfully; don't fail the tab over
        // a supplementary row source.
      }
    }

    // Continue Watching leads if present; tagged rows come right after it —
    // per explicit user request, these lead the rest of the library's rows
    // the same way BACKLOG-P2 leads the home screen's rows.
    final cwIndex = hubs.indexWhere(_isContinueWatchingHub);
    final cwHub = cwIndex == -1 ? null : hubs.removeAt(cwIndex);

    final rows = [if (cwHub != null) cwHub, ...taggedHubs, ...hubs];
    if (suggestions == null) return rows;
    // Nothing else to show (Jellyfin can hide watched titles from Recently
    // added): wait for them instead of flashing the empty message.
    if (rowHubsFor(rows).isEmpty) return List.of(await suggestions);
    if (load == _loads) _pendingSuggestions = suggestions;
    return rows;
  }

  /// The rows this tab shows — one list for TV and phone/desktop alike
  /// (Feature 45 step 1). Empty hubs are left out on every device.
  static List<MediaHub> rowHubsFor(List<MediaHub> hubs) => hubs.where((hub) => hub.items.isNotEmpty).toList();

  /// Focus the first item in the first hub (for tab activation)
  @override
  void focusFirstItem() {
    final rail = _hubRowListKey.currentState;
    if (rail != null) {
      rail.requestFocusAtStart();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rail = _hubRowListKey.currentState;
      if (rail != null) {
        rail.requestFocusAtStart();
      } else if (PlatformDetector.isTV()) {
        focusEmptyState();
      }
    });
  }

  /// Navigate focus to the sidebar
  void _navigateToSidebar() {
    MainScreenFocusScope.of(context, listen: false)?.focusSidebar();
  }

  // Extra top padding for focus decoration (scale + border extends beyond item bounds)
  static const double _focusDecorationPadding = 8.0;

  @override
  Widget buildContent(List<MediaHub> items) {
    final hubs = rowHubsFor(items);

    if (PlatformDetector.isTV()) {
      return SettingsBuilder(
        prefs: const [SettingsService.hideSpoilers, SettingsService.libraryDensity, SettingsService.episodePosterMode],
        builder: (context) => _buildTvContent(hubs),
      );
    }

    return CustomScrollView(
      // Allow focus decoration to render outside scroll bounds
      clipBehavior: Clip.none,
      slivers: [
        SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(0, _focusDecorationPadding, 0, 8),
          sliver: SliverToBoxAdapter(child: _buildRowList(hubs)),
        ),
      ],
    );
  }

  /// The one row list both layouts render (Feature 45 step 1) — TV adds the
  /// spotlight viewport and its card sizing on top.
  Widget _buildRowList(List<MediaHub> hubs, {bool spotlight = false}) => HubRowList(
    key: _hubRowListKey,
    spotlight: spotlight,
    hubs: hubs,
    rowGap: 0,
    iconForHub: (hub, _) => _getHubIcon(hub),
    onFocusedItemChanged: spotlight ? _setSpotlightItem : null,
    onRefresh: updateItem,
    onRemoveFromContinueWatching: _refreshContinueWatching,
    isContinueWatchingHub: _isContinueWatchingHub,
    usesContinueWatchingAction: _usesContinueWatchingAction,
    onNavigateUp: widget.onNavigateToChrome ?? widget.onBack,
    onNavigateToSidebar: _navigateToSidebar,
    onBack: widget.onBack,
    // GenericHubRow's own TV card clamp (210-340, no display-
    // resolution scale factor) is tuned for full-page grids —
    // real device report (2026-09-20): flush with it, this
    // compact rail under a spotlight hero reads as oversized.
    // 0.65 was a first-pass estimate; re-measured precisely
    // (2026-09-20 follow-up, pixel-exact card stride on a
    // correctly-sized 1920x1080 desktop window — the first
    // measurement pass was confounded by a stuck 1280x720
    // window in the test rig itself, not a real size
    // difference) against Home's own "Trending Movies" row
    // (TvBrowseRail, same compact context): 204px vs 213px
    // stride at 0.65, a real but small ~4% gap. 0.625 closes
    // it. Real device still has final say — TV panels/density
    // settings vary — but this is evidence-based, not a guess.
    tvCardScale: spotlight ? 0.625 : 1.0,
    // BACKLOG-Y28 follow-up (2026-09-26, explicit user
    // direction, Plex comparison): see discover_screen.dart's
    // identical change for the full writeup — Plex's own
    // Android TV app only captions grid-style rows, not its
    // spotlight rails.
    showsCaption: !spotlight,
  );

  Widget _buildTvContent(List<MediaHub> tvHubs) {
    final size = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final svc = SettingsService.instance;
    final scale = TvLayoutConstants.scaleForSize(size);
    // Only layout-aspect (flip-stable) scope values may be read here: an
    // offset-aspect read at this level would rebuild the whole screen on
    // every sidebar focus flip. Offset values are read in small Builders
    // around the widgets that position against them.
    final fullBleedWidth = MainScreenFocusScope.fullBleedWidthOf(context);
    // BACKLOG-Y9 phase 3.2 follow-up (2026-09-20, real device report, three
    // rounds): this hero has no primary action row (`showPrimaryAction:
    // false` below) and a 3-line-max description, so its natural content
    // height is short and fairly predictable. The first follow-up
    // bottom-anchored it within a box tall enough to clear the rail (the
    // approach every other `TvSpotlightBackground` caller uses) — that left
    // a large empty gap *above* the text. The second follow-up instead
    // anchored the box's floor a fixed gap above the rail and top-aligned
    // within it — content moved with the rail, so on a short rail the text
    // still sat far from the top chrome, just now with the dead gap
    // relocated rather than removed. What the user actually wants is
    // simpler: text pinned a small, fixed distance below the top chrome
    // (never tied to the rail), and the *rail* pulled up to sit a small,
    // fixed gap below wherever the text naturally ends — the reverse of
    // every other dependency in this file, where the rail's real height
    // drives the hero, not the other way around.
    final spotlightTop = 64.0 * scale;
    // Feature 40 (2026-10-13): was a fixed 230 x scale hero estimate plus
    // an 18 x scale gap, leaving a bigger gap above the first rail than
    // Home, which uses the hero's live-measured height plus `railGap`. Now
    // the same as Home. The hero still reserves its full three description
    // lines (TvSpotlightBackground), so the rail doesn't move per title.
    final railTop = spotlightTop + _tvHeroContentHeight + TvLayoutConstants.railGap(scale);
    final spotlightLeft = (24 * scale).clamp(18.0, 40.0).toDouble();

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            // The animated -bleed mirrors the content-slide tween in
            // MainScreen, keeping the full-bleed background viewport-pinned
            // while the content box slides during sidebar expansion. The
            // Builder scopes the offset-aspect dependency to this subtree.
            Builder(
              builder: (context) {
                final foregroundLeft = MainScreenFocusScope.foregroundLeftOf(context);
                return SideNavigationBleedBuilder(
                  targetBleed: foregroundLeft,
                  child: ValueListenableBuilder<MediaItem?>(
                    valueListenable: _spotlightItem,
                    builder: (context, _, _) {
                      final spotlight = _effectiveSpotlightItem;
                      final client = context.tryGetMediaClientForServer(
                        serverIdOrNull(spotlight?.serverId ?? widget.library.serverId),
                      );
                      return TvSpotlightBackground(
                        item: spotlight,
                        client: client,
                        hideSpoilers: svc.read(SettingsService.hideSpoilers),
                        contentTop: spotlightTop,
                        // Unused for clipping purposes now that content is
                        // top-aligned (it only needs to be tall enough not
                        // to force a shrink-to-fit) — reuses railTop as a
                        // generous, always-sufficient floor.
                        contentBottom: (size.height - railTop).clamp(0.0, double.infinity).toDouble(),
                        contentLeft: spotlightLeft + foregroundLeft,
                        contentAlignment: Alignment.topLeft,
                        compact: true,
                        showPrimaryAction: false,
                        onContentHeightChanged: (height) {
                          if (height == _tvHeroContentHeight) return;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted) return;
                            setState(() => _tvHeroContentHeight = height);
                          });
                        },
                      );
                    },
                  ),
                  builder: (context, animatedBleed, child) =>
                      Positioned(top: 0, bottom: 0, left: -animatedBleed, width: fullBleedWidth, child: child!),
                );
              },
            ),
            if (tvHubs.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: railTop,
                // BACKLOG-Y16-follow-up (2026-09-24): see HubRowList's own
                // LayoutBuilder doc comment — was unbounded, letting a tall
                // active hub get silently clipped instead of fitting.
                bottom: TvLayoutConstants.railBottomSafeMargin(scale),
                // BACKLOG-Y24 (2026-09-25, live debug trace): `Positioned`
                // with both `top` and `bottom` set gives its child a TIGHT
                // height constraint, defeating `HubRowList`'s own internal
                // `SizedBox(height: clampedHeight)` clamp entirely. `Align`
                // loosens that back to a max-only constraint. See
                // discover_screen.dart's identical fix for the full writeup.
                child: Align(alignment: Alignment.topLeft, child: _buildRowList(tvHubs, spotlight: true)),
              ),
          ],
        ),
      ),
    );
  }

  /// Refresh the Continue Watching section
  void _refreshContinueWatching() {
    // Reload all data to refresh the continue watching section
    loadItems();
  }

  // BACKLOG-Y9 phase 3.1 follow-up: was a hand-rolled copy of this same
  // matching logic, separately drifted from discover_screen.dart's own
  // copy — a real device report caught them disagreeing on the exact same
  // hub ("Recently Added in Movies": a clock on Home, a "NEW" badge here).
  // One shared function now, see hubIconFor's own doc.
  //
  // A movie library's extra rows (UI-17) are told apart by their id: their
  // headings name a title, a person or the library, and hubIconFor would read
  // those words as the row's subject.
  IconData _getHubIcon(MediaHub hub) => switch (hub.id.split('.').last) {
    'suggested' => Symbols.recommend_rounded,
    'unwatched' => Symbols.visibility_off_rounded,
    'toprated' => Symbols.star_rounded,
    'favourites' => Symbols.favorite_rounded,
    _ => hubIconFor(hub.title),
  };
}
