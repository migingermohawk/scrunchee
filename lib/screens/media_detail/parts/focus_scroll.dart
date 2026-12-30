part of '../../media_detail_screen.dart';

/// Focus and scrolling between the sections (TV remote and keyboard).
extension _MediaDetailFocusScroll on _MediaDetailScreenState {
  void _onScroll() {
    final positions = _scrollController.positions;
    if (positions.length != 1) return;
    _scrollOffset.value = positions.first.pixels;
    _maybeTriggerEpisodePaging();
  }

  bool get _hasOverview => (_fullMetadata ?? _metadata).summary?.isNotEmpty == true;

  /// The desktop hero (and TV) shows the overview above the buttons; phones and
  /// tablets show it below them. The arrow keys follow what is on screen.
  bool get _overviewIsBelowActions =>
      _hasOverview && !PlatformDetector.isTV() && !PlatformDetector.shouldUseSideNavigation(context);

  void _focusPlayButtonAtTop() {
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    _playButtonFocusNode.requestFocus();
  }

  /// Up from a rating chip: the desktop hero's overview sits above the chips.
  /// Elsewhere nothing does.
  void _focusAboveRatingChips() {
    if (_hasOverview && !PlatformDetector.isTV() && !_overviewIsBelowActions) _overviewFocusNode.requestFocus();
  }

  /// Focus the first visible section above the detail rows: season tabs →
  /// overview (when it is below the buttons) → play button.
  void _focusSectionAboveRows() {
    final metadata = _fullMetadata ?? _metadata;
    if (metadata.isShow && !_showEpisodesDirectly && _seasons.isNotEmpty && _seasonTabFocusNodes.isNotEmpty) {
      _seasonTabFocusNodes[_selectedSeasonIndex].requestFocus();
      _scrollSectionIntoView(_seasonsSectionKey);
    } else {
      _focusAboveSeasonTabs();
    }
  }

  /// Up from the season tabs (phone/tablet/desktop), or from what stands in
  /// their place: the overview when it is below the buttons, else Play.
  void _focusAboveSeasonTabs() {
    if (_overviewIsBelowActions) {
      _overviewFocusNode.requestFocus();
      _scrollSectionIntoView(_overviewSectionKey);
    } else {
      _focusPlayButtonAtTop();
    }
  }

  /// Scroll the main scroll view so the section with the given key is centered
  void _scrollSectionIntoView(GlobalKey key) {
    scrollContextToCenter(key.currentContext);
  }

  bool get _hasInitialDetailFocusTarget =>
      widget.initialEpisodeId != null || widget.initialSeasonId != null || widget.initialSeasonIndex != null;

  void _scheduleInitialMobileDetailFocus(MediaItem metadata) {
    if (_initialDetailFocusApplied || PlatformDetector.isTV() || !_hasInitialDetailFocusTarget) return;

    if (widget.initialEpisodeId != null) {
      if (_episodesContainInitialTarget) {
        _applyInitialMobileFocus(_initialTargetEpisodeFocusNode(), _seasonsSectionKey);
        return;
      }
      _maybeLoadMoreForInitialEpisode();
      // Target never materialized (stale/deleted id) — fall back to the
      // season anchors below instead of retrying forever.
      if (!_initialEpisodePagingDone) return;
    }

    if (metadata.isShow &&
        !_showEpisodesDirectly &&
        _seasons.isNotEmpty &&
        _seasonTabFocusNodes.length > _selectedSeasonIndex) {
      _applyInitialMobileFocus(_seasonTabFocusNodes[_selectedSeasonIndex], _seasonsSectionKey);
      return;
    }

    if (((metadata.isShow && _showEpisodesDirectly) || metadata.isSeason) && _episodes.isNotEmpty) {
      _applyInitialMobileFocus(_firstEpisodeFocusNode, _seasonsSectionKey);
    }
  }

