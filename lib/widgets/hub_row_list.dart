import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;

import '../media/media_hub.dart';
import '../media/media_item.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../utils/layout_constants.dart';
import '../utils/platform_detector.dart';
import 'generic_hub_row.dart';
import 'hub_section.dart';

/// Shared vertical hub-row orchestrator (BACKLOG-Y9 phase 1) — the missing
/// piece between [HubSection]'s own row-level locked focus (already shared
/// by every platform via `GenericHubRow`/`LockedFocusRowController`) and a
/// full screen's *list* of hubs stacked vertically. Replaces two previously
/// separate, hand-rolled patterns with one:
/// - Desktop/Mobile screens used to hand-roll a `GlobalKey<HubSectionState>`
///   list plus their own `onVerticalNavigation` chaining function per screen
///   (see `media_detail_screen.dart`'s pre-Y9 `_relatedHubKeys`/
///   `_handleRelatedHubNavigation` — now migrated onto this widget).
/// - `TvBrowseRail` hand-rolled its own `_hubIndex`/`_focusModel` state for
///   the same "one active hub, arrow keys move between hubs" behavior,
///   never using `LockedFocusRowController` at all — a real, confirmed
///   duplication (BACKLOG-Y9's deep-dive).
///
/// [spotlight] toggles the one genuinely TV-specific *visual* pattern this
/// widget supports (BACKLOG-Y9's own finding: TV's difference from Desktop
/// is a rendering choice, not a navigation requirement) — a fixed-height
/// viewport showing only the active hub in full, plus a peek of the next
/// hub below, auto-scrolling and dimming inactive hubs as the active hub
/// changes. With [spotlight] false (Desktop/Mobile's default, and every
/// caller until BACKLOG-Y9 phase 3 migrates a TV screen onto this), every
/// hub renders at full height in normal document flow — identical to what
/// callers hand-built directly before.
///
/// SP-01 (BACKLOG-AB14): only rows near the screen are built, so the posters
/// you can see don't wait behind rows you can't, and a 2 GB TV box decodes
/// the 25-30 posters on screen rather than every row's. In [spotlight] mode
/// the active row and two either side are built; elsewhere the rows within
/// half a screen of what's visible in the enclosing scroll view (kept until
/// they're a screen and a half away). A row that isn't built is a blank box
/// of its last measured height, so nothing moves. Always built: the active
/// row, the last focused row, and rows with an embedded section (comments,
/// which [hubSkipsFocus] asks about). Focusing or jumping to a row builds it
/// first. A list that isn't in a vertical scroll view builds every row.
class HubRowList extends StatefulWidget {
  final List<MediaHub> hubs;
  final IconData Function(MediaHub hub, int index) iconForHub;

  final bool inset;
  final bool showServerName;

  /// See [HubSection.showsCaption]. `true` (every caller before
  /// BACKLOG-Y28) keeps today's behavior — passed straight through to
  /// every hub in this list uniformly (unlike `episodePosterModeForHub`,
  /// this isn't per-hub since a caller wants one consistent look across
  /// its whole rail, not a mix).
  final bool showsCaption;

  /// See [HubSection.genreBackdropBuilder]. Applied uniformly like
  /// [showsCaption] — a screen has at most one genre hub in its rail, so
  /// this doesn't need to be per-hub.
  final WidgetBuilder? genreBackdropBuilder;

  /// See [HubSection.embeddedSectionBuilder]. Resolved once per hub
  /// (`null` for every ordinary hub) — mirrors [episodePosterModeForHub]'s
  /// per-hub-function shape.
  final Widget Function(BuildContext context, VoidCallback onNavigateUp, VoidCallback onNavigateDown)? Function(
    MediaHub hub,
  )?
  embeddedSectionBuilderForHub;

  /// See [HubSection.embeddedFocusFirst]. Resolved once per hub, same
  /// shape as [embeddedSectionBuilderForHub].
  final VoidCallback? Function(MediaHub hub)? embeddedFocusFirstForHub;
  final void Function(String)? onRefresh;
  final ValueChanged<MediaItem>? onFocusedItemChanged;
  final void Function(MediaHub hub, int index)? onActiveHubChanged;
  final void Function()? onRemoveFromContinueWatching;
  final bool Function(MediaHub hub)? isContinueWatchingHub;
  final bool Function(MediaHub hub)? usesContinueWatchingAction;

  /// Called when the user presses Up while the first hub is active — the
  /// list has no "previous" hub of its own to move to. Mirrors
  /// [HubSection.onNavigateUp]'s boundary-escape role, one level up.
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateToSidebar;
  final VoidCallback? onBack;

  /// A hub with nothing to focus right now (UI-08: the comments section on
  /// TV with no comments): Up and Down step over it, and [HubRowListState.jumpToHub]
  /// leaves focus where it is. Asked at the moment of moving, so a hub that
  /// fills in later is reachable again.
  final bool Function(MediaHub hub)? hubSkipsFocus;

  /// TV's spotlight/peek/dim viewport (see class doc). Off by default.
  final bool spotlight;

