import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../media/ids.dart';
import '../media/media_hub.dart';
import '../media/media_item.dart';
import '../screens/category_browse_screen.dart';
import '../screens/row_items_grid_screen.dart';
import '../services/settings_service.dart';
import '../utils/media_image_helper.dart';
import '../utils/media_navigation_helper.dart';
import '../utils/platform_detector.dart';
import '../utils/provider_extensions.dart';
import 'clickable_cursor.dart';
import 'generic_hub_row.dart';
import 'genre_tile.dart';
import 'media_card.dart';
import 'media_detail/cast_avatar_card.dart';
import 'optimized_media_image.dart';

/// Native-library hub row — Home's rails, Library screens' "Recommended"
/// tab, Live TV's "What's On", Profile's recent/top-rated rails, etc.
///
/// BACKLOG-Y2 phase 2 (2026-09-13): this is now a thin `MediaItem`-specific
/// wrapper around [GenericHubRow], the content-agnostic engine that used to
/// live directly in this class. Behavior-preserving refactor, not a
/// rewrite — same public constructor API, same public State API
/// (`requestFocusAt`/`requestFocusAtStart`/`hasFocusedItem`/`itemCount`
/// via `GlobalKey<HubSectionState>`, unchanged for every existing caller).
/// See `generic_hub_row.dart`'s own doc for why this split exists.
class HubSection extends StatefulWidget {
  final MediaHub hub;
  final IconData icon;

  final void Function(String)? onRefresh;
  final VoidCallback? onRemoveFromContinueWatching;
  final bool isInContinueWatching;
  final bool usesContinueWatchingAction;
  final bool showServerName;
  final Future<List<MediaItem>> Function()? loadMoreItems;

  /// Reports the current focused media item. Used by TV spotlight layouts.
  final ValueChanged<MediaItem>? onFocusedItemChanged;

  /// Callback for vertical navigation (up/down). Return true if handled.
  final bool Function(bool isUp)? onVerticalNavigation;

  /// Called when the user presses BACK.
  /// Used to navigate focus back to the tab bar.
  final VoidCallback? onBack;

  /// Called when the user presses UP while at the topmost item (first hub).
  /// Used to navigate focus to the tab bar.
  final VoidCallback? onNavigateUp;

  /// Called when the user presses LEFT while at the leftmost item (index 0).
  /// Used to navigate focus to the sidebar.
  final VoidCallback? onNavigateToSidebar;

  /// When true, removes internal horizontal padding (header + list).
  /// Use when the parent already provides edge spacing (e.g. inside Padding(16)).
  final bool inset;

  /// Vertical viewport alignment when this hub is focused.
  final double focusScrollAlignment;

  /// See [GenericHubRow.tvCardScale].
  final double tvCardScale;

  /// See [GenericHubRow.trailing]/[GenericHubRow.onRetryTrailing].
  final HubRowTrailing? trailing;
  final VoidCallback? onRetryTrailing;

  /// See [GenericHubRow.onActivateOverride].
  final FutureOr<bool> Function(MediaItem item)? onActivateOverride;

  /// Opens this row's full list instead of the default row grid
  /// (Feature 44: a landing-page row's View All is its own paged grid).
  /// Shows View All even when [MediaHub.more] is false.
  final VoidCallback? onViewAllOverride;

  /// Overrides the episode-poster-mode-driven wide/tall aspect check this
  /// row would otherwise read from the global setting — for a hub whose
  /// items are inherently episode-shaped (BACKLOG-Y9 phase 3.2: a TV
  /// season/episode hub) regardless of what the user's global poster-mode
  /// preference says. `null` (every caller before phase 3.2) keeps reading
  /// the global setting, unchanged.
  final EpisodePosterMode? episodePosterModeOverride;

  /// See [GenericHubRow.limitItems] — false for a season's episode list.
  final bool limitItems;

  /// See [GenericHubRow.showsCaption]. `true` (every caller before
  /// BACKLOG-Y28) keeps the title/year caption under every card. Home and
  /// Library Recommended pass `false` — per direct user comparison against
  /// Plex's own Android TV app, which only shows the caption on grid-style
  /// rows (Browse All, More Like This), not the spotlight home rails —
  /// freeing real vertical space no caption box was doing useful work with
  /// there (the hero above and the active D-pad focus already say what's
  /// selected).
  final bool showsCaption;

