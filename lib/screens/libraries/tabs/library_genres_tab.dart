import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../focus/focusable_wrapper.dart';
import '../../../i18n/strings.g.dart';
import '../../../media/media_filter.dart';
import '../../../media/media_kind.dart';
import '../../../services/plex_client.dart';
import '../../../services/tmdb_client.dart';
import '../../../utils/platform_detector.dart';
import '../../../widgets/genre_tile.dart';
import 'base_library_tab.dart';

/// A genre value paired with the wire-format value to filter by (extracted
/// from the backend's key — see [extractFilterValue]) alongside its display
/// title, since the two differ on Plex (title "Action" vs. a tag id/key).
typedef _GenreEntry = ({String title, String value});

/// Genres tab for library screen (BACKLOG-V1, rebuilt as a grid BACKLOG-Y34)
/// — a grid of [GenreTile] boxes (backdrop art + per-genre colour tint),
/// matching the genre rail's own tile treatment instead of a plain text
/// list. Selecting one jumps into the Browse tab pre-filtered, via the
/// existing `LibraryQuery.genres` mechanism both backends already support
/// (no new query plumbing needed).
class LibraryGenresTab extends BaseLibraryTab<_GenreEntry> {
  /// Called with the wire-format genre value (not the display title) when
  /// the user selects a genre.
  final ValueChanged<String> onGenreSelected;

  const LibraryGenresTab({
    super.key,
    required super.library,
    super.isActive,
    super.suppressAutoFocus,
    super.onDataLoaded,
    super.onBack,
    required this.onGenreSelected,
  });

  @override
  State<LibraryGenresTab> createState() => _LibraryGenresTabState();
}

class _LibraryGenresTabState extends BaseLibraryTabState<_GenreEntry, LibraryGenresTab> {
  final Map<int, FocusNode> _focusNodes = {};

  /// Per-genre-name backdrop cache (BACKLOG-Y34) — a random popular-title
  /// backdrop, same TMDB lookup `media_detail_screen.dart`'s own
  /// `_loadGenreBackdrop` uses for hub rows with no art of their own.
  /// `null` (claimed-but-unresolved, or no TMDB key configured) falls back
  /// to [GenreTile]'s own plain tinted box — never a broken-image state.
  final Map<String, String?> _genreBackdrops = {};

  FocusNode _nodeFor(int index) => _focusNodes.putIfAbsent(index, () => FocusNode(debugLabel: 'genre_tile_$index'));

  @override
  void dispose() {
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  IconData get emptyIcon => Symbols.sell_rounded;

  @override
  String get emptyMessage => t.libraries.noGenres;

  @override
  String get errorContext => t.libraries.tabs.genres;

  @override
  Future<List<_GenreEntry>> loadData() async {
    final client = getMediaClientForLibrary();
    final result = await client.fetchLibraryFiltersWithValues(widget.library.id);
    final genreFilter = result.filters.where((f) => f.filter == 'genre').firstOrNull;
    if (genreFilter == null) return const [];

    List<MediaFilterValue> values = result.cachedValues[genreFilter.filter] ?? const [];
    if (values.isEmpty && client is PlexClient) {
      values = await client.getFilterValues(genreFilter.key);
    }

    return values.map((v) => (title: v.title, value: extractFilterValue(v.key, genreFilter.filter))).toList();
  }

  @override
  void focusFirstItem() {
    if (items.isEmpty) return;
    _nodeFor(0).requestFocus();
  }

  /// Fetches and caches [genreName]'s backdrop once per tab lifetime.
  /// Claims the map slot (to `null`) before awaiting so concurrent builds
  /// of the same tile (e.g. a fast rebuild while the fetch is in flight)
  /// never double-fetch.
  Future<void> _loadGenreBackdrop(String genreName) async {
    if (_genreBackdrops.containsKey(genreName)) return;
    _genreBackdrops[genreName] = null;
    final tmdb = TmdbClient.current();
    if (tmdb == null) return;
    final isMovie = widget.library.kind == MediaKind.movie;
    final backdropPath = await tmdb.fetchGenreBackdropPath(genreName: genreName, isMovie: isMovie);
    if (!mounted || backdropPath == null) return;
    setState(() => _genreBackdrops[genreName] = backdropPath);
  }

  /// 4 columns on TV/desktop, 2 on tablet, 1 on mobile — explicit user
  /// direction (BACKLOG-Y34), not density-driven like the Browse grid.
  int _columnCountFor(BuildContext context) {
    if (PlatformDetector.isTV()) return 4;
    // isTablet is size-only (any >= 7" diagonal), so a desktop window took
    // the 2-column tablet branch - found on a 2K Linux pass, 2026-10-12.
    if (PlatformDetector.isDesktopOS()) return 4;
    if (PlatformDetector.isPhone(context)) return 1;
    if (PlatformDetector.isTablet(context)) return 2;
    return 4;
  }

  @override
  Widget buildContent(List<_GenreEntry> items) {
    final columnCount = _columnCountFor(context);
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columnCount,
        childAspectRatio: 160 / 100,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) => _buildTile(items, index, columnCount: columnCount),
    );
  }

  /// Same up/down/left/right closure shape `LibraryBrowseTab`'s own
  /// `_buildMediaCardItem` uses for its 2D d-pad grid (BACKLOG-Y34) — a
  /// flat index into row/column math via [columnCount], first row exits to
  /// [BaseLibraryTab.onBack] (the tab bar above), first column has no left
  /// neighbour (this tab doesn't sit next to a sidebar the way Browse's
  /// grid does, so no `onNavigateLeft` target there).
  Widget _buildTile(List<_GenreEntry> items, int index, {required int columnCount}) {
    final entry = items[index];
    unawaited(_loadGenreBackdrop(entry.title));

    final isFirstRow = index < columnCount;
    final isFirstColumn = index % columnCount == 0;
    final isLastColumn = (index % columnCount) == columnCount - 1;

    return FocusableWrapper(
      focusNode: _nodeFor(index),
      onSelect: () => widget.onGenreSelected(entry.value),
      onNavigateUp: isFirstRow ? widget.onBack : () => _nodeFor(index - columnCount).requestFocus(),
      onNavigateDown: index + columnCount < items.length ? () => _nodeFor(index + columnCount).requestFocus() : null,
      onNavigateLeft: isFirstColumn ? null : () => _nodeFor(index - 1).requestFocus(),
      onNavigateRight: isLastColumn || index + 1 >= items.length ? null : () => _nodeFor(index + 1).requestFocus(),
      useFocusGlow: true,
      isCard: true,
      borderRadius: 12,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          onTap: () => widget.onGenreSelected(entry.value),
          child: GenreTile(
            label: entry.title,
            imagePath: _genreBackdrops[entry.title],
            width: constraints.maxWidth,
            height: constraints.maxHeight,
          ),
        ),
      ),
    );
  }
}