  /// Phone/desktop only: the gap between rows, in place of the default 8.
  /// Library's Recommended tab passes 0 to keep its rows flush, the same as
  /// Discovery's (Feature 45 — Discovery must match Library exactly).
  final double? rowGap;

  /// [spotlight] only — reports the real, measured viewport height
  /// whenever it changes (initial layout, and every active-hub switch,
  /// since different hubs can measure different heights). A caller that
  /// needs to reserve space above this list (e.g. a TV spotlight
  /// background's safe content area) should use this instead of a guessed
  /// constant — a hardcoded height guess here caused a real, twice-found
  /// bug class this session (content overlapping a rail whose actual
  /// height didn't match the guess). Before the first report arrives, a
  /// caller should default to [spotlightFallbackHeight] — the same
  /// pre-measurement value this widget uses internally, so both sides
  /// agree without duplicating the number.
  final ValueChanged<double>? onHeightChanged;

  /// See [onHeightChanged].
  static const double spotlightFallbackHeight = HubRowListState._spotlightFallbackHeight;

  /// The fixed height reported (and actually rendered) whenever there's
  /// more than one hub — see [HubRowListState._spotlightViewportHeight]'s
  /// own doc for why this replaced a per-active-hub measurement.
  static const double spotlightViewportHeight = HubRowListState._spotlightViewportHeight;

  /// See [GenericHubRow.tvCardScale] — passed straight through every hub's
  /// [HubSection]. No effect off TV.
  final double tvCardScale;

  /// Same callback as [onFocusedItemChanged], plus which hub the item
  /// belongs to — for a caller that needs both (BACKLOG-Y9 phase 3.2: a TV
  /// season hub triggers its next episode page when focus reaches its last
  /// item, which needs to know *which* season/hub, not just the item).
  final void Function(MediaHub hub, MediaItem item)? onFocusedHubItemChanged;

  /// Checked before the default item navigation — see
  /// [GenericHubRow.onActivateOverride]. Return `true` to say "handled,
  /// don't navigate"; `false` falls through to the default.
  final FutureOr<bool> Function(MediaHub hub, MediaItem item)? onActivateItem;

  /// See [HubSection.onViewAllOverride], resolved per hub (null = default).
  final VoidCallback? Function(MediaHub hub)? onViewAllForHub;

  /// Per-hub trailing-slot state — see [GenericHubRow.trailing]. Called
  /// once per hub per build; `null` (the function itself, or its return
  /// value) means that hub uses [GenericHubRow]'s own default (its
  /// `hasMore`-driven "View All" tile or nothing).
  final HubRowTrailing? Function(MediaHub hub)? trailingForHub;

  /// See [GenericHubRow.onRetryTrailing] — called for whichever hub's
  /// trailing slot was activated while in [HubRowTrailing.error].
  final void Function(MediaHub hub)? onRetryHub;

  /// Per-hub override of the wide/tall aspect-ratio check — see
  /// [HubSection.episodePosterModeOverride]. `null` (the function itself,
  /// or its return value) keeps that hub reading the global setting.
  final EpisodePosterMode? Function(MediaHub hub)? episodePosterModeForHub;

  /// Focuses a specific hub+item on first focus (or after [resetToTop]),
  /// instead of always starting at hub 0 — BACKLOG-Y9 phase 3.2: a TV
  /// detail screen wants to land on the selected season / on-deck episode,
  /// not always the first hub. Matched by [MediaHub.id]/[MediaItem.id];
  /// either or both may be null. Ignored once the caller has moved focus
  /// within this list at least once, same as `TvBrowseRail`'s own
  /// `initialHubId`/`initialItemId` — see [resetToTop] to force it again.
  final String? initialHubId;
  final String? initialItemId;

  /// Per-hub "load the rest of this hub" callback — see
  /// [HubSection.loadMoreItems]'s own doc (used by the pushed
  /// row grid (`CategoryBrowseScreen`) a hub's "View All" tile opens, not
  /// by this list itself). `null` (the function, or its return value for a
  /// hub) lets View All page that hub in from its server, the default for
  /// library rows.
  final Future<List<MediaItem>> Function()? Function(MediaHub hub)? loadMoreItemsForHub;

  /// BACKLOG-AA39: whether a hub is cut to the row length — see
  /// [GenericHubRow.limitItems]. Null (or true) for every hub but a season's
  /// episode list.
  final bool Function(MediaHub hub)? limitItemsForHub;

  const HubRowList({
    super.key,
    required this.hubs,
    required this.iconForHub,
    this.inset = false,
    this.showServerName = false,
    this.showsCaption = true,
    this.genreBackdropBuilder,
    this.embeddedSectionBuilderForHub,
    this.embeddedFocusFirstForHub,
    this.onRefresh,
    this.onFocusedItemChanged,
    this.onActiveHubChanged,
    this.onRemoveFromContinueWatching,
    this.isContinueWatchingHub,
    this.usesContinueWatchingAction,
    this.tvCardScale = 1.0,
    this.onFocusedHubItemChanged,
    this.onActivateItem,
    this.onViewAllForHub,
    this.trailingForHub,
    this.onRetryHub,
    this.episodePosterModeForHub,
    this.initialHubId,
    this.initialItemId,
    this.onNavigateUp,
    this.hubSkipsFocus,
    this.onNavigateToSidebar,
    this.onBack,
    this.spotlight = false,
    this.rowGap,
    this.onHeightChanged,
    this.loadMoreItemsForHub,
    this.limitItemsForHub,
  });