  /// BACKLOG-Y28 follow-up (2026-09-26, explicit user direction): genre
  /// chips should match Discovery's own genre-browse tiles
  /// (`GenreTile` on `discovery_screen.dart`) — a box with a
  /// backdrop image and a per-genre colour tint, not a plain text pill.
  /// Library/Discovery-detail genre hubs have no per-genre backdrop of
  /// their own (unlike Discovery's browse row, which fetches one per TMDB
  /// genre), so each caller supplies a builder for *this item's own*
  /// backdrop instead — a Library caller needs an authenticated
  /// `OptimizedMediaImage` off a server-relative path, a Discovery caller a
  /// plain TMDB `CachedNetworkImage` URL, genuinely different enough that
  /// the image widget itself is left to the caller rather than guessed at
  /// here. `null` renders the same flat colour-tint fallback `GenreTile`
  /// already had for a missing image.
  final WidgetBuilder? genreBackdropBuilder;

  /// BACKLOG-Y29 follow-up (2026-10-03, explicit user direction): lets a
  /// hub render an arbitrary, already-self-contained widget (Friends
  /// Activity/Scrob Ratings/Comments — real section widgets with their own
  /// async fetch, focus handling and `onNavigateUp`/`onNavigateDown`
  /// params) in place of this row's usual `GenericHubRow` card list, for a
  /// caller whose hub doesn't represent a list of `MediaItem`s at all. Only
  /// set for the specific hub(s) that need it (same per-hub-opt-in shape as
  /// [genreBackdropBuilder]); `null` (every hub before this) renders
  /// through `GenericHubRow` exactly as before. The two callbacks are this
  /// hub's own resolved vertical-navigation escape hatches (same source
  /// [onVerticalNavigation] feeds), so the embedded widget can chain
  /// correctly with its sibling hubs above/below it.
  final Widget Function(BuildContext context, VoidCallback onNavigateUp, VoidCallback onNavigateDown)?
  embeddedSectionBuilder;

  /// See [embeddedSectionBuilder]. Called instead of
  /// [GenericHubRowState.requestFocusAt]/`requestFocusAtStart` whenever
  /// [embeddedSectionBuilder] is set — the embedded widget manages its own
  /// internal focus state (each already exposes a public `focusFirst()`),
  /// so there's no `GenericHubRow` item index to request focus at.
  final VoidCallback? embeddedFocusFirst;

  const HubSection({
    super.key,
    required this.hub,
    required this.icon,
    this.onRefresh,
    this.onRemoveFromContinueWatching,
    this.isInContinueWatching = false,
    bool? usesContinueWatchingAction,
    this.showServerName = false,
    this.loadMoreItems,
    this.onFocusedItemChanged,
    this.onVerticalNavigation,
    this.onBack,
    this.onNavigateUp,
    this.onNavigateToSidebar,
    this.inset = false,
    this.focusScrollAlignment = 0.3,
    this.tvCardScale = 1.0,
    this.trailing,
    this.onRetryTrailing,
    this.onActivateOverride,
    this.onViewAllOverride,
    this.episodePosterModeOverride,
    this.limitItems = true,
    this.showsCaption = true,
    this.genreBackdropBuilder,
    this.embeddedSectionBuilder,
    this.embeddedFocusFirst,
  }) : usesContinueWatchingAction = usesContinueWatchingAction ?? isInContinueWatching;

  @override
  State<HubSection> createState() => HubSectionState();
}

/// Public so `DiscoverKindScreen`-style callers can reach [requestFocusAt]/
/// [requestFocusAtStart] via a `GlobalKey`.
class HubSectionState extends State<HubSection> {
  final _rowKey = GlobalKey<GenericHubRowState<MediaItem>>();

  void requestFocusAt(int index) {
    final embeddedFocusFirst = widget.embeddedFocusFirst;
    if (embeddedFocusFirst != null) {
      embeddedFocusFirst();
      return;
    }
    _rowKey.currentState?.requestFocusAt(index);
  }

  void requestFocusAtStart() {
    final embeddedFocusFirst = widget.embeddedFocusFirst;
    if (embeddedFocusFirst != null) {
      embeddedFocusFirst();
      return;
    }
    _rowKey.currentState?.requestFocusAtStart();
  }

  /// See [GenericHubRowState.suppressSelectUntilKeyUp].
  void suppressSelectUntilKeyUp({ValueListenable<bool>? gestureSignal}) =>
      _rowKey.currentState?.suppressSelectUntilKeyUp(gestureSignal: gestureSignal);

