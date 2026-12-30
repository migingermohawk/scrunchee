import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/focus_theme.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/locked_focus_row_controller.dart';
import '../i18n/strings.g.dart';
import '../mixins/mounted_set_state_mixin.dart';
import '../navigation/profile_navigation_scope.dart';
import '../services/device_performance.dart';
import '../services/row_item_limit.dart';
import '../services/settings_service.dart';
import '../theme/mono_tokens.dart';
import '../utils/grid_size_calculator.dart';
import '../utils/layout_constants.dart';
import '../utils/platform_detector.dart';
import '../utils/scroll_utils.dart';
import 'app_icon.dart';
import 'card_inflation_budget.dart';
import 'focus_builders.dart';
import 'horizontal_scroll_with_arrows.dart';
import 'settings_builder.dart';
import 'skeleton_media_card.dart';
import 'sliver_child_memo.dart';
import '../navigation/tab_navigator.dart';

/// The trailing slot's state — see [GenericHubRow.trailing]'s own doc.
enum HubRowTrailing { none, loading, error, viewAll }

/// The content-agnostic engine behind [HubSection] (BACKLOG-Y2 phase 2,
/// 2026-09-13) — extracted so native library rows, Discovery/Jellyseerr
/// rows, and any future row type (Studio/Network tiles, etc.) can all share
/// one implementation of the "locked focus" D-pad rail, density-aware card
/// sizing, scroll-follow, and skeleton/memoization behavior, differing only
/// in *what a row's items are* and *how one is drawn* — the two things a
/// caller supplies via [cardBuilder]/[onActivate]/etc. [HubSection] itself
/// is now a thin [GenericHubRow]&lt;[MediaItem]&gt; wrapper (see that file);
/// nothing about this class references `MediaItem` or `MediaHub`.
///
/// Genuinely generic over [T]: this widget doesn't know or care what an
/// item *is* — only that the caller can draw one ([cardBuilder]), say what
/// happens when one is activated ([onActivate]), and optionally say whether
/// a given item wants the 16:9 "episode thumbnail" layout instead of a 2:3
/// poster ([usesWideAspectRatio] — omit entirely for content that's never
/// episode-shaped, e.g. Discovery titles or Studio/Network tiles).
class GenericHubRow<T extends Object> extends StatefulWidget {
  final List<T> items;

  /// Stable identity for this row — this row's [LockedFocusRowController]
  /// debug label. Must be unique among
  /// concurrently-visible rows on the same screen (was `MediaHub.id`).
  final String rowKey;

  final String title;
  final IconData icon;

  /// Whether a trailing "View All" card should render, and — combined with
  /// [onViewAll] — whether the header itself is tappable.
  final bool hasMore;
  final VoidCallback? onViewAll;

  /// BACKLOG-AA39: the row shows at most [RowItemLimit] items, then View
  /// All. False keeps every item (a season's episode list). A trimmed row
  /// shows View All when it has [onViewAll] or, for a row with no full list
  /// of its own, [onViewAllTrimmed].
  final bool limitItems;
  final VoidCallback? onViewAllTrimmed;

  /// Overrides the trailing slot beyond the plain [hasMore]-driven "View
  /// All" tile — a loading spinner or an error+retry tile, for a row whose
  /// items load asynchronously (BACKLOG-Y9 phase 3.2: `TvBrowseRail`'s own
  /// `TvRailTrailing` had this; the shared engine didn't need it until its
  /// first paginated-loading TV consumer). `null` (every caller before
  /// phase 3.2) preserves today's exact behavior — [hasMore] alone decides
  /// between [HubRowTrailing.viewAll] and [HubRowTrailing.none]. Non-null
  /// takes over the trailing slot entirely, [hasMore]/[onViewAll] included
  /// (pass [HubRowTrailing.viewAll] explicitly to keep that behavior
  /// alongside a loading/error state that can also occur).
  final HubRowTrailing? trailing;

  /// Called when the user activates the trailing slot while [trailing] is
  /// [HubRowTrailing.error]. No effect for any other trailing state.
  final VoidCallback? onRetryTrailing;

  final String? serverName;
  final bool showServerName;

  /// Draws one item's *content* — no focus/scale/border/glow: the engine
  /// wraps this in [FocusBuilders.buildLockedFocusWrapper] itself, same as
  /// [HubSection] always did. [isMixedHub] mirrors `MediaCard`'s own
  /// `mixedHubContext` hint — true when this row contains both wide
  /// (episode-thumbnail) and normal (poster) items at once. [index] is
  /// this item's current position — only needed if a caller wants to key
  /// its own per-card state (e.g. a `GlobalKey`) the same "stable per
  /// position" way [HubSection] always has, rather than per item identity.
  ///
  /// **Touch-tap contract**: the engine's own wrapper only wires a tap
  /// handler in keyboard/remote mode (real D-pad/TV Select comes through
  /// [onActivate] via key events, never through this) — on touch it stays
  /// out of the way so a self-contained card like `MediaCard` (which
  /// already has its own internal tap handler calling into its own
  /// navigation) doesn't get a second, conflicting gesture detector. A
  /// purely presentational card with no tap handling of its own (e.g.
  /// `GenreTile`, `StudioOrNetworkTile`) MUST wrap its
  /// own return value in a `GestureDetector(onTap: ...)` here — omitting it
  /// silently breaks touch entirely (2026-09-13: exactly this bug, on
  /// `DiscoveryHubSection`/`GenreTileRow`/`StudioOrNetworkRow`, found via a
  /// real Android mobile test).
  final Widget Function(
    BuildContext context,
    T item, {
    required int index,
    required double width,
    required double height,
    required bool isMixedHub,
  })
  cardBuilder;

  final void Function(T item) onActivate;