  @override
  State<HubRowList> createState() => HubRowListState();
}

/// Public so callers can reach [requestFocusAtStart] via a `GlobalKey`,
/// same convention every row/list widget in this app uses.
class HubRowListState extends State<HubRowList> {
  // Matches TvBrowseRail's own inactive-hub dim strength
  // (`_inactiveHubDimAlpha`) as a starting point — not yet tuned against a
  // real TV screen (no spotlight consumer exists until phase 3), so revisit
  // this during that phase's real-device verification pass rather than
  // trusting it sight-unseen.
  static const double _inactiveDimOpacity = 0.7;

  // BACKLOG-Y28 follow-up (2026-09-27, real device report): the spotlight
  // box's height used to be `measuredActiveHeight + a flat peek constant`
  // — so the whole box resized every time focus moved between a short row
  // (Continue Watching's 16:9 thumbnails) and a tall one (every poster
  // row): a poster row peeked from a short active row only ever showed a
  // sliver of itself (visibly "cut off halfway"), and focusing a tall
  // poster row made the whole box balloon, pushing hubs further down the
  // list toward the screen's bottom edge. Both symptoms were the same
  // root cause — viewport size tracking whichever row happens to be
  // focused, rather than staying stable. Replaced with one fixed height
  // below ([_spotlightViewportHeight]) — a short active row simply leaves
  // more of that fixed box for the next hub's peek, a tall one leaves
  // less, and the peek amount falls out naturally instead of being a
  // separately-tuned constant layered on top of a moving target.

  // BACKLOG-Y28 follow-up (2026-09-27): the spotlight box's total height
  // is now this ONE fixed value, regardless of which hub is active or
  // what kind of cards it renders — replacing
  // `measuredActiveHeight + peek`. A short (thumbnail) active row simply
  // leaves more of this fixed box for the next hub's peek; a tall
  // (poster) active row leaves less — the peek amount now falls out
  // naturally from the row's own real height instead of being a
  // separately-tuned constant layered on top of a moving target. Sized
  // generously against the same "poster + header, no caption" real-device
  // figure `_spotlightFallbackHeight` was tuned from (see that field's own
  // doc — this is deliberately a little larger, since undersizing here
  // clips the peek and oversizing only ever costs a little empty space
  // below a short row, not a visible bug).
  static const double _spotlightViewportHeight = 560.0;

  // Matches TvBrowseRailLayout.horizontalInsetForScale's value and formula
  // exactly — same duplication reasoning as _peekHeightForScale. In
  // spotlight mode this is the ONE left inset every hub uses (each
  // HubSection is forced `inset: true`, its own leading padding zeroed
  // out) — real device report (2026-09-20, library_recommended_tab.dart):
  // GenericHubRow's own default non-inset TV leading padding
  // (TvLayoutConstants.shelfHorizontalInset, a fixed 56) doesn't match
  // this value, so the rail's cards sat noticeably right of the hero's
  // title/overview text above them — the same "two formulas for what
  // should be one left edge" bug already found and fixed once for
  // Discovery's TV hero (0.52.0+200), recurring here because the new
  // shared engine never had a reason to know about this specific alignment
  // contract before spotlight mode existed.
  static double _horizontalInsetForScale(double scale) => (24 * scale).clamp(18.0, 40.0);

  // First-frame estimate before a real section has been measured, so the
  // spotlight viewport doesn't visibly pop once measurement lands. Was 260
  // — a guess made before any real TV card had ever rendered through this
  // widget; a real device report (2026-09-20, library_recommended_tab.dart)
  // showed a real row (poster + caption + header + focus decoration) runs
  // notably taller, closer to ~450-500 at scale 1.0. Underestimating here
  // isn't just a cosmetic pop — a caller sizing a background's safe area
  // off this value (see [HubRowList.onHeightChanged]) could under-reserve
  // space for exactly one frame before the real measurement corrects it.
  static const double _spotlightFallbackHeight = 460;

  late List<GlobalKey<HubSectionState>> _hubKeys;

  // Keyed by hub (its id, plus an occurrence count for repeats), not by
  // position: a hub arriving or leaving must not rebuild the others, or the
  // row holding focus is recreated and focus is lost (Feature 49 TV,
  // 2026-10-17: landing rows load one by one).
  final Map<String, GlobalKey<HubSectionState>> _hubKeysById = {};
  final Map<String, GlobalKey> _sectionKeysById = {};
  List<String> _hubIds = const [];

  // SP-01: rows built near the screen only (see the class doc).
  static const int _spotlightRowWindow = 2;
  static const double _buildMarginViewports = 0.5;
  static const double _keepMarginViewports = 1.5;
  static const int _rowsBeforeFirstLayout = 3;
  static const double _fallbackRowHeight = 300;

