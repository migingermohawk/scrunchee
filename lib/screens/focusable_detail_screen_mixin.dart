import 'package:flutter/material.dart';
import '../focus/focusable_action_bar.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/key_event_utils.dart';
import '../media/media_item.dart';
import '../mixins/grid_focus_node_mixin.dart';
import '../widgets/overlay_sheet.dart';
import '../widgets/media_poster_grid.dart';

/// Mixin that provides common focus navigation functionality for detail screens.
/// Handles app bar focus, back navigation, scroll-to-top, and grid item focus management.
///
/// Classes using this mixin must also use [GridFocusNodeMixin].
mixin FocusableDetailScreenMixin<T extends StatefulWidget> on State<T>, GridFocusNodeMixin<T> {
  // Scroll controller for scrolling to top when app bar is focused
  final ScrollController scrollController = ScrollController();

  // Action bar key for accessing focus nodes
  final GlobalKey<FocusableActionBarState> actionBarKey = GlobalKey<FocusableActionBarState>();

  // Grid item focus
  final FocusNode firstItemFocusNode = FocusNode(debugLabel: 'detail_first_item');

  // App bar focus state
  bool isAppBarFocused = false;

  // Flag to prevent PopScope from exiting when BACK was handled by a key handler
  bool backHandledByKeyEvent = false;

  /// Called when items are available and we want to check if focus should be set
  bool get hasItems;

  /// Called to get the list of app bar action configurations
  List<FocusableAction> getAppBarActions();

  /// Dispose focus-related resources. Call this from your dispose() method.
  void disposeFocusResources() {
    scrollController.dispose();
    firstItemFocusNode.dispose();
    disposeGridFocusNodes();
  }

  /// Navigate from content to app bar
  void navigateToAppBar() {
    setState(() {
      isAppBarFocused = true;
    });
    actionBarKey.currentState?.requestFocusOnFirst();
    // Scroll to top to show the app bar
    scrollController.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  /// Handle BACK key from content - navigate to app bar and set flag to prevent PopScope exit
  void handleBackFromContent() {
    if (getAppBarActions().isEmpty) {
      if (mounted) Navigator.pop(context);
      return;
    }
    backHandledByKeyEvent = true;
    navigateToAppBar();
  }

  /// Navigate focus from app bar down to the grid
  void navigateToGrid() {
    if (!hasItems) return;

    final targetIndex = shouldRestoreGridFocus ? lastFocusedGridIndex! : 0;

    setState(() {
      isAppBarFocused = false;
    });

    _focusNodeForIndex(targetIndex).requestFocus();
  }

  FocusNode _focusNodeForIndex(int index) => focusNodeForIndex(index, firstItemFocusNode, prefix: 'detail_grid_item');

  /// Wrap [slivers] in the standard detail-screen scaffold — PopScope that
  /// defers to [handleBackNavigation], plus a Scaffold with a CustomScrollView
  /// bound as the primary scroll view. Callers build the slivers themselves
  /// (typically `[appBar, ...header, ...buildStateSlivers(), grid]`).
  ///
  /// [sheetHostChildKey], when set, hosts overlay sheets (Sort/Filters) on
  /// this screen: the host then owns system back — closing an open sheet
  /// first — and the key gives a context below it for
  /// `OverlaySheetController.of` (Hub detail's pattern).
  Widget buildDetailScaffold({required List<Widget> slivers, GlobalKey? sheetHostChildKey}) {
    final scrollView = PrimaryScrollController(
      controller: scrollController,
      child: Scaffold(
        key: sheetHostChildKey,
        body: CustomScrollView(primary: true, slivers: slivers),
      ),
    );
    if (sheetHostChildKey != null) {
      return OverlaySheetHost(
        canPop: false,
        onSystemBack: () {
          if (BackKeyCoordinator.consumeIfHandled()) return;
          if (handleBackNavigation() && mounted) Navigator.pop(context);
        },
        child: scrollView,
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (BackKeyCoordinator.consumeIfHandled()) return;
        if (didPop) return;
        final shouldPop = handleBackNavigation();
        if (shouldPop && mounted) {
          Navigator.pop(context);
        }
      },
      child: scrollView,
    );
  }

  /// Handle back navigation for PopScope. Returns true if should pop.
  bool handleBackNavigation() {
    // If BACK was already handled by a key event, don't pop
    if (backHandledByKeyEvent) {
      backHandledByKeyEvent = false;
      return false;
    }

    if (isAppBarFocused || getAppBarActions().isEmpty) {
      return true;
    } else {
      // Focus app bar first
      navigateToAppBar();
      return false;
    }
  }

  /// Build focusable app bar action widgets
  List<Widget> buildFocusableAppBarActions() {
    return [
      FocusableActionBar(
        key: actionBarKey,
        onNavigateDown: navigateToGrid,
        onBack: () => Navigator.pop(context),
        actions: getAppBarActions(),
      ),
    ];
  }

  /// Auto-focus first item after load if in keyboard mode.
  /// Call this from loadItems() after items are loaded.
  void autoFocusFirstItemAfterLoad() {
    if (mounted && hasItems) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (InputModeTracker.isKeyboardMode(context)) {
          setState(() {
            isAppBarFocused = false;
          });
          firstItemFocusNode.requestFocus();
        }
      });
    }
  }

  /// Build a standard focusable grid sliver for media items (or playlists)
  /// already in memory — the shared [MediaPosterGrid]. Used by smart
  /// playlist detail.
  Widget buildFocusableGrid({
    required List<Object> items,
    required void Function(String itemId) onRefresh,
    String? collectionId,
    VoidCallback? onListRefresh,
  }) {
    return MediaPosterGrid(
      totalItems: items.length,
      itemAt: (index) => items[index],
      focusNodeAt: _focusNodeForIndex,
      onRefresh: onRefresh,
      collectionId: collectionId,
      onListRefresh: onListRefresh,
      onNavigateUpFromFirstRow: navigateToAppBar,
      onBack: handleBackFromContent,
      onItemFocusChange: trackGridItemFocus,
    );
  }

  /// Sparse-loading version of [buildFocusableGrid] — the shared
  /// [MediaPosterGrid] (see its doc), wired to this screen's focus state.
  Widget buildSparseFocusableGrid({
    required int totalItems,
    required MediaItem? Function(int index) itemAt,
    required void Function(String itemId) onRefresh,
    void Function(int index)? onSkeletonVisible,
    String? collectionId,
    VoidCallback? onListRefresh,
  }) {
    return MediaPosterGrid(
      totalItems: totalItems,
      itemAt: itemAt,
      focusNodeAt: (index) => index == 0 ? firstItemFocusNode : getGridItemFocusNode(index, prefix: 'detail_grid_item'),
      onRefresh: onRefresh,
      onSkeletonVisible: onSkeletonVisible,
      collectionId: collectionId,
      onListRefresh: onListRefresh,
      onNavigateUpFromFirstRow: navigateToAppBar,
      onBack: handleBackFromContent,
      onItemFocusChange: trackGridItemFocus,
    );
  }
}