  /// Checked before [onActivate] — a chance for a caller to handle
  /// activation itself (returning `true`) and fall through to the default
  /// [onActivate] navigation otherwise (`false`). BACKLOG-Y9 phase 3.2: a
  /// TV cast-hub item navigates to an actor screen instead of the default
  /// media navigation `onActivate` would otherwise do; `TvBrowseRail`'s own
  /// `onActivateItem` had this, the shared engine didn't need it before.
  final FutureOr<bool> Function(T item)? onActivateOverride;

  /// [index] is the item's current position — see [cardBuilder]'s own doc
  /// for why a caller might want it (stable per-position keying).
  final void Function(T item, int index)? onLongPress;

  /// True for an item that wants the 16:9 "episode thumbnail" layout
  /// instead of the default 2:3 poster. Omit for content that's never
  /// episode-shaped — every item is then treated as a normal poster.
  final bool Function(T item)? usesWideAspectRatio;

  /// Forces the 16:9 wide layout regardless of [usesWideAspectRatio] and the
  /// user's episode-poster-mode setting — for a caller whose content is
  /// inherently landscape (chip/genre-studio tiles) and shouldn't have its
  /// card size depend on an unrelated setting. `false` (every caller before
  /// this) keeps the original [usesWideAspectRatio]-driven behavior.
  final bool forceWideAspectRatio;

  /// Extra values [cardBuilder]'s output depends on beyond `(item, width,
  /// height, isMixedHub)` — included in the per-item memo cache's epoch so
  /// a change (e.g. a caller-side flag affecting how items render) flushes
  /// stale cached cards. `HubSection` uses this for
  /// `isInContinueWatching`/`usesContinueWatchingAction`.
  final Object? cardEpochExtra;

  final ValueChanged<T>? onFocusedItemChanged;
  final bool Function(bool isUp)? onVerticalNavigation;
  final VoidCallback? onBack;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateToSidebar;

  final bool inset;
  final double focusScrollAlignment;

  /// Bypasses this row's own density/TV-aware card sizing entirely — for a
  /// caller that already knows the exact size it wants (e.g. a TV layout
  /// matching `TvBrowseRail`'s own card size, computed once by the screen
  /// and shared across several rows). [cardWidthOverride] replaces the
  /// computed width outright (no wide-aspect-ratio multiplier on top —
  /// content using this is assumed never episode-shaped);
  /// [cardHeightOverride] replaces the computed height the same way.
  /// Providing one without the other is fine — each is independent.
  final double? cardWidthOverride;
  final double? cardHeightOverride;

  /// Multiplies this row's own TV card width (and, since poster height
  /// derives from width, height too) after computing it — for a caller
  /// that wants this row's real, density-aware TV sizing, just smaller or
  /// larger, rather than a different formula entirely. No effect off TV.
  /// Added for BACKLOG-Y9 phase 3.1's real-device finding: this row's flat
  /// TV clamp (210-340, no display-resolution scale factor) was tuned for
  /// full-page grid contexts, and reads as oversized in a compact rail
  /// under a spotlight hero (`TvBrowseRail`'s old equivalent context
  /// scaled its own, separately-tuned formula down by a fixed 0.8) —
  /// distinct from [cardWidthOverride]/[cardHeightOverride], which replace
  /// the computed size outright rather than scaling it.
  final double tvCardScale;

  /// Focus-wrapper styling for the item cards (and, for [useFocusGlow], the
  /// trailing "View All" card too). Defaults reproduce `HubSection`'s
  /// original hardcoded values exactly — `MediaCard` draws its own focus
  /// border/scale internally, so the engine only needs to delegate border
  /// drawing to it and leave glow off. A caller whose card has no focus
  /// chrome of its own (e.g. `GenreTile`) sets [useFocusGlow] true
  /// and [delegateFocusBorder] false so the wrapper draws visible focus
  /// feedback itself.
  final bool useFocusGlow;
  final double focusScale;
  final bool delegateFocusBorder;

  /// Whether the row reserves extra vertical space below each card for a
  /// title/caption line — true for `MediaCard`, whose
  /// title+year text renders below the poster. A tile whose label lives
  /// *inside* the card itself (e.g. a genre or studio/network tile) sets
  /// this false so the row doesn't leave a dead gap under every tile. Even
  /// with this false, a card with a fixed declared height (a `Container`/
  /// `SizedBox` as its own outermost widget, unlike `MediaCard`'s flexible
  /// `Column`) still renders `FocusTheme.focusBorderWidth * 2` taller than
  /// requested — every row reserves that much cross-axis room for the
  /// focus border regardless of content, and `BoxConstraints.enforce`
  /// stretches a tight-sized child up to fill a taller incoming
  /// constraint. Harmless (content stays centered, nothing overflows) and
  /// not worth special-casing away.
  final bool showsCaption;

  /// Square cards (height == width) instead of the usual 2:3 poster or 16:9
  /// wide-episode ratio — for a hub of avatar-shaped items (people), where
  /// [cardBuilder] draws a circular avatar rather than a poster. Overrides
  /// [usesWideAspectRatio]'s ratio choice; still bypassed outright by
  /// [cardHeightOverride] if both are set. Off by default — every caller
  /// before BACKLOG-Y9 phase 3.2's Cast-hub fix.
  final bool squareCards;

  /// Border radius for the focus border/glow drawn around each item -
  /// defaults to [FocusTheme.defaultBorderRadius] (8) when null, matching
  /// every caller before this. A card whose own content clips to a
  /// different radius (e.g. `GenreTile`'s 6) should pass that same value
  /// here, or the focus border's rounded corners visibly mismatch the
  /// card's own clipped corners - see [itemHorizontalPadding]'s own doc for
  /// the real-device report this was added for.
  final double? focusBorderRadius;