  /// Each row's last measured height, by hub id: an unbuilt row keeps it.
  final Map<String, double> _rowHeights = {};

  /// Rows near the visible part of the enclosing scroll view (not [spotlight]).
  Set<String> _nearRows = const {};
  bool _nearKnown = false;
  ScrollPosition? _scrollPosition;

  /// The row focus was last in, kept built while it's off screen.
  String? _focusedHubId;

  /// Ids of the rows the last build built.
  Set<String> _builtIds = const {};
  bool _afterFrameScheduled = false;

  static List<String> _idsOf(List<MediaHub> hubs) {
    final seen = <String, int>{};
    return [for (final hub in hubs) '${hub.id}#${seen.update(hub.id, (n) => n + 1, ifAbsent: () => 0)}'];
  }

  void _syncHubKeys() {
    _hubIds = _idsOf(widget.hubs);
    final live = _hubIds.toSet();
    _hubKeysById.removeWhere((id, _) => !live.contains(id));
    _sectionKeysById.removeWhere((id, _) => !live.contains(id));
    _hubKeys = [for (final id in _hubIds) _hubKeysById.putIfAbsent(id, GlobalKey<HubSectionState>.new)];
  }

  int _activeIndex = 0;
  double? _measuredActiveHeight;
  bool _hasAppliedInitialFocus = false;

