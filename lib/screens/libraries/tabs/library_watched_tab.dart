import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../../media/library_query.dart';
import '../../../media/media_item.dart';
import '../../../mixins/library_tab_focus_mixin.dart';
import '../../../mixins/paginated_item_loader.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/layout_constants.dart';
import '../../../utils/media_server_http_client.dart';
import '../../../widgets/card_inflation_budget.dart';
import '../../../widgets/media_poster_grid.dart';
import '../../../widgets/sliver_child_memo.dart';
import '../../../i18n/strings.g.dart';
import '../../main_screen.dart';
import 'base_library_tab.dart';

/// Watched tab for library screen (BACKLOG-Y35) — every fully-watched item
/// in this library, same grid engine `LibraryCollectionsTab` already uses
/// (server-paginated via `LibraryQuery.watchedOnly`, not a one-shot bulk
/// fetch — scales the same way Browse/Collections already do for a large
/// library). "Fully watched" for a show means every episode watched
/// (`MediaItem.isWatched`'s own leaf-count-aware semantics), matching
/// explicit user direction.
class LibraryWatchedTab extends BaseLibraryTab<MediaItem> {
  const LibraryWatchedTab({
    super.key,
    required super.library,
    super.viewMode,
    super.density,
    super.onDataLoaded,
    super.isActive,
    super.suppressAutoFocus,
    super.onBack,
  });

  @override
  State<LibraryWatchedTab> createState() => _LibraryWatchedTabState();
}

class _LibraryWatchedTabState extends BaseLibraryTabState<MediaItem, LibraryWatchedTab>
    with
        LibraryTabFocusMixin<LibraryWatchedTab>,
        PaginatedItemLoader<MediaItem, LibraryWatchedTab>,
        SkeletonUpgradeScheduler {
  static const int _pageSize = 36;

  final SliverChildMemo<Object> _cardMemo = SliverChildMemo<Object>();

  @override
  String get focusNodeDebugLabel => 'watched_first_item';

  @override
  int get itemCount => totalSize;

  @override
  IconData get emptyIcon => Symbols.visibility_rounded;

  @override
  String get emptyMessage => t.libraries.noWatched;

  @override
  String get errorContext => t.libraries.tabs.watched;

  @override
  Future<List<MediaItem>> loadData() async => const [];

  @override
  Future<LibraryPage<MediaItem>> fetchPage(int start, int size, AbortController? abort) {
    final client = getMediaClientForLibrary();
    return client.fetchLibraryPagedContent(
      widget.library.id,
      query: LibraryQuery(watchedOnly: true, offset: start, limit: size),
      libraryKind: widget.library.kind,
      abort: abort,
    );
  }

  @override
  Future<void> loadItems() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
      items = [];
      resetPaginationState();
    });

    try {
      final initialPage = await loadInitialPageWithStatus(_pageSize);
      if (!initialPage.applied || !mounted) return;

      setState(() {
        items = loadedItems.values.toList();
        isLoading = false;
      });

      hasLoadedData = true;
      tryFocus();

      if (widget.onDataLoaded != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onDataLoaded!();
        });
      }
    } catch (e, st) {
      appLogger.e('Error loading $errorContext', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        errorMessage = 'Failed to load $errorContext: ${e.toString()}';
        isLoading = false;
      });
    }
  }

  @override
  Widget buildContent(List<MediaItem> items) {
    return CustomScrollView(
      clipBehavior: Clip.none,
      slivers: [
        SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
        // Feature 43: the shared poster grid (list or grid by view mode).
        MediaPosterGrid(
          totalItems: totalSize,
          itemAt: (index) => loadedItems[index],
          focusNodeAt: (index) => index == 0 ? firstItemFocusNode : null,
          onSkeletonVisible: (index) => ensureIndexLoaded(index, pageSize: _pageSize),
          onListRefresh: loadItems,
          onNavigateUpFromFirstRow: widget.onBack,
          onNavigateLeftFromFirstColumn: _navigateToSidebar,
          onBack: widget.onBack,
          padding: _effectivePadding,
          cardMemo: _cardMemo,
          onInflationDeferred: scheduleSkeletonUpgrade,
        ),
      ],
    );
  }

  static const double _focusDecorationPadding = 3.0;

  EdgeInsets get _effectivePadding {
    final base = GridLayoutConstants.gridPadding;
    return base.copyWith(top: base.top + _focusDecorationPadding);
  }

  void _navigateToSidebar() {
    MainScreenFocusScope.of(context, listen: false)?.focusSidebar();
  }

  @override
  void dispose() {
    disposePagination();
    super.dispose();
  }
}