  /// Horizontal gap between adjacent items, applied *outside* the focus
  /// wrapper so the border/glow bounds always match [cardBuilder]'s own
  /// returned widget exactly - defaults to the row's original fixed
  /// spacing (`inset`'s 4px-on-the-right, or 2px each side) when null.
  ///
  /// BACKLOG-Y28 follow-up (2026-10-01, real device report): chip hubs
  /// (Genre/Studio) used to carve their own inter-chip gap by shrinking
  /// `GenreTile` *inside* `cardBuilder`'s returned widget (a `Padding`
  /// wrapping a narrower tile) while still reporting the full row-computed
  /// `width`/`height` as the focus wrapper's bounds - the border/glow then
  /// wrapped the full (unshrunk) slot, leaving a gap between the border and
  /// the visibly smaller tile on the left/right only (no vertical inset),
  /// which combined with `FocusGlowOverlay`'s blur naturally being
  /// brighter at corners than along straight edges to read as "the border
  /// doesn't wrap the tile, gap in the middle of the sides". Moving the
  /// gap out here instead means `cardBuilder` can return a tile that fills
  /// its full `width`/`height` exactly, so the border/glow hug it
  /// precisely on every side, the same way every other (non-chip) row's
  /// focus border already does.
  final double? itemHorizontalPadding;

  /// The line shown instead of cards when [items] is empty; "No items
  /// available" by default (UI-08: the comments row says "No comments yet").
  final String? emptyMessage;

  const GenericHubRow({
    super.key,
    required this.items,
    required this.rowKey,
    required this.title,
    required this.icon,
    required this.cardBuilder,
    required this.onActivate,
    this.onActivateOverride,
    this.hasMore = false,
    this.onViewAll,
    this.limitItems = true,
    this.onViewAllTrimmed,
    this.trailing,
    this.onRetryTrailing,
    this.serverName,
    this.showServerName = false,
    this.onLongPress,
    this.usesWideAspectRatio,
    this.forceWideAspectRatio = false,
    this.cardEpochExtra,
    this.onFocusedItemChanged,
    this.onVerticalNavigation,
    this.onBack,
    this.onNavigateUp,
    this.onNavigateToSidebar,
    this.inset = false,
    this.focusScrollAlignment = 0.3,
    this.cardWidthOverride,
    this.cardHeightOverride,
    this.tvCardScale = 1.0,
    this.useFocusGlow = false,
    this.focusScale = FocusTheme.focusScale,
    this.delegateFocusBorder = true,
    this.showsCaption = true,
    this.squareCards = false,
    this.focusBorderRadius,
    this.itemHorizontalPadding,
    this.emptyMessage,
  });

  @override
  State<GenericHubRow<T>> createState() => GenericHubRowState<T>();

  /// Horizontal inset a non-[inset] TV row reserves on each side — the
  /// `leadingPadding` [tvPosterCardWidth] expects.
  static double get tvLeadingPadding => TvLayoutConstants.shelfHorizontalInset;

  /// This row's own default TV poster-card width, before [tvCardScale] —
  /// see `GenericHubRowState._getTvCardWidth`'s doc for the formula's
  /// history. Public so a caller that must know a row's size before it
  /// builds (Discover Home's TV height reservation) reads the exact same
  /// maths instead of a parallel copy that can drift (Feature 40).
  static double tvPosterCardWidth(double availableWidth, double leadingPadding, int rowDensity) {
    final usableWidth = (availableWidth - (leadingPadding * 2)).clamp(1.0, double.infinity);
    final targetCards = 9.0 - 4.0 * LibraryDensity.factor(rowDensity);
    // BACKLOG-Y28/Y33: floor/ceiling widened from the original fixed
    // 190-320 (tuned only around targetCards=7) so the full 9-5 range can
    // actually reach a true N-per-row width on a real TV instead of
    // silently clamping back toward the old fixed size.
    return (usableWidth / targetCards).clamp(170.0, 460.0);
  }
}