  // Real-device report (2026-09-22): the active hub's own row title (e.g.
  // "Season 6") could read as entirely missing — confirmed via a render-
  // tree dump (`ext.flutter.debugDumpRenderTree`) that it wasn't actually
  // missing: the spotlight viewport's `_RenderSingleChildViewport` had
  // scrolled to `offset: Offset(0.0, -672.0)` while the active hub's entry
  // actually started at Y=560 in the unscrolled column — an ~112px
  // overshoot, more than enough to scroll the ~52-84px-tall title header
  // out of the clipped viewport while the row of cards below it (which
  // still fits) stayed visible. Root cause: `Scrollable.ensureVisible`
  // computes its target once, at the moment it's called — if that lands
  // before a preceding hub or the active hub itself has finished loading
  // its final size, the target goes stale once layout settles, and nothing
  // ever re-corrects it afterward.
  //
  // Fixed by not trusting a single `ensureVisible` call at all: a
  // dedicated controller (no ambient `PrimaryScrollController` inheritance
  // — `SingleChildScrollView` defaults to `primary: true` for a vertical
  // scroll view when given none) plus a direct, idempotent offset
  // recalculation (`_correctScrollOffset`, using the same
  // `RenderAbstractViewport.getOffsetToReveal` math `ensureVisible` uses
  // internally, just re-run every time layout could have shifted) that
  // jumps — no animation, so no new staleness window — straight to the
  // correct offset whenever it's out of sync, regardless of which hub is
  // active or what caused the drift.
  final ScrollController _spotlightScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _syncHubKeys();
    if (widget.spotlight) _scheduleMeasure();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (!identical(position, _scrollPosition)) {
      _scrollPosition?.removeListener(_scheduleAfterFrame);
      _scrollPosition = position;
      position?.addListener(_scheduleAfterFrame);
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_scheduleAfterFrame);
    _spotlightScrollController.dispose();
    super.dispose();
  }

  bool _isRowBuilt(int index) {
    final id = _hubIds[index];
    if (index == _activeIndex || id == _focusedHubId) return true;
    if (widget.embeddedSectionBuilderForHub?.call(widget.hubs[index]) != null) return true;
    if (widget.spotlight) return (index - _activeIndex).abs() <= _spotlightRowWindow;
    if (_scrollPosition == null) return true;
    if (!_nearKnown) return index < _rowsBeforeFirstLayout;
    return _nearRows.contains(id);
  }

  double _placeholderHeight(int index) {
    final measured = _rowHeights[_hubIds[index]];
    if (measured != null) return measured;
    final known = _rowHeights.values.where((h) => h > 0);
    return known.isEmpty ? _fallbackRowHeight : known.average;
  }

  void _scheduleAfterFrame() {
    if (_afterFrameScheduled) return;
    _afterFrameScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _afterFrameScheduled = false;
      if (mounted) _afterFrame();
    });
  }

  /// After layout: remember the built rows' heights, then (outside spotlight
  /// mode) work out which rows are near the visible part of the scroll view.
  void _afterFrame() {
    for (var i = 0; i < _hubIds.length; i++) {
      if (!_builtIds.contains(_hubIds[i])) continue;
      final box = _sectionKeyFor(i).currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) _rowHeights[_hubIds[i]] = box.size.height;
    }
    final position = _scrollPosition;
    if (widget.spotlight || position == null || !position.hasPixels || !position.hasViewportDimension) return;
    final viewportHeight = position.viewportDimension;
    final top = position.pixels;
    final near = <String>{};
    for (var i = 0; i < _hubIds.length; i++) {
      final id = _hubIds[i];
      final box = _sectionKeyFor(i).currentContext?.findRenderObject();
      final viewport = box is RenderBox && box.attached && box.hasSize ? RenderAbstractViewport.maybeOf(box) : null;
      if (box is! RenderBox || viewport == null) {
        if (_nearRows.contains(id) || !_nearKnown) near.add(id);
        continue;
      }
      final rowTop = viewport.getOffsetToReveal(box, 0.0).offset;
      final rowBottom = rowTop + box.size.height;
      final margin = viewportHeight * (_nearRows.contains(id) ? _keepMarginViewports : _buildMarginViewports);
      if (rowBottom >= top - margin && rowTop <= top + viewportHeight + margin) near.add(id);
    }
    if (!_nearKnown || !const SetEquality<String>().equals(near, _nearRows)) {
      setState(() {
        _nearRows = near;
        _nearKnown = true;
      });
    }
  }

  /// [focus] on the row at [index], building it first when it isn't (SP-01).
  void _whenRowBuilt(int index, void Function(HubSectionState row) focus) {
    final key = _hubKeys[index];
    final row = key.currentState;
    if (row != null) {
      focus(row);
      return;
    }
    // The caller's setState (active row) builds it in the next frame.
    if (mounted) setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final built = key.currentState;
      if (built == null) {
        appLogger.i('HubRowList: row $index not built yet, focus request dropped');
        return;
      }
      focus(built);
    });
  }

  /// See the doc on [_spotlightScrollController] for the full story. Safe
  /// to call any time layout could have shifted — a no-op (besides the
  /// RenderBox lookup) when the current offset is already correct.
  void _correctScrollOffset() {
    if (!widget.spotlight || !_spotlightScrollController.hasClients) return;
    if (_activeIndex < 0 || _activeIndex >= _hubKeys.length) return;
    final activeCtx = _sectionKeyFor(_activeIndex).currentContext;
    final renderObject = activeCtx?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;
    final viewport = RenderAbstractViewport.maybeOf(renderObject);
    if (viewport == null) return;
    final position = _spotlightScrollController.position;
    final target = viewport
        .getOffsetToReveal(renderObject, 0.0)
        .offset
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() > 0.5) {
      _spotlightScrollController.jumpTo(target);
    }
  }

  @override
  void didUpdateWidget(HubRowList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = _idsOf(widget.hubs);
    if (!const ListEquality<String>().equals(ids, _hubIds)) {
      // Stay on the same hub if it's still there (rows added above it shift
      // its index) - but only once the viewer has been in the list. Before
      // that, a row that loads late above the others (Cast on a Discovery
      // detail page, under Friends until it arrives) must become the shown
      // row, not stay hidden above the one that happened to load first.
      final activeId = _hasAppliedInitialFocus && _activeIndex < _hubIds.length ? _hubIds[_activeIndex] : null;
      _syncHubKeys();
      final kept = activeId == null ? (_hasAppliedInitialFocus ? -1 : 0) : _hubIds.indexOf(activeId);
      _activeIndex = kept >= 0 ? kept : (widget.hubs.isEmpty ? 0 : _activeIndex.clamp(0, widget.hubs.length - 1));
      _measuredActiveHeight = null;
      if (widget.spotlight) _scheduleMeasure();
    }
  }

  GlobalKey _sectionKeyFor(int index) => _sectionKeysById.putIfAbsent(_hubIds[index], GlobalKey.new);

  /// Focuses [initialHubId]/[initialItemId] if this is the first call (see
  /// their own doc), else the first hub's first item (BACKLOG-AA44) — the
  /// single entry point every caller of the old per-screen boilerplate used
  /// (`_relatedHubKeys.first.currentState?.requestFocusAtStart()`).
  void requestFocusAtStart() {
    if (_hubKeys.isEmpty) return;
    final hubIndex = _hasAppliedInitialFocus ? 0 : (_resolveInitialHubIndex() ?? 0);
    _hasAppliedInitialFocus = true;
    setState(() => _activeIndex = hubIndex);
    final itemIndex = _resolveInitialItemIndex(hubIndex);
    _whenRowBuilt(hubIndex, (row) {
      if (itemIndex != null) {
        row.requestFocusAt(itemIndex);
      } else {
        row.requestFocusAtStart();
      }
    });
    if (widget.spotlight) _scheduleMeasureAndScroll();
  }

  /// Forces [initialHubId]/[initialItemId] to apply again (or hub 0 if
  /// neither is set), as if this were the first focus — for a caller that
  /// wants a fresh top-of-list view discarding wherever the user last left
  /// it, e.g. returning from a related item's own detail screen. Matches
  /// `TvBrowseRail.resetToTop`'s own contract.
  void resetToTop() {
    _hasAppliedInitialFocus = false;
    requestFocusAtStart();
  }

  /// Gives real focus to whichever hub this list is currently "at" (at that
  /// hub's first item — BACKLOG-AA44 dropped the remembered item), without
  /// changing hub — for a caller that wants focus back on the row the rail
  /// was left on (e.g. focus returning to it after the user tabbed to an
  /// action button above it). Applies [initialHubId]/[initialItemId] only if nothing has
  /// been focused through this list yet at all — same first-time gate as
  /// [requestFocusAtStart], which by contrast always (re)starts at hub
  /// 0 on every call, the contract its original caller (BACKLOG-Y9 phase
  /// 1) needs.
  void requestFocus() {
    if (_hubKeys.isEmpty) return;
    if (!_hasAppliedInitialFocus) {
      requestFocusAtStart();
      return;
    }
    _whenRowBuilt(_activeIndex, (row) => row.requestFocusAtStart());
    if (widget.spotlight) _scheduleMeasureAndScroll();
  }

  /// See [GenericHubRowState.suppressSelectUntilKeyUp] — applies to whichever
  /// hub is currently active, since that's the only one that can be about to
  /// receive a select key event.
  void suppressSelectUntilKeyUp({ValueListenable<bool>? gestureSignal}) {
    if (_hubKeys.isEmpty || _activeIndex >= _hubKeys.length) return;
    _hubKeys[_activeIndex].currentState?.suppressSelectUntilKeyUp(gestureSignal: gestureSignal);
  }

  int? _resolveInitialHubIndex() {
    final id = widget.initialHubId;
    if (id == null) return null;
    final index = widget.hubs.indexWhere((hub) => hub.id == id);
    return index == -1 ? null : index;
  }

  int? _resolveInitialItemIndex(int hubIndex) {
    final id = widget.initialItemId;
    if (id == null || hubIndex < 0 || hubIndex >= widget.hubs.length) return null;
    final index = widget.hubs[hubIndex].items.indexWhere((item) => item.id == id);
    return index == -1 ? null : index;
  }

  bool _skipsFocus(int index) => widget.hubSkipsFocus?.call(widget.hubs[index]) ?? false;

  bool _handleVertical(int index, bool isUp) {
    final step = isUp ? -1 : 1;
    var target = index + step;
    while (target >= 0 && target < _hubKeys.length && _skipsFocus(target)) {
      target += step;
    }
    if (target < 0) {
      widget.onNavigateUp?.call();
      return true;
    }
    if (target >= _hubKeys.length) return true; // at boundary, consumed
    _activateHub(target);
    return true;
  }

  /// BACKLOG-Y29 follow-up (2026-10-03, explicit user direction): lets an
  /// external caller (the TV detail screen's own Comments/Ratings action
  /// buttons) jump this list's active hub to a specific hub by id, same
  /// activation path `_handleVertical`'s normal up/down stepping already
  /// uses — a no-op if that hub id isn't present.
  void jumpToHub(String hubId) {
    final index = widget.hubs.indexWhere((hub) => hub.id == hubId);
    if (index == -1 || _skipsFocus(index)) return;
    _activateHub(index);
  }

  void _activateHub(int index) {
    setState(() => _activeIndex = index);
    _whenRowBuilt(index, (row) => row.requestFocusAtStart());
    widget.onActiveHubChanged?.call(widget.hubs[index], index);
    if (widget.spotlight) _scheduleMeasureAndScroll();
  }

  /// Measures only — no scroll. Used for the passive first-layout report
  /// (e.g. before this list ever has real focus, a caller positioning a
  /// background behind it still needs a real height).
  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _sectionKeyFor(_activeIndex).currentContext;
      if (ctx == null) return;
      final height = ctx.size?.height;
      if (height != null && height != _measuredActiveHeight) {
        setState(() => _measuredActiveHeight = height);
        _reportHeight();
      }
      _correctScrollOffset();
    });
  }

  /// Measures and, once settled, scrolls the active hub to the top of the
  /// viewport — the active-hub-change / focus-entry path. See
  /// [_correctScrollOffset]'s doc for why this no longer uses
  /// `Scrollable.ensureVisible` directly.
  void _scheduleMeasureAndScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _sectionKeyFor(_activeIndex).currentContext;
      if (ctx == null) return;
      final height = ctx.size?.height;
      if (height != null && height != _measuredActiveHeight) {
        setState(() => _measuredActiveHeight = height);
        _reportHeight();
      }
      _correctScrollOffset();
    });
  }

  // With only one hub there's nothing to peek into, so a real-height box
  // (matching the single hub's own content) avoids leaving dead space
  // below it that `_spotlightViewportHeight` would otherwise reserve for
  // a peek that will never show anything.
  double _spotlightBoxHeight() =>
      widget.hubs.length > 1 ? _spotlightViewportHeight : (_measuredActiveHeight ?? _spotlightFallbackHeight);

  void _reportHeight() {
    final onHeightChanged = widget.onHeightChanged;
    if (onHeightChanged == null) return;
    onHeightChanged(_spotlightBoxHeight());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hubs.isEmpty) return const SizedBox.shrink();

    final isTv = PlatformDetector.isTV();
    final scale = TvLayoutConstants.scaleOf(context);
    // BACKLOG-Y24 follow-up (2026-09-25, real device report): was 28 —
    // tightened alongside the rail header shrink, to reclaim vertical
    // budget for the peek (the gap between one hub's cards and the next
    // hub's header was competing with the peek for the exact same space).
    //
    // Follow-up (2026-09-26): now shares `TvLayoutConstants.railGap` with
    // the hero-to-rail gap every spotlight consumer uses — explicit request
    // to make the two consistent instead of two similar-but-different
    // constants (16 vs 18).
    final gap = isTv ? TvLayoutConstants.railGap(scale) : (widget.rowGap ?? 8.0);

    // BACKLOG-Y28 follow-up (2026-10-01, real device report): the Genres
    // row and the Studio row right below it read as having a visibly
    // smaller gap between them than every other pair of hubs (e.g. More
    // Like This -> Genres, or Studio -> Cast/comments) - this `gap` itself
    // is the same fixed constant between every pair (see its own doc
    // above), so that wasn't it. The real cause: a chip hub (`type` genre/
    // studio) passes `showsCaption: false` into its own row (its label is
    // drawn inside the tile, not below it - see HubSection's own doc on
    // that), which drops GenericHubRow's ~33-40px caption-reservation from
    // that row's own measured height. A poster row keeps that reservation
    // on both sides of a transition; a chip-hub-to-chip-hub transition
    // loses it on *both* sides at once, reading as noticeably tighter than
    // every other pairing, which only ever loses it on one side (or
    // neither). Restoring that budget just for two adjacent chip hubs
    // brings this one pairing back in line with the rest, without
    // affecting the (already-consistent) single-sided transitions.
    bool isChipHub(MediaHub hub) => hub.type == 'genre' || hub.type == 'studio';
    // BACKLOG-Y33 follow-up (2026-10-04, real-device report): "the gaps
    // between the bottom of the rail and the title of the next rail is
    // still quite big" — the original 40 (tuned to bring a chip-to-chip
    // transition back in line with every other pairing, see this
    // variable's own doc above) overshot once judged against the rest of
    // this rail's now-tighter overall rhythm. Cut roughly in half.
    final chipGapCompensation = isTv ? 16.0 : 33.0;
    // A plain (non-spotlight) list on TV starts at the same left edge as the spotlight rails, so
    // Social and Scrob profile rows sit as close to the collapsed sidebar as Home, Discovery and
    // Library do (TV feedback, 2026-11-07: GenericHubRow's own 56px TV inset left them further in).
    final tvFlush = isTv && !widget.spotlight && !widget.inset;

    final builtIds = <String>{};
    Widget hubEntry(int index) {
      final isActive = index == _activeIndex;
      final hub = widget.hubs[index];
      final hubId = _hubIds[index];
      if (!_isRowBuilt(index)) {
        // SP-01: far from the screen. Same height as when it was built, so nothing moves.
        return KeyedSubtree(
          key: _sectionKeyFor(index),
          child: SizedBox(height: _placeholderHeight(index)),
        );
      }
      builtIds.add(hubId);
      final isContinueWatching = widget.isContinueWatchingHub?.call(hub) ?? false;
      return KeyedSubtree(
        key: _sectionKeyFor(index),
        child: AnimatedOpacity(
          key: ValueKey('hub_row_list_dim_$index'),
          opacity: !widget.spotlight || isActive ? 1.0 : _inactiveDimOpacity,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          // A rebuilt row comes back where it was scrolled to (PageStorage).
          child: KeyedSubtree(
            key: PageStorageKey<String>('hub_row_list:$hubId'),
            child: HubSection(
              key: _hubKeys[index],
              hub: hub,
              icon: widget.iconForHub(hub, index),
              // Spotlight mode always insets (see _horizontalInsetForScale's
              // doc) — GenericHubRow's own non-inset TV leading padding
              // doesn't match the hero's left edge, so this row supplies its
              // own matching Padding below instead and asks GenericHubRow for
              // none of its own.
              inset: widget.inset || widget.spotlight || tvFlush,
              showServerName: widget.showServerName,
              showsCaption: widget.showsCaption,
              genreBackdropBuilder: widget.genreBackdropBuilder,
              embeddedSectionBuilder: widget.embeddedSectionBuilderForHub?.call(hub),
              embeddedFocusFirst: widget.embeddedFocusFirstForHub?.call(hub),
              onRefresh: widget.onRefresh,
              isInContinueWatching: isContinueWatching,
              usesContinueWatchingAction: widget.usesContinueWatchingAction?.call(hub) ?? isContinueWatching,
              onRemoveFromContinueWatching: isContinueWatching ? widget.onRemoveFromContinueWatching : null,
              onFocusedItemChanged: (item) {
                if (_focusedHubId != hubId) {
                  _focusedHubId = hubId;
                  // The row focus left may now be far away: let it go.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() {});
                  });
                }
                widget.onFocusedItemChanged?.call(item);
                widget.onFocusedHubItemChanged?.call(hub, item);
              },
              onVerticalNavigation: (isUp) => _handleVertical(index, isUp),
              onBack: widget.onBack,
              onNavigateToSidebar: widget.onNavigateToSidebar,
              tvCardScale: widget.tvCardScale,
              trailing: widget.trailingForHub?.call(hub),
              onRetryTrailing: widget.onRetryHub == null ? null : () => widget.onRetryHub!(hub),
              onActivateOverride: widget.onActivateItem == null ? null : (item) => widget.onActivateItem!(hub, item),
              onViewAllOverride: widget.onViewAllForHub?.call(hub),
              episodePosterModeOverride: widget.episodePosterModeForHub?.call(hub),
              loadMoreItems: widget.loadMoreItemsForHub?.call(hub),
              limitItems: widget.limitItemsForHub?.call(hub) ?? true,
            ),
          ),
        ),
      );
    }

    final rows = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < widget.hubs.length; i++) ...[
          hubEntry(i),
          if (i < widget.hubs.length - 1)
            SizedBox(
              height: isChipHub(widget.hubs[i]) && isChipHub(widget.hubs[i + 1]) ? gap + chipGapCompensation : gap,
            ),
        ],
      ],
    );
    _builtIds = builtIds;
    _scheduleAfterFrame();
    // A row growing or shrinking (its items arriving) can bring an unbuilt row on screen.
    final column = NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleAfterFrame();
        return true;
      },
      child: SizeChangedLayoutNotifier(child: rows),
    );

    if (tvFlush)
      return Padding(
        padding: EdgeInsets.only(left: _horizontalInsetForScale(scale)),
        child: column,
      );
    if (!widget.spotlight) return column;

    final viewportHeight = _spotlightBoxHeight();
    final leftInset = _horizontalInsetForScale(scale);
    // Safety net beyond the two explicit measure/scroll entry points above
    // — catches any other rebuild that could have shifted a preceding
    // hub's height (and so where the active hub now actually starts)
    // without going through either of them. Cheap: a RenderBox lookup plus
    // a numeric comparison, real work (jumpTo) only when actually needed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _correctScrollOffset();
    });

    // Real-device report (2026-09-24): `viewportHeight` above is derived
    // purely from the active hub's own measured content — nothing ever
    // checked it against how much space is actually left below wherever
    // this list was positioned. A caller placing this in a `Positioned`
    // with no `bottom` (both current callers did, at the time this was
    // found) got unbounded height back, which a `Stack`'s default
    // `Clip.hardEdge` then silently cut off rather than shrinking or
    // scrolling into view — reported as the tallest hub (a full poster
    // row, e.g. "More Like This") having its bottom half missing,
    // specifically because it's both structurally the last hub *and* the
    // one whose real content is tall enough to actually hit whatever
    // ceiling was left. `LayoutBuilder` here reads the real constraint a
    // caller's `Positioned`/`SizedBox` bound now supplies (see
    // `request_detail_screen.dart`/`media_detail_screen.dart`'s own
    // `Positioned(..., bottom: ...)` fix) and clamps to it, so this widget
    // never renders taller than what's actually available regardless of
    // whether a caller under- or over-estimates `railTop`.
    return LayoutBuilder(
      builder: (context, constraints) {
        // BACKLOG-AA51 (2026-10-19): with more than one hub, fill whatever
        // the caller gives this list (its `Positioned` runs down to the
        // bottom safe margin) instead of the fixed 560. The fixed value was
        // tuned on 1080p TVs and doesn't grow with the window, so at 1440
        // high the rails stopped ~63% of the way down and the next row's
        // peek never showed. A single hub still sizes to its own content.
        final fillsAvailable = widget.hubs.length > 1 && constraints.hasBoundedHeight;
        final clampedHeight = fillsAvailable
            ? constraints.maxHeight
            : constraints.hasBoundedHeight
            ? viewportHeight.clamp(0.0, constraints.maxHeight)
            : viewportHeight;
        final spotlightBox = SizedBox(
          height: clampedHeight,
          child: ClipRect(
            child: SingleChildScrollView(
              controller: _spotlightScrollController,
              // Was NeverScrollableScrollPhysics — if the clamp above ever
              // has to shrink the viewport below the active hub's real
              // content height (a screen genuinely too short for it, not
              // just a caller under-reserving space), this is the
              // fallback that keeps the rest reachable instead of
              // silently gone. The normal hub-to-hub jump (`_activateHub`/
              // `_correctScrollOffset`) is unaffected either way — those
              // always `jumpTo` an explicit offset regardless of physics.
              physics: const ClampingScrollPhysics(),
              child: Padding(
                padding: EdgeInsets.only(left: leftInset),
                // BACKLOG-Y20 (2026-09-25, real device report + live debug
                // trace): `_correctScrollOffset` clamps its target to
                // `position.maxScrollExtent`, and `SingleChildScrollView`
                // computes that purely from `contentHeight - viewportHeight`
                // — when the active hub is the *last* one, there's no
                // trailing hub left to supply the "peek" content the
                // viewport's own height budget assumes, so `contentHeight`
                // runs out before the scroll target does. Confirmed live:
                // activating the last of 6 hubs computed a raw target of
                // 1458 but clamped to a max of 1233 — 225px short, almost
                // exactly one hub's height — leaving the *previous* hub
                // still visible at the top instead of the active one,
                // which the independently-positioned hero (showing the
                // active hub's real focused item) then visually collided
                // with. A trailing spacer exactly `viewportHeight` tall
                // guarantees there's always enough scrollable room to bring
                // any hub — including the last — fully to the viewport's
                // top, regardless of whether real content follows it.
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    column,
                    SizedBox(height: clampedHeight),
                  ],
                ),
              ),
            ),
          ),
        );
        return spotlightBox;
      },
    );
  }
}