  bool get hasFocusedItem => _rowKey.currentState?.hasFocusedItem ?? false;

  int get itemCount => _rowKey.currentState?.itemCount ?? widget.hub.items.length + (widget.hub.more ? 1 : 0);

  @override
  void didUpdateWidget(HubSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Mirrors GenericHubRowState's own _itemKeys cleanup for the same
    // triggers — this map lives up here since it's MediaCard-specific.
    if (widget.hub.id != oldWidget.hub.id) {
      _mediaCardKeys.clear();
    } else if (widget.hub.items.length != oldWidget.hub.items.length || widget.hub.more != oldWidget.hub.more) {
      _mediaCardKeys.removeWhere((index, _) => index >= widget.hub.items.length);
    }
  }

  Future<void> _navigateToItem(BuildContext context, MediaItem item) async {
    await navigateToMediaItem(
      context,
      item,
      onRefresh: widget.onRefresh,
      playDirectly: widget.usesContinueWatchingAction,
    );
  }

  /// BACKLOG-Y28 follow-up (2026-09-30, real device report): chip tiles
  /// (Genre/Studio) had no tap handling of their own — D-pad Select
  /// reaches activation via `GenericHubRow`'s raw `KeyEvent` handler
  /// regardless (works fine on TV), but a mouse click or touch tap on the
  /// tile itself does nothing, since `GenreTile` draws no gesture surface
  /// and the row's own wrapper only wires a tap-to-*focus* (not activate)
  /// handler in keyboard mode — real problem now that this same row is
  /// shared for Library's mobile/desktop chip hubs too, where touch is the
  /// *only* input method. Mirrors `GenericHubRow._activateCurrentItem`'s
  /// own override-then-fallback logic exactly, just reachable from a
  /// gesture instead of a key event.
  void _activateChipItem(BuildContext context, MediaItem item) {
    final override = widget.onActivateOverride;
    if (override == null) {
      unawaited(_navigateToItem(context, item));
      return;
    }
    unawaited(
      Future.sync(() => override(item)).then((handled) {
        if (!handled) unawaited(_navigateToItem(context, item));
      }),
    );
  }

  /// Cast/genre/studio cards draw no tap surface of their own (unlike
  /// MediaCard), and GenericHubRow's wrapper only taps in keyboard mode —
  /// so touch and mouse clicks need this, plus the desktop click cursor
  /// MediaCard already shows.
  Widget _tappable(BuildContext context, MediaItem item, Widget child) => ClickableCursor(
    child: GestureDetector(onTap: () => _activateChipItem(context, item), child: child),
  );