/// Public so callers can reach [requestFocusAt]/[requestFocusAtStart]
/// via a `GlobalKey`, same convention every row widget in this app uses.
class GenericHubRowState<T extends Object> extends State<GenericHubRow<T>>
    with MountedSetStateMixin, SkeletonUpgradeScheduler, RouteAware {
  late final LockedFocusRowController _rowController;
  RouteObserver<PageRoute<dynamic>>? _routeObserver;
  final ScrollController _scrollController = ScrollController();

  final SliverChildMemo<T> _cardMemo = SliverChildMemo<T>();

  /// BACKLOG-C15 (Glass depth style) sibling-fade opacity — matches the
  /// research mockups' ~0.5 dim level.
  static const double _siblingFadeOpacity = 0.5;

  double _itemExtent = 0;
  double _leadingPaddingFor(bool isTv) => widget.inset
      ? 0.0
      : isTv
      ? GenericHubRow.tvLeadingPadding
      : 12.0;
  double get _leadingPadding => _leadingPaddingFor(PlatformDetector.isTV());

  /// BACKLOG-AA39: the row length, kept in step with the setting.
  int _limit = RowItemLimit.defaultValue;
  Listenable? _limitListenable;
  int _lastItemCount = 0;

  @override
  void initState() {
    super.initState();
    _rowController = LockedFocusRowController(hubKey: widget.rowKey, debugLabel: 'generic_hub_row_${widget.rowKey}');
    _rowController.focusNode.addListener(_onFocusChange);
    _limit = RowItemLimit.read();
    _limitListenable = SettingsService.instanceOrNull?.listenableOf(RowItemLimit.activePref);
    _limitListenable?.addListener(_onLimitChanged);
    _lastItemCount = _totalItemCount;
  }

  void _onLimitChanged() {
    final limit = RowItemLimit.read();
    if (limit == _limit) return;
    setStateIfMounted(() => _limit = limit);
    _syncItemCount(clearKeys: false);
  }

  List<T>? _itemsSource;
  int? _itemsLimit;
  List<T> _itemsCache = const [];

  /// The items this row shows — [GenericHubRow.items] cut to the row length.
  List<T> get _items {
    final limit = widget.limitItems ? _limit : null;
    if (!identical(_itemsSource, widget.items) || _itemsLimit != limit) {
      _itemsSource = widget.items;
      _itemsLimit = limit;
      _itemsCache = limit != null && widget.items.length > limit ? widget.items.sublist(0, limit) : widget.items;
    }
    return _itemsCache;
  }

  bool get _isTrimmed => _items.length < widget.items.length;

  VoidCallback? get _viewAllAction => widget.onViewAll ?? (_isTrimmed ? widget.onViewAllTrimmed : null);

  HubRowTrailing get _effectiveTrailing =>
      widget.trailing ??
      (widget.hasMore || (_isTrimmed && _viewAllAction != null) ? HubRowTrailing.viewAll : HubRowTrailing.none);

  int get _totalItemCount => _items.length + (_effectiveTrailing != HubRowTrailing.none ? 1 : 0);

  void _syncItemCount({required bool clearKeys}) {
    final count = _totalItemCount;
    if (clearKeys) {
      _itemKeys.clear();
    } else if (count != _lastItemCount) {
      _itemKeys.removeWhere((index, _) => index >= count);
    }
    if (count != _lastItemCount) _rowController.clampToItemCount(count);
    _lastItemCount = count;
  }

  @override
  void didUpdateWidget(GenericHubRow<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncItemCount(clearKeys: widget.rowKey != oldWidget.rowKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final observer = ProfileNavigationScope.maybeOf(context)?.routeObserver;
    final route = ModalRoute.of(context);
    if (observer == _routeObserver) return;
    _routeObserver?.unsubscribe(this);
    _routeObserver = observer;
    if (route is PageRoute<dynamic>) observer?.subscribe(this, route);
  }

  /// BACKLOG-AA44 (2026-10-17, user decision): coming Back from a page
  /// pushed over this row's screen (a title's detail page, the player)
  /// lands on the row's first poster, not the one that was opened. Flutter
  /// hands focus straight back to this row's node, so reset the index (and
  /// scroll) here rather than in a focus request. Dialogs and sheets aren't
  /// [PageRoute]s, so closing one leaves the row where it was.
  @override
  void didPopNext() {
    if (_rowController.focusedIndex == 0) return;
    _rowController.resetToStart();
    _scrollToIndex(0, animate: false);
    if (_rowController.hasFocusedItem) _notifyFocusedItemChanged();
    // ignore: no-empty-block - setState triggers rebuild to update focus styling
    setStateIfMounted(() {});
  }

  @override
  void dispose() {
    _limitListenable?.removeListener(_onLimitChanged);
    _routeObserver?.unsubscribe(this);
    _rowController.focusNode.removeListener(_onFocusChange);
    _rowController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    _rowController.resetPressStateIfUnfocused();
    if (_rowController.hasFocusedItem) {
      _notifyFocusedItemChanged();
    }
    // ignore: no-empty-block - setState triggers rebuild to update focus styling
    setStateIfMounted(() {});
  }

  void requestFocusAt(int index) {
    if (_totalItemCount == 0) return;

    _rowController.requestFocusAt(
      index,
      itemCount: _totalItemCount,
      onChanged: () {
        _notifyFocusedItemChanged();
        _scrollToIndex(_rowController.focusedIndex);
        // ignore: no-empty-block - setState triggers rebuild to update focus styling
        setStateIfMounted(() {});
      },
    );

    _scrollRowIntoView();
  }

  /// BACKLOG-AA44 (2026-10-17, user decision): every way into a row —
  /// Up/Down from another row, Down from a button above the rows — lands on
  /// its first item; there's no remembered per-row position any more.
  void requestFocusAtStart() => requestFocusAt(0);

  /// See [LockedFocusRowController.suppressSelectUntilKeyUp].
  void suppressSelectUntilKeyUp({ValueListenable<bool>? gestureSignal}) {
    _rowController.suppressSelectUntilKeyUp(gestureSignal: gestureSignal);
  }

  void _scrollRowIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: widget.focusScrollAlignment,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  bool get hasFocusedItem => _rowController.hasFocusedItem;

  int get itemCount => _totalItemCount;

  void _scrollToIndex(int index, {bool animate = true}) {
    scrollListToIndex(
      _scrollController,
      index,
      itemExtent: _itemExtent,
      leadingPadding: _leadingPadding,
      animate: animate,
    );
    if (index >= 0 && index < _totalItemCount) {
      scrollKeyedChildToHorizontalCenter(
        _scrollController,
        _itemKeyFor(index),
        animate: animate,
        isCurrent: () => _rowController.focusedIndex == index && index < _totalItemCount,
      );
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    return _rowController.handleKeyEvent(
      event,
      itemCount: _totalItemCount,
      onChanged: () {
        setState(() {});
        _notifyFocusedItemChanged();
        _scrollToIndex(_rowController.focusedIndex);
      },
      onActivate: _activateCurrentItem,
      onLongPress: _showLongPressForCurrentItem,
      onBack: widget.onBack,
      onNavigateToSidebar: widget.onNavigateToSidebar ?? sidebarFromTabPage(context),
      onVerticalNavigation: widget.onVerticalNavigation,
      onNavigateUp: widget.onNavigateUp,
      onContextMenu: _showLongPressForCurrentItem,
    );
  }

  final Map<int, GlobalKey> _itemKeys = {};

  GlobalKey _itemKeyFor(int index) {
    return _itemKeys.putIfAbsent(index, () => GlobalKey());
  }

  void _notifyFocusedItemChanged() {
    final index = _rowController.focusedIndex;
    if (index < 0 || index >= _items.length) return;
    widget.onFocusedItemChanged?.call(_items[index]);
  }

  void _activateCurrentItem() {
    final index = _rowController.focusedIndex;
    if (index == _items.length) {
      switch (_effectiveTrailing) {
        case HubRowTrailing.viewAll:
          _viewAllAction?.call();
        case HubRowTrailing.error:
          widget.onRetryTrailing?.call();
        case HubRowTrailing.loading:
        case HubRowTrailing.none:
          break;
      }
      return;
    }
    if (index >= _items.length) return;
    final item = _items[index];
    final override = widget.onActivateOverride;
    if (override == null) {
      widget.onActivate(item);
      return;
    }
    unawaited(
      Future.sync(() => override(item)).then((handled) {
        if (!handled) widget.onActivate(item);
      }),
    );
  }

  void _showLongPressForCurrentItem() {
    final index = _rowController.focusedIndex;
    // No long-press action for the "View All" card.
    if (index >= _items.length) return;
    widget.onLongPress?.call(_items[index], index);
  }

  Widget _buildTrailingTile(BuildContext context, HubRowTrailing trailing, {required bool isTv}) {
    final mutedColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
    // BACKLOG-Y28 follow-up (2026-09-26): was 42/16, tuned for the old
    // larger card size — scaled down alongside the row's own card shrink.
    final labelStyle = Theme.of(context).textTheme.labelMedium?.copyWith(color: mutedColor, fontSize: isTv ? 13 : null);

    switch (trailing) {
      case HubRowTrailing.loading:
        return SizedBox(
          width: isTv ? 28 : 22,
          height: isTv ? 28 : 22,
          child: CircularProgressIndicator(strokeWidth: 2.5, color: mutedColor),
        );
      case HubRowTrailing.error:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.refresh_rounded, size: isTv ? 30 : 32, color: mutedColor),
            const SizedBox(height: 4),
            Text(t.common.retry, style: labelStyle),
          ],
        );
      case HubRowTrailing.viewAll:
      case HubRowTrailing.none:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Symbols.arrow_forward_rounded, size: isTv ? 30 : 32, color: mutedColor),
            const SizedBox(height: 4),
            Text(t.common.viewAll, style: labelStyle),
          ],
        );
    }
  }

  // BACKLOG-Y24/Y26 (2026-09-26, real device report): TV rail card width
  // used to follow the same density-driven formula as mobile/desktop's
  // library grid (`GridSizeCalculator.getCellWidth`) — but real-device
  // testing showed density's effect on these rows was inconsistent (some
  // rows pinned at the clamp ceiling regardless of density, others visibly
  // responsive) and, more importantly, explicit user direction: every TV
  // rail row that shows posters/thumbnails (Home, Library Recommended,
  // and every hub on the Library/Discovery detail screens — Episodes,
  // Cast, Studio, Genre, More Like This) should render at one uniform,
  // deterministic frame size, not something that silently drifts with a
  // setting most users will never touch. Density stays in effect for the
  // *grid* views (Browse All, a cast member's own filmography) via
  // `GridSizeCalculator` above — those are a different, density-is-fine
  // use case per that same direction. This fixed `7` matches the
  // formula's previous most-compact-density case (targetCards maxed at
  // 7), chosen as a starting point after the Plex Android TV app
  // screenshots shared as a reference — smaller, tighter posters with
  // real breathing room, rather than the previous default (density 3,
  // targetCards 6) that was cropping Cast/More Like This on tighter
  // screens.
  // BACKLOG-Y33 follow-up (2026-10-04, explicit user direction): "two
  // settings to replace the single density — Library Grid which only
  // changes the grid-based columns... Row which applies to any rail, the
  // current home rail size should be default with an option or smaller or
  // larger around that." Every TV rail (Home, Discovery, Library
  // Recommended, and every hub on the Library/Discovery detail screens)
  // now reads `SettingsService.rowDensity` directly instead of the old
  // fixed `_tvFixedTargetCards = 7` constant — density 3 (the pref's
  // default) maps to exactly 7, so nothing visibly changes until the user
  // actually touches the new setting; 1 (most compact) -> 9, 5 (most
  // comfortable) -> 5.
  double _getTvCardWidth(double availableWidth, double leadingPadding, int rowDensity) =>
      GenericHubRow.tvPosterCardWidth(availableWidth, leadingPadding, rowDensity);

  // Original pre-BACKLOG-Y28 formula (density factor fixed at its default,
  // 3 -> targetCards 6, since TV rail density is no longer user-facing —
  // see `_getTvCardWidth`'s own doc) — kept exactly as it was for
  // thumbnail/wide-aspect rows (Continue Watching, a show's own Episodes
  // hub), which were never reported as needing to change.
  double _getTvWideCardWidth(double availableWidth, double leadingPadding) {
    final usableWidth = (availableWidth - (leadingPadding * 2)).clamp(1.0, double.infinity);
    return (usableWidth / 6.0).clamp(210.0, 340.0);
  }

  @override
  Widget build(BuildContext context) {
    final hasFocus = _rowController.hasFocusedItem;
    final isKeyboardMode = InputModeTracker.isKeyboardMode(context);
    final isTv = PlatformDetector.isTV();
    final leadingPadding = _leadingPaddingFor(isTv);
    // 2026-09-20: was fontWeight: isTv ? FontWeight.w700 : null — bold only
    // on TV. This is the one shared title style every hub row in the app
    // renders through (BACKLOG-Y2), including Discovery's "More Like This"
    // via HubSection — a real mobile screenshot report caught it sitting
    // directly under request_detail_screen.dart's own Cast title (already
    // fixed to bold-everywhere) and looking visibly lighter by comparison.
    // Matches media_detail_screen.dart's sectionTitleStyle exactly.
    //
    // BACKLOG-Y9 phase 3 follow-up (2026-09-20, real device report): a TV
    // rail's header has no scrim of its own — unlike the hero title above
    // it, which sits inside TvSpotlightBackground's own gradient — so its
    // contrast against the raw backdrop art depends entirely on where the
    // rail's live-measured height happens to land it. A rail positioned
    // over a bright patch of artwork (reported: a show's own key art)
    // could read as a genuinely missing header, not just low-contrast.
    // Same fix as the hero's own title text (below): a soft dark shadow
    // that holds up regardless of what's directly behind it.
    // BACKLOG-Y24 follow-up (2026-09-25, real device report — reiterated
    // after the peek-height fix alone wasn't enough): was 28, sized well
    // above the hero's own metadata text and taking up disproportionate
    // vertical budget for what's just a row label — user's own explicitly
    // requested direction to help both the "busy" TV screens and the
    // poster-row peek-budget problem `BACKLOG-Y24` flagged but didn't fix.
    // Follow-up (same day, second real device round): reduced again
    // (22->19) — direct comparison against Plex's own Android TV app
    // ("Continue Watching"/"Recently Added" row titles there sit close to
    // body-text weight, not a hero-level heading) showed this still read
    // noticeably larger than that reference.
    // Follow-up (2026-09-26, real device report): reduced again (19->16).
    // Follow-up (same day): reduced again by ~a quarter (16->12).
    // Follow-up (same day, x3): nudged back up slightly (12->14) — 12 read
    // as too small once seen live.
    final titleStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.bold,
      fontSize: isTv ? 14 : null,
      shadows: isTv ? [Shadow(color: Colors.black.withValues(alpha: 0.85), blurRadius: 10)] : null,
    );
    // BACKLOG-C15 (Depth Style): when one card in this row is focused,
    // every other card fades — the "sibling fade" half of the research
    // mockups (the pop-out-focus-scale/glow half already existed via
    // FocusableWrapper/FocusTheme). Gated on cardElevated (true for both
    // Elevated and Glass, false only for Flat) rather than frostedGlass —
    // per direct user feedback (2026-09-19, real TV testing), the dim
    // reads as a depth/pop-out cue independent of the blur, so Elevated
    // should get it too, not just Glass. Reuses this existing token rather
    // than adding a new one, since this row engine covers effectively
    // every card row in the app (BACKLOG-Y2) — the single choke point
    // this needs.
    // Off on the reduced effects tier (a 2 GB TV box), like the focus glow: fading every other
    // card makes the row stutter there (SP-12).
    final siblingFadeEnabled = tokens(context).cardElevated && !DevicePerformance.isReduced;
    final headerTappable = _effectiveTrailing == HubRowTrailing.viewAll;

    return Padding(
      // Smaller TV rows (Social, a scrob profile) keep a smaller gap below them too.
      padding: EdgeInsets.only(
        bottom: isTv && !widget.inset ? (widget.tvCardScale < 1 ? 12 : TvLayoutConstants.shelfVerticalGap) : 0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row header (NOT focusable - titles should not be focusable)
          Padding(
            padding: widget.inset
                ? EdgeInsets.symmetric(vertical: isTv ? 4 : 2)
                : EdgeInsets.fromLTRB(leadingPadding - 4, isTv ? 4 : 2, 8, isTv ? 6 : 2),
            child: ExcludeFocus(
              child: InkWell(
                mouseCursor: headerTappable ? SystemMouseCursors.click : MouseCursor.defer,
                onTap: headerTappable ? _viewAllAction : null,
                borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                child: Padding(
                  padding: widget.inset
                      ? const EdgeInsets.symmetric(vertical: 2)
                      : const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(
                        widget.icon,
                        fill: 1,
                        size: isTv ? 15 : null,
                        shadows: isTv ? [Shadow(color: Colors.black.withValues(alpha: 0.85), blurRadius: 10)] : null,
                      ),
                      SizedBox(width: isTv ? 8 : 8),
                      Flexible(
                        child: Text(widget.title, style: titleStyle, overflow: TextOverflow.ellipsis, maxLines: 1),
                      ),
                      if (widget.showServerName && widget.serverName != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '•',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.7),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          widget.serverName!,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                      if (headerTappable && !isKeyboardMode) ...[
                        const SizedBox(width: 4),
                        AppIcon(Symbols.chevron_right_rounded, fill: 1, size: isTv ? 20 : 20),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // A row whose load failed has no cards but still shows its retry
          // tile (UI-31): before, it fell to the "no items" line below.
          if (_items.isNotEmpty || _effectiveTrailing == HubRowTrailing.error)
            Focus(
              focusNode: _rowController.focusNode,
              onKeyEvent: _handleKeyEvent,
              child: SettingsBuilder(
                prefs: const [
                  SettingsService.libraryDensity,
                  SettingsService.rowDensity,
                  SettingsService.episodePosterMode,
                ],
                builder: (context) => LayoutBuilder(
                  builder: (context, constraints) {
                    final svc = SettingsService.instanceOrNull;
                    if (svc == null) return const SizedBox.shrink();

                    final episodePosterMode = svc.read(SettingsService.episodePosterMode);

                    final wideCheck = widget.usesWideAspectRatio;
                    final hasEpisodes = wideCheck != null && _items.any(wideCheck);
                    final hasNonEpisodes = wideCheck == null || _items.any((item) => !wideCheck(item));

                    final isMixedHub = hasEpisodes && hasNonEpisodes;
                    final isEpisodeOnlyHub = hasEpisodes && !hasNonEpisodes;

                    // Use 16:9 for episode-only rows OR mixed rows (with episode thumbnail mode)
                    // — or unconditionally when a caller already knows its
                    // content is inherently landscape (BACKLOG-Y28 follow-up,
                    // 2026-09-30, explicit user direction: chip/genre-studio
                    // tiles should match Continue Watching's own wide card
                    // size, not a fixed size, and shouldn't depend on the
                    // user's unrelated episode-poster-mode setting).
                    final useWideLayout =
                        widget.forceWideAspectRatio ||
                        (episodePosterMode == EpisodePosterMode.episodeThumbnail && (isEpisodeOnlyHub || isMixedHub));

                    // BACKLOG-Y28 follow-up: poster-aspect and thumbnail/
                    // wide-aspect rows now use two different TV formulas —
                    // see _getTvCardWidth/_getTvWideCardWidth's own docs for
                    // why (only posters were reported as needing to shrink).
                    final baseCardWidth = isTv
                        ? (useWideLayout
                                  ? _getTvWideCardWidth(constraints.maxWidth, leadingPadding)
                                  : _getTvCardWidth(
                                      constraints.maxWidth,
                                      leadingPadding,
                                      svc.read(SettingsService.rowDensity),
                                    )) *
                              widget.tvCardScale
                        : GridSizeCalculator.getCellWidth(
                            constraints.maxWidth,
                            context,
                            svc.read(SettingsService.libraryDensity),
                          );

                    const wideCardMultiplier = 1.5;
                    final computedCardWidth = useWideLayout ? baseCardWidth * wideCardMultiplier : baseCardWidth;
                    final posterWidth = computedCardWidth - 6; // 3px padding on each side
                    final computedPosterHeight = widget.squareCards
                        ? posterWidth
                        : useWideLayout
                        ? posterWidth *
                              (9 / 16) // 16:9 for wide layout
                        : posterWidth * 1.5; // 2:3 for poster layout

                    // cardWidthOverride/cardHeightOverride bypass all of the
                    // above outright — a caller that already knows its
                    // exact size wants no further adjustment applied.
                    final cardWidth = widget.cardWidthOverride ?? computedCardWidth;
                    final posterHeight = widget.cardHeightOverride ?? computedPosterHeight;

                    // BACKLOG-Y28 follow-up (2026-09-26, real device
                    // report): was 48 — the caption's own text is smaller
                    // now (see media_card.dart's TV caption scaling), so
                    // this reservation no longer needs to be as tall;
                    // tightened to reclaim some of the perceived gap
                    // between one row's cards and the next row's header.
                    //
                    // Feature 45 step 2: a person (square) row on phone/
                    // desktop carries two caption lines (name + role) at
                    // full text size — 58, what the detail screen's old
                    // hand-built cast row reserved.
                    // TV rows drawn smaller than full page size (Home, Social, detail pages) keep less
                    // room around the cards, so the space between rows shrinks with the cards (it was
                    // fixed, and read as a big gap between rows on a TV).
                    final compactTv = isTv && widget.tvCardScale < 1;
                    // TV and desktop also leave room for the focus ring between poster and title
                    // (MediaCard's caption gap).
                    final ringRoom = PlatformDetector.isMobile(context) ? 0 : FocusTheme.ringExtent.ceil();
                    final captionBudget = widget.showsCaption
                        ? (isTv ? (compactTv ? 34 : 40) : (widget.squareCards ? 58 : 33)) + ringRoom
                        : 0;
                    // Focus pop-out Medium and Large (Feature 75): wider gaps so a grown poster
                    // never runs under the next card, and room above and below it (the poster grows,
                    // its title moves down by the same amount in MediaCard). Zero on Small.
                    final popRoomX = FocusTheme.popOutRoom(cardWidth).ceilToDouble();
                    final popRoomY = FocusTheme.popOutRoom(posterHeight).ceilToDouble();
                    final itemPadding = (widget.itemHorizontalPadding != null
                        ? EdgeInsets.symmetric(horizontal: widget.itemHorizontalPadding! + popRoomX / 2)
                        : (widget.inset
                              ? EdgeInsets.only(right: 4 + popRoomX)
                              : EdgeInsets.symmetric(horizontal: 2 + popRoomX / 2)));
                    final containerHeight = posterHeight + captionBudget + 2 * popRoomY;
                    final focusBorderWidth = FocusTheme.focusBorderWidth;
                    final focusExtra = focusBorderWidth * 2; // border on both sides
                    _itemExtent = cardWidth + focusExtra + 4 + popRoomX;

                    // Everything the card closures capture; a change flushes
                    // the memo so cached cards can't carry stale geometry.
                    final cardEpoch = (
                      cardWidth,
                      posterHeight,
                      useWideLayout,
                      isMixedHub,
                      isKeyboardMode,
                      widget.inset,
                      widget.cardEpochExtra,
                    );

                    return SizedBox(
                      height:
                          containerHeight +
                          focusExtra +
                          (isTv ? (compactTv ? 6 : 12) : 4), // extra for scale + border top/bottom
                      child: HorizontalScrollWithArrows(
                        controller: _scrollController,
                        builder: (scrollController) => ListView.builder(
                          // Inert on media lists (no keep-alive clients): dropping the
                          // per-child wrappers shrinks build + semantics work per item.
                          addAutomaticKeepAlives: false,
                          addSemanticIndexes: false,
                          controller: scrollController,
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          // On touch, don't pre-inflate off-screen cards when a row
                          // enters the viewport — the default 250px realizes 2+ extra
                          // cards per side in the same frame, fattening the row-entry
                          // spike. Cards inflate as they scroll in instead (a few ms
                          // each). TV keeps the default: d-pad animateTo benefits from
                          // the prefetch and TV rows inflate via the focus path anyway.
                          scrollCacheExtent: isTv ? null : const ScrollCacheExtent.pixels(0),
                          padding:
                              (widget.inset
                                      ? EdgeInsets.symmetric(vertical: isTv ? (compactTv ? 3 : 6) : 2)
                                      : EdgeInsets.symmetric(
                                          horizontal: isTv ? leadingPadding : 8,
                                          vertical: isTv ? (compactTv ? 3 : 6) : 2,
                                        ))
                                  .add(EdgeInsets.only(top: popRoomY)),
                          // The trailing View All / loading / retry tile shows
                          // on touch too (user, 2026-10-17 — it used to be
                          // D-pad only, leaving touch with just the title's
                          // chevron).
                          itemCount: _totalItemCount,
                          itemBuilder: (context, index) {
                            final isItemFocused = hasFocus && index == _rowController.focusedIndex;
                            final siblingDimmed = siblingFadeEnabled && hasFocus && !isItemFocused;

                            if (index == _items.length) {
                              final trailing = _effectiveTrailing;
                              return Padding(
                                key: _itemKeyFor(index),
                                padding: itemPadding.copyWith(bottom: captionBudget.toDouble()),
                                child: AnimatedOpacity(
                                  opacity: siblingDimmed ? _siblingFadeOpacity : 1.0,
                                  duration: FocusTheme.getAnimationDuration(context),
                                  curve: Curves.easeOutCubic,
                                  child: FocusBuilders.buildLockedFocusWrapper(
                                    context: context,
                                    isFocused: isItemFocused,
                                    onTap: trailing == HubRowTrailing.loading
                                        ? null
                                        : () {
                                            _onItemTapped(index);
                                            if (trailing == HubRowTrailing.error) {
                                              widget.onRetryTrailing?.call();
                                            } else {
                                              _viewAllAction?.call();
                                            }
                                          },
                                    useFocusGlow: widget.useFocusGlow,
                                    child: SizedBox(
                                      // BACKLOG-Y28 follow-up (2026-09-26,
                                      // real device report): was a flat 118
                                      // regardless of the row's own card
                                      // size — once poster cards shrank
                                      // (see _getTvCardWidth), this tile
                                      // read as oversized and inconsistent
                                      // next to them. Matches the row's
                                      // real card width now.
                                      width: isTv ? cardWidth : 80,
                                      // Poster height when the row has
                                      // captions (the bottom padding above
                                      // keeps it off the caption band), so
                                      // it lines up with the posters
                                      // (Feature 44 TV, 2026-10-17).
                                      height: widget.showsCaption ? posterHeight : posterHeight + captionBudget - 10,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          // A faded accent fill — real
                                          // device report: the tile didn't
                                          // read as obviously clickable
                                          // next to plain poster art.
                                          color: isTv
                                              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14)
                                              : null,
                                          borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                                        ),
                                        child: Center(child: _buildTrailingTile(context, trailing, isTv: isTv)),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }

                            final item = _items[index];

                            final cached = _cardMemo.tryGet(
                              index,
                              item,
                              epoch: cardEpoch,
                              salt: (isItemFocused, siblingDimmed),
                            );
                            if (cached != null) return cached;
                            // Budget fresh inflations while an enclosing
                            // scrollable is moving (rows enter on the parent's
                            // vertical scroll); skeletons upgrade a frame
                            // later. Keyboard mode is exempt — skeletons
                            // aren't focus targets.
                            if (!isKeyboardMode &&
                                CardInflationBudget.isScrollingContext(context) &&
                                !CardInflationBudget.tryTake()) {
                              scheduleSkeletonUpgrade();
                              return Padding(
                                padding: itemPadding,
                                child: SizedBox(width: cardWidth, child: const SkeletonMediaCard()),
                              );
                            }
                            return _cardMemo.widgetFor(
                              index,
                              item,
                              epoch: cardEpoch,
                              // Focus moves only rebuild the affected indices
                              // instead of the whole realized row — folding
                              // siblingDimmed in here means that stays true
                              // for a focus move *within* the row (every
                              // other index's dim state is unchanged), while
                              // focus entering/leaving the row (which flips
                              // every non-focused index's dim state at once)
                              // still invalidates them all correctly.
                              salt: (isItemFocused, siblingDimmed),
                              build: () => Padding(
                                key: _itemKeyFor(index),
                                padding: itemPadding,
                                child: AnimatedOpacity(
                                  opacity: siblingDimmed ? _siblingFadeOpacity : 1.0,
                                  duration: FocusTheme.getAnimationDuration(context),
                                  curve: Curves.easeOutCubic,
                                  child: FocusBuilders.buildLockedFocusWrapper(
                                    context: context,
                                    isFocused: isItemFocused,
                                    // Pointer/touch taps never reach these: a well-behaved
                                    // cardBuilder's own tap region is deeper in the tree
                                    // and always wins the gesture arena. Passing null lets
                                    // the wrapper collapse to the bare card outside
                                    // keyboard mode instead of building a second dead
                                    // gesture-detector stack per card.
                                    onTap: isKeyboardMode ? () => _onItemTapped(index) : null,
                                    onLongPress: isKeyboardMode ? () => widget.onLongPress?.call(item, index) : null,
                                    useFocusGlow: widget.useFocusGlow,
                                    // BACKLOG-Y37 follow-up (2026-10-04, real-device report): without an
                                    // explicit size the glow overlay anchors to this whole wrapper (poster
                                    // + caption text below it, since cardBuilder's child includes both),
                                    // so the glow visibly bled onto the title text. Scope it to just the
                                    // poster, matching the focus border's own poster-only scoping.
                                    glowSize: widget.useFocusGlow ? Size(cardWidth, posterHeight) : null,
                                    focusScale: widget.focusScale,
                                    // Avatar rows (people, cast) draw their own circular ring, and
                                    // their glow must be a circle too: a rounded square left a dark
                                    // square around the circle (Windows test feedback, 2026-10-23).
                                    delegateFocusBorder: widget.delegateFocusBorder || widget.squareCards,
                                    borderRadius:
                                        widget.focusBorderRadius ??
                                        (widget.squareCards ? cardWidth / 2 : FocusTheme.defaultBorderRadius),
                                    child: widget.cardBuilder(
                                      context,
                                      item,
                                      index: index,
                                      width: cardWidth,
                                      height: posterHeight,
                                      isMixedHub: isMixedHub,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            )
          else
            Padding(
              padding: widget.inset
                  ? const EdgeInsets.symmetric(vertical: 8)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                widget.emptyMessage ?? t.messages.noItemsAvailable,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey),
              ),
            ),
        ],
      ),
    );
  }

  void _onItemTapped(int index) {
    if (_totalItemCount == 0) return;
    _rowController.requestFocusAt(
      index,
      itemCount: _totalItemCount,
      onChanged: () {
        setState(() {});
        _notifyFocusedItemChanged();
        _scrollToIndex(_rowController.focusedIndex);
      },
    );
  }
}
