import 'package:flutter/material.dart';

import '../focus/focus_theme.dart';
import '../focus/input_mode_tracker.dart';
import '../media/media_item.dart';
import '../media/media_playlist.dart';
import '../services/settings_service.dart';
import '../utils/grid_size_calculator.dart';
import '../utils/platform_detector.dart';
import 'card_inflation_budget.dart';
import 'focusable_media_card.dart';
import 'media_grid_delegate.dart';
import 'settings_builder.dart';
import 'skeleton_media_card.dart';
import 'sliver_child_memo.dart';
import 'sliver_cross_axis_layout_builder.dart';

/// Where one tile of a [MediaPosterGrid] sits, for a caller building its own
/// card ([MediaPosterGrid.cardBuilder]).
class PosterGridTile {
  final int index;
  final int columnCount;
  final bool isListMode;
  final bool inFirstRow;
  final bool inFirstColumn;
  final bool inLastColumn;
  final bool inLastRow;

  /// True in list mode (rows don't scale on focus).
  final bool disableScale;
  final bool fullBleedImage;

  /// The poster-only focus-glow size (null in TV full-card layout).
  final Size? glowSize;

  const PosterGridTile({
    required this.index,
    required this.columnCount,
    required this.isListMode,
    required this.inFirstRow,
    required this.inFirstColumn,
    required this.inLastColumn,
    required this.inLastRow,
    required this.disableScale,
    required this.fullBleedImage,
    required this.glowSize,
  });
}

/// The grid a [MediaPosterGrid] laid out, for a caller that does its own
/// scroll maths (Library Browse's A–Z jump bar).
class PosterGridLayout {
  final int columnCount;
  final double itemWidth;
  final double itemHeight;

  /// One row's height including the gap below it.
  final double rowHeight;

  const PosterGridLayout({
    required this.columnCount,
    required this.itemWidth,
    required this.itemHeight,
    required this.rowHeight,
  });
}

/// The app's one poster grid sliver (Feature 43): Library Browse, Watched,
/// Collections and Playlists, genre/studio/platform/cast/collection browse
/// (via `FocusableDetailScreenMixin`), playlist detail, Hub detail,
/// Downloads and Discovery's My/Server Requests all render through it, so a
/// sizing or focus fix lands everywhere at once. Honours the library's view
/// mode (grid/list), density and TV full-card layout, with `MediaCard` cells
/// sized by [MediaGridGeometry].
///
/// Renders [totalItems] slots; for each, [itemAt] returns the loaded item (a
/// `MediaItem` or `MediaPlaylist`) or null if not yet fetched. Null slots
/// render a skeleton and invoke [onSkeletonVisible] so the caller can fetch a
/// page containing that index.
///
/// Everything beyond the basic grid is opt-in: own [padding], an alpha-bar
/// [columnReservation], 16:9 [useWideAspectRatio], a custom [cardBuilder],
/// [onLayout] for scroll maths, the [cardMemo] + inflation budget for very
/// large libraries, and [decorateListItem].
class MediaPosterGrid extends StatelessWidget {
  final int totalItems;
  final Object? Function(int index) itemAt;

  /// The focus node for a tile; null leaves the card to make its own.
  final FocusNode? Function(int index)? focusNodeAt;
  final void Function(String itemId)? onRefresh;
  final void Function(int index)? onSkeletonVisible;
  final String? collectionId;
  final VoidCallback? onListRefresh;

  /// D-pad UP from the first row (e.g. to the app bar or section chips).
  final VoidCallback? onNavigateUpFromFirstRow;

  /// D-pad LEFT from the first column (e.g. to the sidebar).
  final VoidCallback? onNavigateLeftFromFirstColumn;

  final VoidCallback? onBack;
  final void Function(int index, bool hasFocus)? onItemFocusChange;

  /// Outer padding; defaults to [MediaGridDelegate.detailGridPadding].
  final EdgeInsets? padding;

  /// Width reserved inside [padding]'s right edge (Library Browse's A–Z
  /// bar) that the column count ignores, so showing the bar doesn't repack
  /// the grid into a column fewer. Off TV only — on TV cards are always
  /// sized from the full screen width anyway.
  final double columnReservation;

  /// 16:9 cells (episode thumbnails) instead of posters.
  final bool useWideAspectRatio;

  /// False keeps the grid even when the library's view mode is list
  /// (Downloads).
  final bool allowListMode;

