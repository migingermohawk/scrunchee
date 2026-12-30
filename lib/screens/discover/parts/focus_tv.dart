part of '../../discover_screen.dart';

/// Focus between the hero, the rows and the sidebar (TV remote and keyboard).
extension _DiscoverFocusTv on _DiscoverScreenState {
  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  void _focusTopActions() {
    if (!isRouteOnTop(context)) return;
    final actionBar = _actionBarKey.currentState;
    if (actionBar != null) {
      actionBar.requestFocusOnFirst();
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !isRouteOnTop(context)) return;
      _actionBarKey.currentState?.requestFocusOnFirst();
    });
  }

  void _focusTopBoundary() {
    if (!isRouteOnTop(context)) return;
    if (PlatformDetector.isTV()) {
      _focusTopActions();
    } else if (_isHeroSectionVisible) {
      _heroFocusNode.requestFocus();
    } else {
      _focusTopActions();
    }
    _scrollToTop();
  }

  void _focusContentFromAppBar() {
    if (PlatformDetector.isTV()) {
      _focusTvHubRailWhenReady(immediate: true);
      return;
    }

    if (_isHeroSectionVisible) {
      _heroFocusNode.requestFocus();
      return;
    }

    _homeRowListKey.currentState?.requestFocusAtStart();
  }

  /// Focuses the TV rail at its top row's first poster (BACKLOG-AA44: every
  /// way onto Home's rows starts there — Up from the top row is the only
  /// way above them, so this is also right for Down from the top bar).
  void _focusTvHubRailWhenReady({bool immediate = false}) {
    if (!PlatformDetector.isTV()) return;
    final suppressSelectUntilKeyUp = _isSelectKeyPressed;
    if (!_isTabVisible || !isRouteOnTop(context)) {
      _pendingTvHubRailFocus = false;
      return;
    }

    _pendingTvHubRailFocus = true;
    if (immediate && _homeHubs.isNotEmpty) {
      final rail = _homeRowListKey.currentState;
      if (rail != null) {
        _pendingTvHubRailFocus = false;
        rail.resetToTop();
        if (suppressSelectUntilKeyUp) rail.suppressSelectUntilKeyUp();
        return;
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_isTabVisible || !isRouteOnTop(context)) {
        _pendingTvHubRailFocus = false;
        return;
      }
      if (_homeHubs.isEmpty) return;
      final rail = _homeRowListKey.currentState;
      if (rail == null) return;
      _pendingTvHubRailFocus = false;
      rail.resetToTop();
      if (suppressSelectUntilKeyUp) rail.suppressSelectUntilKeyUp();
    });
  }

  void _applyPendingTvHubRailFocus() {
    if (_pendingTvHubRailFocus) _focusTvHubRailWhenReady();
  }

  /// Navigate focus to the sidebar
  void _navigateToSidebar() {
    MainScreenFocusScope.of(context, listen: false)?.focusSidebar();
  }
}