  void _applyInitialMobileFocus(FocusNode node, GlobalKey sectionKey) {
    _initialDetailFocusApplied = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      node.requestFocus();
      _scrollSectionIntoView(sectionKey);
    });
  }

  /// Focus the first available section above the primary action row.
  void _focusAboveActionRow() {
    if (PlatformDetector.isTV()) {
      // Leading buttons (back / up-one-level / home) had no Focus
      // participation at all until AppBarBackButton/CircularIconActionButton
      // were given it — UP from the action row silently went nowhere before
      // (#29 follow-up). Back is always present; RIGHT reaches up-level/home
      // from there via the onNavigateRight chain wired in
      // _buildDetailLeadingButtons. When the hero description is truncated
      // this build, land there first — its own onNavigateUp reaches back.
      if (_tvDescriptionFocusable) {
        _tvDescriptionFocusNode.requestFocus();
      } else {
        _backButtonFocusNode.requestFocus();
      }
      return;
    }
    if (!widget.isOffline) {
      _ratingChipFocusNode.requestFocus();
    } else {
      _focusAboveRatingChips();
    }
  }

  /// Focus the first available section below the primary action row.
  void _focusBelowActionRow() {
    final metadata = _fullMetadata ?? _metadata;

    if (PlatformDetector.isTV()) {
      _tvDetailRailKey.currentState?.requestFocus();
      return;
    }

    // DOWN order: overview (when below the buttons) → seasons → cast → extras
    if (_overviewIsBelowActions) {
      _overviewFocusNode.requestFocus();
      _scrollSectionIntoView(_overviewSectionKey);
      return;
    }

    if (metadata.isShow && !_showEpisodesDirectly && _seasons.isNotEmpty && _seasonTabFocusNodes.isNotEmpty) {
      // Focus the selected season tab chip
      _seasonTabFocusNodes[_selectedSeasonIndex].requestFocus();
      _scrollSectionIntoView(_seasonsSectionKey);
      return;
    }

    if (_episodes.isNotEmpty) {
      _firstEpisodeFocusNode.requestFocus();
      _scrollSectionIntoView(_seasonsSectionKey);
      return;
    }

    if (_detailRowHubs(metadata).isNotEmpty) {
      _relatedHubListKey.currentState?.requestFocusAtStart();
      return;
    }
  }

  /// Handle key events for the overview section
  KeyEventResult _handleOverviewKeyEvent(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    if (key.isBackKey) return KeyEventResult.ignored;
    if (!event.isActionable) return KeyEventResult.ignored;

    final metadata = _fullMetadata ?? _metadata;

    // Desktop hero: the overview is above the chips and the buttons.
    if (!_overviewIsBelowActions) {
      if (key.isDownKey) {
        if (!widget.isOffline && _ratingChipFocusNode.context != null) {
          _ratingChipFocusNode.requestFocus();
        } else {
          _focusPlayButtonAtTop();
        }
      }
      return key.isDpadDirection || key.isSelectKey ? KeyEventResult.handled : KeyEventResult.ignored;
    }

    // UP: play button (the overview is directly below it)
    if (key.isUpKey) {
      _focusPlayButtonAtTop();
      return KeyEventResult.handled;
    }

    if (key.isDownKey) {
      if (metadata.isShow && !_showEpisodesDirectly && _seasons.isNotEmpty && _seasonTabFocusNodes.isNotEmpty) {
        _seasonTabFocusNodes[_selectedSeasonIndex].requestFocus();
        _scrollSectionIntoView(_seasonsSectionKey);
      } else if (_episodes.isNotEmpty) {
        _firstEpisodeFocusNode.requestFocus();
        _scrollSectionIntoView(_seasonsSectionKey);
      } else if (_detailRowHubs(metadata).isNotEmpty) {
        _relatedHubListKey.currentState?.requestFocusAtStart();
      }
      return KeyEventResult.handled;
    }

    // LEFT/RIGHT/SELECT: consume to prevent unwanted traversal
    if (key.isLeftKey || key.isRightKey || key.isSelectKey) {
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  /// [HubRowList.onNavigateUp] — pressing Up on the first detail row (phone/
  /// desktop). Row-to-row moves are [HubRowList]'s own; this only escapes
  /// above the whole list: the last episode when episodes are listed (the
  /// rows sit right below them), else the section above.
  void _focusAboveDetailRows() {
    if (_episodes.isNotEmpty) {
      final useLastEpisode = _episodes.length > 1;
      if (useLastEpisode) _suppressNextLastEpisodeFocusLoad = true;
      (useLastEpisode ? _lastEpisodeFocusNode : _firstEpisodeFocusNode).requestFocus();
    } else {
      _focusSectionAboveRows();
    }
  }
}