  /// Builds a tile's card instead of the default [FocusableMediaCard] — for
  /// a caller with its own navigation or card options. Not called for
  /// unloaded slots (those are skeletons).
  final Widget Function(BuildContext context, Object item, PosterGridTile tile)? cardBuilder;

  /// Called whenever the grid (re)lays out — grid mode only.
  final void Function(PosterGridLayout layout)? onLayout;

  /// Reuses built cards across rebuilds (huge libraries). [memoEpoch] adds
  /// whatever else the caller's [cardBuilder] closes over.
  final SliverChildMemo<Object>? cardMemo;
  final Object? memoEpoch;

  /// When set (with [cardMemo]), fresh grid cards are throttled to
  /// [CardInflationBudget] while scrolling by pointer/touch; an over-budget
  /// slot renders a skeleton and this is called to rebuild a frame later
  /// (`scheduleSkeletonUpgrade`). List rows are never throttled.
  final VoidCallback? onInflationDeferred;

  /// Wraps a list-mode row (Library Browse measures its first row).
  final Widget Function(int index, Widget child)? decorateListItem;

  const MediaPosterGrid({
    super.key,
    required this.totalItems,
    required this.itemAt,
    this.focusNodeAt,
    this.onRefresh,
    this.onSkeletonVisible,
    this.collectionId,
    this.onListRefresh,
    this.onNavigateUpFromFirstRow,
    this.onNavigateLeftFromFirstColumn,
    this.onBack,
    this.onItemFocusChange,
    this.padding,
    this.columnReservation = 0,
    this.useWideAspectRatio = false,
    this.allowListMode = true,
    this.cardBuilder,
    this.onLayout,
    this.cardMemo,
    this.memoEpoch,
    this.onInflationDeferred,
    this.decorateListItem,
  });