  /// Feature 51 / BACKLOG-AA45: every View All opens the one grid page —
  /// this row's own list, with the same Filters and Sort as genre / studio
  /// pages. [loadItems] stands in for paging the row in from the server.
  void _openRowGrid(BuildContext context, {Future<List<MediaItem>> Function()? loadItems}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CategoryBrowseScreen(
          title: widget.hub.title,
          source: RowCategorySource(
            hub: widget.hub,
            loadItems: loadItems ?? widget.loadMoreItems,
            isInContinueWatching: widget.isInContinueWatching,
            usesContinueWatchingAction: widget.usesContinueWatchingAction,
            onRemoveFromContinueWatching: widget.onRemoveFromContinueWatching,
          ),
        ),
      ),
    );
  }

  /// BACKLOG-AA39: View All for a row cut to the row length that has no
  /// full list of its own. Cast and genre/studio tiles open a grid of the
  /// same tiles; poster rows (More Like This, Extras, a library row without
  /// more on the server) open the one grid page over the items they have.
  void _openTrimmedViewAll(BuildContext context) {
    if (_isPersonHub || _isChipHub) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RowItemsGridScreen<MediaItem>(
            title: widget.hub.title,
            items: widget.hub.items,
            cardBuilder: _buildCard,
            onActivate: (item) => _navigateToItem(context, item),
            onActivateOverride: widget.onActivateOverride,
            squareCards: _isPersonHub,
            wideCards: _isChipHub,
            showsCaption: !_isChipHub,
            delegateFocusBorder: !_isChipHub,
            focusBorderRadius: _isChipHub ? 6.0 : null,
          ),
        ),
      );
      return;
    }
    final items = widget.hub.items;
    _openRowGrid(context, loadItems: widget.loadMoreItems ?? () async => items);
  }

  // BACKLOG-Y9 phase 3.2 follow-up (2026-09-20, real device report): TV's
  // Cast hub lost its circular avatar treatment when it moved off
  // `TvBrowseRail` (whose own `_buildPersonCard` special-cased
  // `hub.type == 'person'`) onto this MediaCard-only row. `hub.type` is a
  // general MediaHub field, not TV-specific, so this check is safe for
  // every existing (non-TV) caller too — none of them currently produce a
  // person-typed hub through HubSection.
  bool get _isPersonHub => widget.hub.type == 'person';

  /// BACKLOG-Y11: a "chip hub" — genre/studio pills on the same shared
  /// rail engine every other hub uses, rather than a bolt-on TV-only
  /// widget. Same precedent as [_isPersonHub]: `hub.type` drives a
  /// different [cardBuilder] branch, nothing about the row engine itself
  /// changes.
  bool get _isGenreHub => widget.hub.type == 'genre';
  bool get _isStudioHub => widget.hub.type == 'studio';
  bool get _isChipHub => _isGenreHub || _isStudioHub;

  // BACKLOG-Y28 follow-up (2026-09-27, real device report): was two
  // different sizes (160x100 / 140x72, matching Discovery's own
  // genre-browse/studio-browse rows respectively) — read as inconsistent
  // between the two chip types on this screen. First fix scaled both by
  // `widget.tvCardScale` to match the row's poster cards (150x90, ratio
  // 1.67:1) — real-device report called this "too square" next to
  // Discovery's own tile. Tried matching Discovery's literal unscaled
  // 160x100 next — real-device report called *that* worse: the small,
  // `tvCardScale`-reduced text size was "perfect" before, so the actual
  // ask is a wider *ratio* at the original scaled-down size, not a
  // bigger tile. Tried scaling by `widget.tvCardScale` with ratio widened
  // 1.67:1 -> 2:1 (160x80) next — still read as too square on real
  // devices across TV, Library, and mobile. Tried a fixed 144x81 next,
  // matching `episode_card.dart`'s own thumbnail exactly — turned out
  // *not* to be what "the size of the episode thumbnails" meant in
  // context: a real-device comparison against Continue Watching showed
  // the actual ask was that row's own (much bigger, density-responsive)
  // card size, not the small fixed list-thumbnail size. `forceWideAspectRatio`
  // below gets that: the same `computedCardWidth`/16:9 math every wide
  // poster row already uses, no fixed override at all.

  @override
  Widget build(BuildContext context) {
    final embeddedBuilder = widget.embeddedSectionBuilder;
    if (embeddedBuilder != null) {
      return embeddedBuilder(
        context,
        () => widget.onVerticalNavigation?.call(true),
        () => widget.onVerticalNavigation?.call(false),
      );
    }
    return GenericHubRow<MediaItem>(
      key: _rowKey,
      items: widget.hub.items,
      rowKey: widget.hub.id,
      title: widget.hub.title,
      icon: widget.icon,
      hasMore: widget.hub.more || widget.onViewAllOverride != null,
      onViewAll: widget.onViewAllOverride ?? (widget.hub.more ? () => _openRowGrid(context) : null),
      limitItems: widget.limitItems,
      onViewAllTrimmed: () => _openTrimmedViewAll(context),
      serverName: widget.hub.serverName,
      showServerName: widget.showServerName,
      inset: widget.inset,
      focusScrollAlignment: widget.focusScrollAlignment,
      tvCardScale: widget.tvCardScale,
      squareCards: _isPersonHub,
      // No fixed override — chip tiles now use the row's own computed wide
      // (16:9) card size, same as Continue Watching's episode cards, via
      // forceWideAspectRatio below. Grows with density/screen width (and on
      // TV) exactly like every other wide poster row already does.
      forceWideAspectRatio: _isChipHub,
      // BACKLOG-Y28 follow-up: neither GenreTile nor StudioOrNetworkTile
      // draws its own focus border the way MediaCard/CastAvatarCard do —
      // the wrapper's default (`delegateFocusBorder: true`) waits for a
      // child border that never comes, so D-pad focus on a chip showed no
      // border at all, just the scale-up. Same fix Discovery's own
      // `GenreTileRow`/`StudioOrNetworkRow` already use for these exact
      // widgets: let the wrapper draw the border itself.
      // BACKLOG-Y37 follow-up (2026-10-04, real-device report): used to be
      // chip-hubs-only, so Home/More Like This/every other non-chip poster
      // row never glowed on focus at all — only genre/studio rows did.
      // Glow is meant to apply to every TV rail card; now that the glow
      // overlay is explicitly sized to the poster (see GenericHubRow's own
      // glowSize fix), turning it on everywhere no longer bleeds onto
      // caption text.
      useFocusGlow: true,
      delegateFocusBorder: !_isChipHub,
      // BACKLOG-Y28 follow-up (2026-10-01, real device report): the focus
      // border/glow used to wrap the row's full computed slot while the
      // visible `GenreTile` below was shrunk *inside* `cardBuilder` by a
      // chipGap Padding, leaving a gap between the border and the tile on
      // the left/right only - see GenericHubRow.itemHorizontalPadding's own
      // doc for the full story. The gap between chips now lives here
      // instead, so the tile itself can fill its slot exactly and the
      // border hugs it on every side. 6 matches GenreTile's own ClipRRect
      // radius exactly (was the focus engine's unrelated default, 8).
      itemHorizontalPadding: _isChipHub ? 5.0 : null,
      focusBorderRadius: _isChipHub ? 6.0 : null,
      trailing: widget.trailing,
      onRetryTrailing: widget.onRetryTrailing,
      onActivateOverride: widget.onActivateOverride,
      // BACKLOG-Y28 follow-up (2026-09-30): a chip tile's label already
      // renders inside the box (GenreTile draws it itself) — passing
      // `widget.showsCaption` through unconditionally reserved a 33px
      // caption budget below it anyway. That's dead space for a poster
      // caption that never renders, but real-device measurement showed
      // it's *not* just dead space: a horizontal ListView gives every item
      // a **tight** cross-axis constraint equal to the row's own height
      // (poster height + that budget), so the chip's `cardHeightOverride`
      // got clamped UP to fill it — 81 requested, 119 actually rendered,
      // confirmed via a widget-test size probe. `false` here is what
      // actually makes `cardHeightOverride` take effect for chip hubs.
      showsCaption: _isChipHub ? false : widget.showsCaption,
      usesWideAspectRatio: (item) =>
          item.usesWideAspectRatio(widget.episodePosterModeOverride ?? _episodePosterModeOf(context)),
      cardEpochExtra: (widget.isInContinueWatching, widget.usesContinueWatchingAction),
      onFocusedItemChanged: widget.onFocusedItemChanged,
      onVerticalNavigation: widget.onVerticalNavigation,
      onBack: widget.onBack,
      onNavigateUp: widget.onNavigateUp,
      onNavigateToSidebar: widget.onNavigateToSidebar,
      onActivate: (item) => _navigateToItem(context, item),
      onLongPress: (item, index) => _mediaCardKeys[index]?.currentState?.showContextMenu(),
      cardBuilder: _buildCard,
    );
  }

  Widget _buildCard(
    BuildContext context,
    MediaItem item, {
    required int index,
    required double width,
    required double height,
    required bool isMixedHub,
  }) {
    // BACKLOG-Y28 follow-up (2026-09-27, real device report): chip
    // tiles had no visible gap between them — `_itemExtent`'s own
    // border/glow allowance is small (a few px), and read as
    // effectively nothing next to these tiles' now-correct (larger
    // than before the scale fix) size. Shrinking the tile itself
    // within its slot, rather than changing the slot/spacing math
    // every other row shares, keeps this chip-hub-only.
    if (_isChipHub) {
      // BACKLOG-Y28 follow-up (2026-09-27, explicit user direction):
      // Studio used to be a separate `StudioOrNetworkTile` (a logo
      // card, or plain text when no logo) — real device report found
      // this read as a different, inconsistent shape next to Genre's
      // own backdrop-image tile. Explicit direction: reuse Genre's own
      // shape for Studio too. Discovery's own studio surfaces
      // (`StudioOrNetworkRow`, `request_detail_screen.dart`'s chip)
      // are untouched — this only changes Library's hub-rail studio
      // rendering.
      //
      // Follow-up (2026-09-30, explicit user direction): studio logos
      // are back — `item.thumbPath` carries the TMDB logo path resolved
      // by `_loadStudioLogo` (see `GenreTile.logoPath`), falling back to
      // the plain colour tint (not this item's own backdrop art) when
      // none resolves. Genre tiles use `item.thumbPath` too, but for a
      // random per-genre backdrop (`_loadGenreBackdrop`) matching
      // Discovery's own genre row, via `imagePath` instead — falling
      // back to `widget.genreBackdropBuilder`'s shared item art only
      // while that per-genre lookup is still in flight or unavailable
      // (no TMDB key configured).
      return _tappable(
        context,
        item,
        GenreTile(
          label: item.displayTitle,
          width: width,
          height: height,
          imagePath: _isGenreHub ? item.thumbPath : null,
          imageBuilder: _isGenreHub && item.thumbPath == null ? widget.genreBackdropBuilder : null,
          logoPath: _isStudioHub ? item.thumbPath : null,
          logoFullColour: item.raw?[fullColourLogoRawKey] == true,
          // BACKLOG-Y28 follow-up (2026-09-30, explicit user
          // direction): was a hardcoded 14.0 on non-TV, tuned for the
          // old fixed-144-wide tile — now that the tile is the row's
          // own (much bigger, density-responsive) wide card width,
          // GenreTile's default proportional-to-width scaling applies
          // on every platform instead, same as TV always used.
        ),
      );
    }
    if (_isPersonHub) {
      final theme = Theme.of(context);
      final isTv = PlatformDetector.isTV();
      // BACKLOG-Y28 (2026-09-26, explicit user direction): avatar
      // reduced by a quarter and text roughly halved, TV only — the
      // row's own per-item width/spacing is unchanged (still computed
      // from the full `height`), the smaller avatar is just centered
      // within that same slot rather than shrinking the whole row.
      //
      // Follow-up (2026-09-27, real device report): "a little bit too
      // small" — nudged back up from 0.75 without fully undoing the
      // original reduction.
      final avatarSize = isTv ? height * 0.85 : height;
      final nameStyle = theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: isTv ? 8 : null);
      final roleStyle = theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontSize: isTv ? 7 : null,
      );
      final card = SizedBox(
        width: width,
        // height is the square avatar's own diameter — the extra 56
        // below matches GenericHubRow's own flat TV caption budget
        // (48px) plus a little slack for the second (role) line.
        // TV's name and role lines are small (8 and 7 pt), so less room is kept under them there:
        // the space left between Cast and the next row read as too big.
        height: height + (isTv ? 40 : 56),
        child: Center(
          child: CastAvatarCard(
            size: avatarSize,
            name: item.displayTitle,
            role: item.parentTitle,
            nameStyle: nameStyle,
            roleStyle: roleStyle,
            centered: isTv,
            avatarBuilder: (context) => OptimizedMediaImage(
              client: context.tryGetMediaClientWithFallback(serverIdOrNull(item.serverId)),
              imagePath: item.thumbPath,
              width: avatarSize,
              height: avatarSize,
              fit: BoxFit.cover,
              imageType: ImageType.avatar,
              fallbackIcon: Symbols.person_rounded,
            ),
          ),
        ),
      );
      return _tappable(context, item, card);
    }
    final cardKey = _mediaCardKeys.putIfAbsent(index, () => GlobalKey<MediaCardState>());
    return MediaCard(
      key: cardKey,
      item: item,
      width: width,
      height: height,
      onRefresh: widget.onRefresh,
      onRemoveFromContinueWatching: widget.onRemoveFromContinueWatching,
      forceGridMode: true,
      isInContinueWatching: widget.isInContinueWatching,
      usesContinueWatchingAction: widget.usesContinueWatchingAction,
      mixedHubContext: isMixedHub,
      showsCaption: widget.showsCaption,
      // BACKLOG-Y28 follow-up (2026-09-26, real device report): this row's
      // own width/height (above) already reflect
      // `widget.episodePosterModeOverride` via `usesWideAspectRatio` — but
      // MediaCard's internal `_buildPosterImage` makes its own, completely
      // separate thumb-vs-poster decision, defaulting to the raw global
      // `SettingsService.episodePosterMode` when this isn't passed. Without
      // it, a per-hub override (e.g. Home forcing posters everywhere) sized
      // the card box correctly but still fetched/rendered thumbnail art —
      // two disconnected decisions that must agree.
      episodePosterModeOverride: widget.episodePosterModeOverride,
    );
  }

  final Map<int, GlobalKey<MediaCardState>> _mediaCardKeys = {};

  EpisodePosterMode _episodePosterModeOf(BuildContext context) =>
      SettingsService.instanceOrNull?.read(SettingsService.episodePosterMode) ?? EpisodePosterMode.seriesPoster;
}