  static String _idOf(Object item) => switch (item) {
    MediaItem(:final id) => id,
    MediaPlaylist(:final id) => id,
    _ => identityHashCode(item).toString(),
  };

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: const [SettingsService.viewMode, SettingsService.libraryDensity, SettingsService.tvFullCardLayout],
      builder: (context) {
        final svc = SettingsService.instance;
        final isListMode = allowListMode && svc.read(SettingsService.viewMode) == ViewMode.list;
        final libraryDensity = svc.read(SettingsService.libraryDensity);
        final fullCardLayout = PlatformDetector.isTV() && svc.read(SettingsService.tvFullCardLayout);
        final outerPadding = padding ?? MediaGridDelegate.detailGridPadding(context);

        Widget defaultCard(Object item, PosterGridTile tile) => FocusableMediaCard(
          key: Key(_idOf(item)),
          item: item,
          focusNode: focusNodeAt?.call(tile.index),
          disableScale: tile.disableScale,
          onRefresh: onRefresh,
          collectionId: collectionId,
          onListRefresh: onListRefresh,
          fullBleedImage: tile.fullBleedImage,
          glowSize: tile.glowSize,
          onNavigateUp: tile.inFirstRow ? onNavigateUpFromFirstRow : null,
          onNavigateLeft: tile.inFirstColumn ? onNavigateLeftFromFirstColumn : null,
          onBack: onBack,
          onFocusChange: onItemFocusChange == null ? null : (hasFocus) => onItemFocusChange!(tile.index, hasFocus),
        );

        Widget buildTile(BuildContext context, PosterGridTile tile, Object epoch) {
          final item = itemAt(tile.index);
          if (item == null) {
            onSkeletonVisible?.call(tile.index);
            return const SkeletonMediaCard();
          }
          Widget build() => cardBuilder != null ? cardBuilder!(context, item, tile) : defaultCard(item, tile);
          final memo = cardMemo;
          if (memo == null) return build();
          final cached = memo.tryGet(tile.index, item, epoch: epoch);
          if (cached != null) return cached;
          // Fresh inflation while actually scrolling by pointer/touch: take a
          // slot from the per-frame budget or show a skeleton and upgrade a
          // frame later, so a row entering the viewport can't drop a frame.
          // D-pad mode is exempt — skeletons aren't focusable.
          final deferred = onInflationDeferred;
          if (deferred != null &&
              !tile.isListMode &&
              CardInflationBudget.isScrollingContext(context) &&
              !InputModeTracker.isKeyboardMode(context) &&
              !CardInflationBudget.tryTake()) {
            deferred();
            return const SkeletonMediaCard();
          }
          return memo.widgetFor(tile.index, item, epoch: epoch, build: build);
        }

        if (isListMode) {
          final epoch = (ViewMode.list, totalItems, libraryDensity, useWideAspectRatio, memoEpoch);
          return SliverPadding(
            padding: outerPadding,
            sliver: SliverList.builder(
              addAutomaticKeepAlives: false,
              addSemanticIndexes: false,
              itemCount: totalItems,
              itemBuilder: (context, index) {
                final tile = buildTile(
                  context,
                  PosterGridTile(
                    index: index,
                    columnCount: 1,
                    isListMode: true,
                    inFirstRow: index == 0,
                    inFirstColumn: true,
                    inLastColumn: true,
                    inLastRow: index == totalItems - 1,
                    disableScale: true,
                    fullBleedImage: false,
                    glowSize: null,
                  ),
                  epoch,
                );
                return decorateListItem?.call(index, tile) ?? tile;
              },
            ),
          );
        }

        return SliverPadding(
          padding: outerPadding,
          sliver: SliverCrossAxisLayoutBuilder(
            builder: (context, crossAxisExtent) {
              // TV: take the column count of a grid filling the whole
              // screen, so a grid beside the sidebar (Library tabs, My/Family
              // Requests) shows as many columns as a full-screen one (genre
              // View All), with cards a little narrower to fit. Without this
              // the narrower area fits a column fewer and stretches each
              // card (Feature 40, 2026-10-13); keeping the size but dropping
              // a column left a column-wide gap (Feature 44 TV, 2026-10-17).
              final isTV = PlatformDetector.isTV();
              final columnBasis = isTV
                  ? MediaQuery.sizeOf(context).width - MediaGridDelegate.detailGridPadding(context).horizontal
                  : crossAxisExtent + columnReservation;
              final geometry = MediaGridGeometry.resolve(
                context: context,
                crossAxisExtent: crossAxisExtent,
                crossAxisExtentForColumnCount: columnBasis > crossAxisExtent + 0.5 ? columnBasis : null,
                density: libraryDensity,
                useWideAspectRatio: useWideAspectRatio,
                fullBleedImage: fullCardLayout,
              );
              final columnCount = geometry.columnCount;
              final delegate = geometry.delegate;
              onLayout?.call(
                PosterGridLayout(
                  columnCount: columnCount,
                  itemWidth: geometry.itemWidth,
                  itemHeight: geometry.itemHeight,
                  rowHeight: geometry.itemHeight + geometry.spacing,
                ),
              );
              // The focus glow covers the poster only, not the caption band
              // below it (BACKLOG-Y37 follow-up).
              final glowSize = fullCardLayout
                  ? null
                  : Size(
                      geometry.itemWidth,
                      geometry.itemWidth /
                          MediaGridDelegate.aspectRatioFor(
                            useWideAspectRatio: useWideAspectRatio,
                            fullBleedImage: true,
                          ),
                    );
              final lastRowStart = totalItems == 0 ? 0 : (totalItems - 1) ~/ columnCount * columnCount;
              // Everything the cards close over; a change flushes the memo so
              // stale navigation closures can't misroute d-pad focus.
              final epoch = (
                ViewMode.grid,
                columnCount,
                totalItems,
                fullCardLayout,
                useWideAspectRatio,
                libraryDensity,
                memoEpoch,
              );
              // Room above the first row for a grown poster (Focus pop-out Medium and Large), so it
              // never reaches the pills or filters above the grid. Zero on Small.
              return SliverPadding(
                padding: EdgeInsets.only(top: FocusTheme.popOutRoom(geometry.itemWidth * 1.6).ceilToDouble()),
                sliver: SliverGrid.builder(
                  addAutomaticKeepAlives: false,
                  addSemanticIndexes: false,
                  gridDelegate: delegate,
                  itemCount: totalItems,
                  itemBuilder: (context, index) => buildTile(
                    context,
                    PosterGridTile(
                      index: index,
                      columnCount: columnCount,
                      isListMode: false,
                      inFirstRow: GridSizeCalculator.isFirstRow(index, columnCount),
                      inFirstColumn: GridSizeCalculator.isFirstColumn(index, columnCount),
                      inLastColumn: index % columnCount == columnCount - 1,
                      inLastRow: index >= lastRowStart,
                      disableScale: false,
                      fullBleedImage: fullCardLayout,
                      glowSize: glowSize,
                    ),
                    epoch,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
