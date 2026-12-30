part of '../media_detail_screen.dart';

extension _MediaDetailActionButtons on _MediaDetailScreenState {
  /// BACKLOG-Y28 follow-up (2026-09-27, explicit user direction): icon-only
  /// action buttons (trailer, shuffle, download, mark watched, comments,
  /// ratings, more) give no clue what they do until pressed. Keyboard or remote
  /// focus widens one into a labelled pill; the mouse shows the label below it
  /// without moving anything (UI-13). See [ExpandingIconActionButton].
  Widget _expandingIconActionButton(
    BuildContext context, {
    required Widget icon,
    required VoidCallback? onPressed,
    required String label,
    Color? foregroundColor,
    required bool showFocus,
    required double actionSize,
    required double tvScale,
    required ButtonStyle Function({Color? foregroundColor, EdgeInsetsGeometry? padding, required bool showFocus})
    actionButtonStyle,
  }) {
    return ExpandingIconActionButton(
      icon: icon,
      onPressed: onPressed,
      label: label,
      showFocus: showFocus,
      actionSize: actionSize,
      // Only actually scales on TV — PlatformDetector.isTV() callers pass
      // a real TvLayoutConstants.scaleOf value; non-TV callers already
      // pass a plain 1.0-ish value here today (tvScale is computed
      // unconditionally but every non-TV metric in _buildActionButtons
      // ignores it in favor of fixed constants), so this stays consistent
      // with that existing convention rather than introducing a new
      // desktop-monitor-height-driven scale that wasn't there before.
      scale: PlatformDetector.isTV() ? tvScale : 1.0,
      idleForegroundColor: foregroundColor,
    );
  }

  Widget _buildActionButtons(MediaItem metadata) {
    if (PlatformDetector.isTV()) return _actionRow(metadata, double.infinity).row;
    return LayoutBuilder(builder: (context, constraints) => _actionRow(metadata, constraints.maxWidth).row);
  }

  /// The Play row for the width it has, and the height it takes: one line, or
  /// two with Play on its own (UI-23, phones) when [maxHeight] allows.
  ({Widget row, double height}) _actionRow(MediaItem metadata, double maxWidth, {double maxHeight = double.infinity}) {
    final isTv = PlatformDetector.isTV();
    final tvScale = TvLayoutConstants.scaleOf(context);
    final actionSize = isTv ? _tvDetailActionSize * tvScale : 48.0;
    final playButtonLabel = _getPlayButtonLabel(metadata);
    final playIconSize = isTv ? 22 * tvScale : 20.0;
    final playTextStyle = TextStyle(fontSize: isTv ? 17 * tvScale : 16, fontWeight: .w700);
    final playButtonIcon = AppIcon(_getPlayButtonIcon(metadata), fill: 1, size: playIconSize);
    // The label slides out on D-pad/keyboard focus (TV, desktop) and on mouse
    // hover (desktop), like the other action buttons (Windows test, 2026-10-23).
    final popsOut = isTv || PlatformDetector.isDesktopOS();
    // There, movies and episodes rest as the icon alone (BACKLOG-Y28). Shows and
    // seasons, and every page on a phone, always show the label.
    final iconAtRest = popsOut && !metadata.isShow && !metadata.isSeason;
    // The label the row has room for; the narrow layouts below may shorten it.
    var restingLabel = iconAtRest ? '' : playButtonLabel;
    var playHovered = false;

    Future<void> onPlayPressed() async {
      // For TV shows, play the OnDeck episode if available
      // Otherwise, play the first episode of the first season
      if (metadata.isShow) {
        if (_onDeckEpisode != null) {
          appLogger.d('Playing on deck episode: ${_onDeckEpisode!.title}');
          await navigateToVideoPlayerWithRefresh(
            context,
            metadata: _onDeckEpisode!,
            isOffline: widget.isOffline,
            onRefresh: _loadFullMetadata,
          );
        } else {
          // No on deck episode, fetch first episode of first season
          await _playFirstEpisode();
        }
      } else if (metadata.isSeason) {
        // For seasons, the episode in progress, else the first unwatched, else the first (UI-06).
        final episode = _seasonPlayEpisode();
        if (episode != null) {
          await navigateToVideoPlayerWithRefresh(
            context,
            metadata: episode,
            isOffline: widget.isOffline,
            onRefresh: _loadFullMetadata,
          );
        } else {
          await _playFirstEpisode();
        }
      } else {
        appLogger.d('Playing: ${metadata.title}');
        // For movies or episodes, play directly
        await navigateToVideoPlayerWithRefresh(
          context,
          metadata: metadata,
          isOffline: widget.isOffline,
          onRefresh: _loadFullMetadata,
        );
      }
    }

    final primaryTrailer = _getPrimaryTrailer();
    // Falls back to a TMDB-sourced YouTube trailer (#29) only when the
    // server itself has no trailer extra — a locally-hosted server trailer
    // always wins since it plays inline instead of leaving the app.
    final youtubeTrailerKey = primaryTrailer == null ? _trailerYoutubeKey : null;

    final isKeyboardMode = InputModeTracker.isKeyboardMode(context);
    final colorScheme = Theme.of(context).colorScheme;

    // In keyboard/d-pad mode a focused button is filled with the accent colour, like the sidebar
    // and the pills (Feature 75 round 4, TV feedback 2026-11-05). overlayColor is transparent so
    // Material's focus overlay doesn't dim that fill.
    final focusBg = colorScheme.primary;
    final focusFg = colorScheme.onPrimary;
    final tonalBg = colorScheme.secondaryContainer;
    final idleBg = isTv ? tonalBg.withValues(alpha: 0.38) : tonalBg;
    final tonalFg = colorScheme.onSecondaryContainer;
    final noOverlay = WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.focused)) return Colors.transparent;
      return null; // default for other states
    });

    ButtonStyle actionButtonStyle({Color? foregroundColor, EdgeInsetsGeometry? padding, bool showFocus = false}) {
      if (!isKeyboardMode && !isTv) {
        if (padding != null) {
          return FilledButton.styleFrom(padding: padding);
        }
        return IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          maximumSize: const Size(48, 48),
          foregroundColor: foregroundColor,
        );
      }

      return ButtonStyle(
        padding: padding != null ? WidgetStatePropertyAll(padding) : null,
        minimumSize: WidgetStatePropertyAll(padding == null ? Size.square(actionSize) : Size(0, actionSize)),
        maximumSize: padding == null ? WidgetStatePropertyAll(Size.square(actionSize)) : null,
        fixedSize: padding == null ? WidgetStatePropertyAll(Size.square(actionSize)) : null,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        overlayColor: noOverlay,
        backgroundColor: WidgetStatePropertyAll(showFocus ? focusBg : idleBg),
        foregroundColor: WidgetStatePropertyAll(showFocus ? focusFg : foregroundColor ?? tonalFg),
      );
    }

    // Plays the resolved trailer. Shared by the row's trailer button and the
    // ⋮ menu item so the trailer stays reachable when the row hides its button.
    final VoidCallback? onPlayTrailer = primaryTrailer != null
        ? () => unawaited(navigateToVideoPlayer(context, metadata: primaryTrailer))
        : youtubeTrailerKey != null
        ? () => unawaited(_launchYoutubeTrailer(youtubeTrailerKey))
        : null;

    final gap = isTv ? 8.0 * tvScale : 12.0;

    Widget playButtonBody(FocusableActionBuildState state, bool hovered) {
      // An icon-only Play widens under focus; the mouse gets the label below it (UI-13).
      final effectiveLabel = restingLabel.isNotEmpty ? restingLabel : (state.showFocus ? playButtonLabel : '');
      final button = SizedBox(
        height: actionSize,
        child: FilledButton(
          onPressed: onPlayPressed,
          style: actionButtonStyle(
            showFocus: state.showFocus || hovered,
            padding: .symmetric(horizontal: isTv ? 17 * tvScale : 16, vertical: isTv ? 9 * tvScale : 0),
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: .centerLeft,
            child: effectiveLabel.isNotEmpty
                ? Row(
                    mainAxisSize: .min,
                    children: [
                      playButtonIcon,
                      SizedBox(width: isTv ? 7 * tvScale : 8),
                      Text(effectiveLabel, style: playTextStyle),
                    ],
                  )
                : playButtonIcon,
          ),
        ),
      );
      return HoverLabel(
        label: playButtonLabel,
        enabled: restingLabel.isEmpty && !state.showFocus,
        buttonHeight: actionSize,
        child: button,
      );
    }

    Widget playButton(FocusableActionBuildState state) => StatefulBuilder(
      builder: (context, setHover) => MouseRegion(
        onEnter: (_) => setHover(() => playHovered = true),
        onExit: (_) => setHover(() => playHovered = false),
        child: playButtonBody(state, playHovered),
      ),
    );

    Widget iconActionButton(
      FocusableActionBuildState state, {
      required Widget icon,
      required VoidCallback? onPressed,
      String? tooltip,
      Color? foregroundColor,
    }) {
      return _expandingIconActionButton(
        context,
        icon: icon,
        onPressed: onPressed,
        label: tooltip ?? '',
        foregroundColor: foregroundColor,
        showFocus: state.showFocus,
        actionSize: actionSize,
        tvScale: tvScale,
        actionButtonStyle: actionButtonStyle,
      );
    }

    final playAction = FocusableAction(
      debugLabel: 'detail_play',
      focusNode: _playButtonFocusNode,
      autofocus: isKeyboardMode,
      onPressed: onPlayPressed,
      builder: (context, state) => playButton(state),
    );

    final trailerAction = onPlayTrailer == null
        ? null
        : FocusableAction(
            debugLabel: 'detail_trailer',
            onPressed: onPlayTrailer,
            builder: (context, state) => iconActionButton(
              state,
              onPressed: onPlayTrailer,
              icon: const AppIcon(Symbols.theaters_rounded, fill: 1),
              tooltip: t.tooltips.playTrailer,
            ),
          );

    final shuffleAction = (metadata.isShow || metadata.isSeason)
        ? FocusableAction(
            debugLabel: 'detail_shuffle',
            onPressed: () async {
              await _handleShufflePlayWithQueue(context, metadata);
            },
            builder: (context, state) => iconActionButton(
              state,
              onPressed: () async {
                await _handleShufflePlayWithQueue(context, metadata);
              },
              icon: const AppIcon(Symbols.shuffle_rounded, fill: 1),
              tooltip: t.tooltips.shufflePlay,
            ),
          )
        : null;

    final downloadAction = !widget.isOffline && DownloadsAvailability.enabled
        ? FocusableAction(
            debugLabel: 'detail_download',
            onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
            builder: (context, state) =>
                _buildDownloadButton(metadata, actionButtonStyle, tvScale, showFocus: state.showFocus),
          )
        : null;

    final watchedAction = FocusableAction(
      debugLabel: 'detail_watched',
      onPressed: () => unawaited(_handleWatchedTogglePressed(metadata)),
      builder: (context, state) =>
          _buildWatchedToggleButton(metadata, actionButtonStyle, tvScale, showFocus: state.showFocus),
    );

    // Media source badge(s) — streaming-only / local-copy, per
    // MediaItem.labels (BACKLOG-M1). Sized/styled identically to the other
    // action buttons rather than overlaid on the hero image, since that
    // placement kept getting visually lost against busy backdrop art.
    // Tapping explains what the badge means, since the icon alone isn't
    // self-evident to a new user.
    final mediaSourceTags = TagRuleBadge.rulesFor(metadata);

    // BACKLOG-Y33 follow-up (2026-10-04, explicit user direction): "when
    // you click a comment it's a slide up from bottom style, can we change
    // the local/streaming [popup] to that style too" — dropped the
    // TV/desktop AlertDialog branch from the previous round in favour of
    // the same `OverlaySheetController.showAdaptive` slide-up sheet on
    // every platform, matching how a comment's own detail sheet already
    // opens.
    void onMediaSourceBadgePressed(TagRule rule) {
      final title = rule.name;
      final message = rule.explanation;
      // BACKLOG-X5: a rule that offers it can swap the title for a different
      // version from this same sheet (plugin-gated; see _canReplaceStream).
      final canReplace = rule.offersReplacement && _canReplaceStream();
      // Feature 42 / BACKLOG-AA20: a movie's file can be swapped for a
      // different release here too (shows have no single file).
      final canFix = _metadata.isMovie && canFixVersion(context, _metadata);
      unawaited(
        OverlaySheetController.showAdaptive<void>(
          context,
          builder: (sheetContext) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(sheetContext).textTheme.titleMedium),
                if (message.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(message, style: Theme.of(sheetContext).textTheme.bodyMedium),
                ],
                if (canReplace) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () {
                      OverlaySheetController.closeAdaptive(sheetContext);
                      unawaited(_replaceStreamWithLocal());
                    },
                    icon: const AppIcon(Symbols.download_rounded, fill: 1),
                    label: Text(t.mediaSourceBadges.replaceAction),
                  ),
                ],
                if (canFix) ...[
                  SizedBox(height: canReplace ? 8 : 16),
                  OutlinedButton.icon(
                    onPressed: () {
                      OverlaySheetController.closeAdaptive(sheetContext);
                      final client = getServerBoundMediaClient(context);
                      if (client != null) unawaited(runFixVersion(context, item: _metadata, client: client));
                    },
                    icon: const AppIcon(Symbols.build_rounded, fill: 1),
                    label: Text(t.mediaMenu.fixVersion),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    Widget mediaSourceBadgeButton(FocusableActionBuildState state, TagRule rule) {
      return iconActionButton(
        state,
        icon: AppIcon(rule.iconData, fill: 1),
        onPressed: () => onMediaSourceBadgePressed(rule),
        foregroundColor: rule.colorValue,
        tooltip: rule.name,
      );
    }

    // BACKLOG-Y29 follow-up (2026-10-03, real-device report): "when I
    // click on it or tap on it in the remote, nothing happens" — unlike
    // every other action here, this one only wired `onPressed` on the
    // inner per-badge button, not on the outer `FocusableAction` itself.
    // D-pad Select activates via the outer action's own `onPressed` (see
    // `trailerAction`/`moreActionsAction` etc.), which was null, so a
    // mouse/touch tap worked (reaches the inner `InkWell` directly) but a
    // remote never did. Multiple tags are rare (stream+local at once);
    // the first is the reasonable default for a single D-pad Select press.
    final mediaSourceBadgeAction = mediaSourceTags.isEmpty
        ? null
        : FocusableAction(
            debugLabel: 'detail_media_source_badge',
            onPressed: () => onMediaSourceBadgePressed(mediaSourceTags.first),
            builder: (context, state) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, rule) in mediaSourceTags.indexed) ...[
                  if (i > 0) const SizedBox(width: 4),
                  mediaSourceBadgeButton(state, rule),
                ],
              ],
            ),
          );

    void showMoreActions() => _contextMenuKey.currentState?.showContextMenu(context);

    final moreActionsAction = widget.isOffline
        ? null
        : FocusableAction(
            debugLabel: 'detail_more',
            onPressed: showMoreActions,
            builder: (context, state) => _buildMoreActionsButton(
              metadata,
              actionButtonStyle,
              tvScale,
              onPlayTrailer: onPlayTrailer,
              showFocus: state.showFocus,
            ),
          );

    // Phones and desktop get the same Comments shortcut TV has: it scrolls the
    // page down to the comments (user, 2026-10-22).
    final scrollToCommentsAction = !isTv && _showCommentsSection
        ? FocusableAction(
            debugLabel: 'detail_comments',
            onPressed: () => scrollContextToCenter(_commentsKey.currentContext),
            builder: (context, state) => iconActionButton(
              state,
              onPressed: () => scrollContextToCenter(_commentsKey.currentContext),
              icon: const AppIcon(Symbols.comment_rounded, fill: 1),
              tooltip: t.settings.comments,
            ),
          )
        : null;

    final allActions = <FocusableAction>[
      playAction,
      ?trailerAction,
      ?shuffleAction,
      ?downloadAction,
      watchedAction,
      ?scrollToCommentsAction,
      ?mediaSourceBadgeAction,
      ?moreActionsAction,
    ];

    // BACKLOG-Y29 follow-up (2026-10-03, explicit user direction): TV now
    // has real Comments/Scrob-Ratings hubs on its own rail (see
    // `_tvDetailHubs`/`_tvDetailEmbeddedSectionBuilder`), so these buttons
    // jump the rail's active hub there instead of opening a separate
    // full-screen page / bottom sheet the way they did before that hub
    // existed — "when I tap/click/press the comments and ratings... button
    // I am taken to that rail."
    final commentsAction = isTv && _showCommentsSection
        ? FocusableAction(
            debugLabel: 'detail_comments',
            onPressed: () => _jumpTvDetailRailToHub(_tvDetailCommentsHubId),
            builder: (context, state) => iconActionButton(
              state,
              onPressed: () => _jumpTvDetailRailToHub(_tvDetailCommentsHubId),
              icon: const AppIcon(Symbols.comment_rounded, fill: 1),
              tooltip: t.settings.comments,
            ),
          )
        : null;

    final ratingsAction = isTv && _showFriendsRail
        ? FocusableAction(
            debugLabel: 'detail_scrob_ratings',
            onPressed: () => _jumpTvDetailRailToHub(_tvDetailFriendsActivityHubId),
            builder: (context, state) => iconActionButton(
              state,
              onPressed: () => _jumpTvDetailRailToHub(_tvDetailFriendsActivityHubId),
              icon: const AppIcon(Symbols.star_rounded, fill: 1),
              tooltip: t.trakt.friendsActivitySectionTitle,
            ),
          )
        : null;

    // BACKLOG-Y29 follow-up (2026-10-03, explicit user direction): TV's own
    // row, built separately from `allActions` (not a splice onto it
    // anymore) — "play, trailer, mark as watched, download, comments,
    // ratings, and if it's local or download [the media-source badge].
    // Everything else should be in the three dots." Shuffle is the one
    // `allActions` entry dropped here; it's already reachable from the "⋮"
    // overflow (`MediaContextMenu`'s own "Shuffle Play" item for shows/
    // seasons), so nothing is lost, just decluttered off the main row.
    final tvOnlyActions = <FocusableAction>[
      playAction,
      ?trailerAction,
      watchedAction,
      ?downloadAction,
      ?commentsAction,
      ?ratingsAction,
      ?mediaSourceBadgeAction,
      ?moreActionsAction,
    ];

    // Measured with the button's own text style and the system font size.
    final playMeasureStyle = (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).merge(playTextStyle);
    double playButtonWidthEstimate(String label) {
      if (label.isEmpty) return 64.0;
      final textPainter = TextPainter(
        text: TextSpan(text: label, style: playMeasureStyle),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final textWidth = textPainter.width;
      textPainter.dispose();
      final horizontalPadding = isTv ? 34.0 * tvScale : 32.0;
      final iconGap = isTv ? 7.0 * tvScale : 8.0;
      return (horizontalPadding + playIconSize + iconGap + textWidth).clamp(64.0, double.infinity).toDouble();
    }

    final shortRestingLabel = iconAtRest ? '' : _getPlayButtonLabel(metadata, short: true);
    final fullPlayWidth = playButtonWidthEstimate(restingLabel);
    final shortPlayWidth = playButtonWidthEstimate(shortRestingLabel);
    double estimatedRowWidth(List<FocusableAction> actions, {double? playWidth}) {
      if (actions.isEmpty) return 0;
      return (playWidth ?? shortPlayWidth) + (actions.length - 1) * actionSize + (actions.length - 1) * gap;
    }

    // What stays when not every button fits, by the caller's idea of "fits".
    List<FocusableAction> compactActions(bool Function(List<FocusableAction>) fits) {
      if (widget.isOffline) {
        final compact = <FocusableAction>[playAction, watchedAction];
        if (!fits(compact)) return [playAction];
        return compact;
      }

      // BACKLOG-X5 follow-up (2026-10-12, real-device report): the media
      // source badge has to survive every narrowing step - it's the only
      // entry point to the stream/local sheet (and "Request a local
      // version"), which the ⋮ menu doesn't carry. Dropping it here made
      // X5 unreachable on phones.
      // The Comments shortcut (phones and desktop, user 2026-10-22) ranks
      // above Download in every narrowing step: a row that fits only a few
      // buttons kept dropping it ("I still don't see the comments option").
      final medium = <FocusableAction>[
        playAction,
        ?scrollToCommentsAction,
        ?downloadAction,
        watchedAction,
        ?mediaSourceBadgeAction,
        ?moreActionsAction,
      ];
      if (fits(medium)) return medium;

      final compact = <FocusableAction>[
        playAction,
        ?scrollToCommentsAction,
        watchedAction,
        ?mediaSourceBadgeAction,
        ?moreActionsAction,
      ];
      if (fits(compact)) return compact;

      return [playAction, ?scrollToCommentsAction, ?mediaSourceBadgeAction, ?moreActionsAction];
    }

    Widget actionBar(List<FocusableAction> actions, {bool firstOnOwnLine = false}) {
      return FocusableActionBar(
        actions: actions,
        spacing: gap,
        firstOnOwnLine: firstOnOwnLine,
        onFocusChange: isTv ? _setTvDetailActionRowFocus : null,
        onNavigateUp: _focusAboveActionRow,
        onNavigateDown: _focusBelowActionRow,
      );
    }

    // TV screens are wide and D-pad focus should see every direct action.
    // On smaller online screens, hidden actions remain available from ⋮.
    if (isTv) return (row: actionBar(tvOnlyActions), height: actionSize);

    final bounded = maxWidth.isFinite;
    final fitsAllOnOneLine = !bounded || estimatedRowWidth(allActions, playWidth: fullPlayWidth) <= maxWidth;

    // UI-23: on a phone Play takes a line of its own, so its label fits. A phone
    // in landscape or a tablet keeps one line while everything fits on it.
    final twoLineHeight = actionSize * 2 + gap;
    final stacked =
        bounded &&
        maxHeight >= twoLineHeight &&
        PlatformDetector.isMobile(context) &&
        (PlatformDetector.isPortraitPhone(context) || !fitsAllOnOneLine);
    if (stacked) {
      // The other buttons have the whole second line: Play takes none of it.
      bool fitsSecondLine(List<FocusableAction> actions) =>
          actions.length < 2 || (actions.length - 1) * actionSize + (actions.length - 2) * gap <= maxWidth;
      final actions = fitsSecondLine(allActions) ? allActions : compactActions(fitsSecondLine);
      restingLabel = fullPlayWidth <= maxWidth ? restingLabel : shortRestingLabel;
      return (row: actionBar(actions, firstOnOwnLine: true), height: actions.length > 1 ? twoLineHeight : actionSize);
    }

    // UI-23: on one line the label shortens before a button is dropped, and
    // keeps its full text whenever the buttons that stay leave room for it.
    final actions = fitsAllOnOneLine || estimatedRowWidth(allActions) <= maxWidth
        ? allActions
        : compactActions((list) => estimatedRowWidth(list) <= maxWidth);
    final fitsFullLabel = !bounded || estimatedRowWidth(actions, playWidth: fullPlayWidth) <= maxWidth;
    restingLabel = fitsFullLabel ? restingLabel : shortRestingLabel;
    return (row: actionBar(actions), height: actionSize);
  }

  Future<void> _launchYoutubeTrailer(String youtubeKey) async {
    final uri = Uri.parse('https://www.youtube.com/watch?v=$youtubeKey');
    // Tried an in-app WebView (#29 follow-up) so trailers wouldn't leave the
    // app — reverted per user feedback: a bare YouTube webpage inside the
    // app felt worse than just opening the real YouTube app, which at least
    // has a proper native player/controls. Back to external launch pending
    // a real fix (playing the trailer through the app's own video player
    // needs a YouTube stream-extraction step, tracked separately).
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      appLogger.d('Failed to launch YouTube trailer', error: e);
      if (mounted) showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
    }
  }

  Future<void> _handleWatchedTogglePressed(MediaItem metadata) async {
    final watched = !metadata.isWatched;
    final result = await WatchActions.setWatched(context, metadata, watched: watched, offline: widget.isOffline);
    if (!mounted) return;
    if (result.library?.status == WatchServiceStatus.done) _watchStateChanged = true;
    showWatchStateResult(context, result, watched: watched);
  }

  Widget _buildWatchedToggleButton(
    MediaItem metadata,
    ButtonStyle Function({Color? foregroundColor, EdgeInsetsGeometry? padding, required bool showFocus})
    actionButtonStyle,
    double tvScale, {
    bool showFocus = false,
  }) {
    final actionSize = PlatformDetector.isTV() ? _tvDetailActionSize * tvScale : 48.0;
    return _expandingIconActionButton(
      context,
      icon: AppIcon(metadata.isWatched ? Symbols.remove_done_rounded : Symbols.check_rounded, fill: 1),
      onPressed: () => unawaited(_handleWatchedTogglePressed(metadata)),
      label: metadata.isWatched ? t.tooltips.markAsUnwatched : t.tooltips.markAsWatched,
      showFocus: showFocus,
      actionSize: actionSize,
      tvScale: tvScale,
      actionButtonStyle: actionButtonStyle,
    );
  }

  Widget _buildMoreActionsButton(
    MediaItem metadata,
    ButtonStyle Function({Color? foregroundColor, EdgeInsetsGeometry? padding, required bool showFocus})
    actionButtonStyle,
    double tvScale, {
    VoidCallback? onPlayTrailer,
    bool showFocus = false,
  }) {
    final actionSize = PlatformDetector.isTV() ? _tvDetailActionSize * tvScale : 48.0;
    return MediaContextMenu(
      key: _contextMenuKey,
      item: metadata,
      onRefresh: (itemId) => unawaited(_refreshItemInPlace(itemId)),
      onPlayTrailer: onPlayTrailer,
      child: Builder(
        builder: (buttonContext) => _expandingIconActionButton(
          buttonContext,
          icon: const AppIcon(Symbols.more_vert_rounded, fill: 1),
          onPressed: () {
            final renderBox = buttonContext.findRenderObject() as RenderBox?;
            if (renderBox != null) {
              final position = renderBox.localToGlobal(renderBox.size.center(Offset.zero));
              _contextMenuKey.currentState?.showContextMenu(buttonContext, position: position);
            }
          },
          label: t.tooltips.moreOptions,
          showFocus: showFocus,
          actionSize: actionSize,
          tvScale: tvScale,
          actionButtonStyle: actionButtonStyle,
        ),
      ),
    );
  }

  Future<void> _handleDownloadButtonPressed(MediaItem metadata) async {
    final downloadProvider = context.read<DownloadProvider>();
    final globalKey = metadata.globalKey;
    final ruleKey = _syncRuleKeyForMetadata(context, downloadProvider, metadata);
    final progress = downloadProvider.getProgress(globalKey);

    if (downloadProvider.isQueueing(globalKey) ||
        progress?.status == DownloadStatus.queued ||
        progress?.status == DownloadStatus.downloading) {
      return;
    }

    if (progress?.status == DownloadStatus.paused) {
      final client = _getMediaClientForMetadata(context);
      if (client == null) return;
      await downloadProvider.resumeDownload(globalKey, client);
      if (mounted) showAppSnackBar(context, t.downloads.downloadResumed);
      return;
    }

    if (progress?.status == DownloadStatus.failed) {
      final client = _getMediaClientForMetadata(context);
      if (client == null) return;

      final versionConfig = await _resolveDownloadVersion(context, metadata, client);
      if (versionConfig == null || !mounted) return;

      if (!await confirmTagRuleDownload(context, metadata) || !mounted) return;
      await downloadProvider.deleteDownload(globalKey);
      try {
        await downloadProvider.queueDownload(metadata, client, versionConfig: versionConfig);
        if (mounted) showSuccessSnackBar(context, t.downloads.downloadQueued);
      } on CellularDownloadBlockedException {
        if (mounted) showErrorSnackBar(context, t.settings.cellularDownloadBlocked);
      } on TagRuleDownloadBlockedException catch (e) {
        if (mounted) showErrorSnackBar(context, e.message);
      }
      return;
    }

    if (progress?.status == DownloadStatus.cancelled) {
      final retry = await showConfirmDialog(
        context,
        title: t.downloads.cancelledDownloadTitle,
        message: t.downloads.cancelledDownloadMessage,
        cancelText: t.common.delete,
        confirmText: t.common.retry,
      );

      if (!retry && mounted) {
        await downloadProvider.deleteDownload(globalKey);
        if (mounted) showSuccessSnackBar(context, t.downloads.downloadDeleted);
      } else if (retry && mounted) {
        final client = _getMediaClientForMetadata(context);
        if (client == null) return;

        final versionConfig = await _resolveDownloadVersion(context, metadata, client);
        if (versionConfig == null || !mounted) return;

        if (!await confirmTagRuleDownload(context, metadata) || !mounted) return;
        await downloadProvider.deleteDownload(globalKey);
        try {
          await downloadProvider.queueDownload(metadata, client, versionConfig: versionConfig);
          if (mounted) showSuccessSnackBar(context, t.downloads.downloadQueued);
        } on CellularDownloadBlockedException {
          if (mounted) showErrorSnackBar(context, t.settings.cellularDownloadBlocked);
        } on TagRuleDownloadBlockedException catch (e) {
          if (mounted) showErrorSnackBar(context, e.message);
        }
      }
      return;
    }

    if (progress?.status == DownloadStatus.partial) {
      if (downloadProvider.hasSyncRule(ruleKey)) {
        await _showSyncRuleActions(context, downloadProvider, metadata, ruleKey: ruleKey, downloadGlobalKey: globalKey);
        return;
      }

      final client = _getMediaClientForMetadata(context);
      if (client == null) return;

      final versionConfig = await _resolveDownloadVersion(context, metadata, client);
      if (versionConfig == null || !mounted) return;

      final count = await downloadProvider.queueMissingEpisodes(metadata, client, versionConfig: versionConfig);
      if (mounted) {
        final message = count > 0 ? t.downloads.episodesQueued(count: count) : t.downloads.allEpisodesAlreadyDownloaded;
        showAppSnackBar(context, message);
      }
      return;
    }

    if (downloadProvider.isDownloaded(globalKey)) {
      if (downloadProvider.hasSyncRule(ruleKey)) {
        await _showSyncRuleActions(context, downloadProvider, metadata, ruleKey: ruleKey, downloadGlobalKey: globalKey);
        return;
      }

      final canDownloadMore = metadata.isShow || metadata.isSeason;
      Future<void> confirmAndDelete() async {
        final confirmed = await showDeleteConfirmation(
          context,
          title: t.downloads.deleteDownload,
          message: t.downloads.deleteConfirm(title: metadata.displayTitle),
        );
        if (confirmed && mounted) {
          await downloadProvider.deleteDownload(globalKey);
          if (mounted) showSuccessSnackBar(context, t.downloads.downloadDeleted);
        }
      }

      if (!canDownloadMore) {
        await confirmAndDelete();
        return;
      }

      final client = _getMediaClientForMetadata(context);
      if (client == null) return;
      try {
        final result = await showDownloadOptionsAndQueue(
          context,
          metadata: metadata,
          client: client,
          downloadProvider: downloadProvider,
          onDelete: confirmAndDelete,
        );
        if (result == null || !mounted) return;
        showSuccessSnackBar(context, result.toSnackBarMessage());
      } on CellularDownloadBlockedException {
        if (mounted) showErrorSnackBar(context, t.settings.cellularDownloadBlocked);
      } on TagRuleDownloadBlockedException catch (e) {
        if (mounted) showErrorSnackBar(context, e.message);
      }
      return;
    }

    final client = _getMediaClientForMetadata(context);
    if (client == null) return;

    try {
      final result = await showDownloadOptionsAndQueue(
        context,
        metadata: metadata,
        client: client,
        downloadProvider: downloadProvider,
      );
      if (result == null || !mounted) return;

      showSuccessSnackBar(context, result.toSnackBarMessage());
    } on CellularDownloadBlockedException {
      if (mounted) showErrorSnackBar(context, t.settings.cellularDownloadBlocked);
    } on TagRuleDownloadBlockedException catch (e) {
      if (mounted) showErrorSnackBar(context, e.message);
    }
  }

  Widget _buildDownloadButton(
    MediaItem metadata,
    ButtonStyle Function({Color? foregroundColor, EdgeInsetsGeometry? padding, required bool showFocus})
    actionButtonStyle,
    double tvScale, {
    bool showFocus = false,
  }) {
    final actionSize = PlatformDetector.isTV() ? _tvDetailActionSize * tvScale : 48.0;
    Widget expandingButton({
      required Widget icon,
      required VoidCallback? onPressed,
      String label = '',
      Color? foregroundColor,
    }) => _expandingIconActionButton(
      context,
      icon: icon,
      onPressed: onPressed,
      label: label,
      foregroundColor: foregroundColor,
      showFocus: showFocus,
      actionSize: actionSize,
      tvScale: tvScale,
      actionButtonStyle: actionButtonStyle,
    );

    return Consumer<DownloadProvider>(
      builder: (context, downloadProvider, _) {
        final globalKey = metadata.globalKey;
        final ruleKey = _syncRuleKeyForMetadata(context, downloadProvider, metadata);
        final progress = downloadProvider.getProgress(globalKey);
        final isQueueing = downloadProvider.isQueueing(globalKey);

        // Debug logging
        if (progress != null) {
          appLogger.d('UI rebuilding for $globalKey: status=${progress.status}, progress=${progress.progress}%');
        }

        // State 1: Queueing (building download queue)
        if (isQueueing) {
          return expandingButton(
            icon: LoadingIndicatorBox(size: PlatformDetector.isTV() ? 21.0 * tvScale : 20.0),
            onPressed: null,
          );
        }

        // State 2: Queued (waiting to download)
        if (progress?.status == DownloadStatus.queued) {
          final currentFile = progress?.currentFile;
          final tooltip = currentFile != null && currentFile.contains('episodes')
              ? t.downloads.queuedFilesTooltip(files: currentFile)
              : t.downloads.queuedTooltip;

          return expandingButton(
            onPressed: null,
            label: tooltip,
            icon: const AppIcon(Symbols.schedule_rounded, fill: 1),
          );
        }

        // State 3: Downloading (active download)
        if (progress?.status == DownloadStatus.downloading) {
          // Show episode count in tooltip for shows/seasons
          final currentFile = progress?.currentFile;
          final tooltip = currentFile != null && currentFile.contains('episodes')
              ? t.downloads.downloadingFilesTooltip(files: currentFile)
              : t.downloads.downloadingTooltip;

          return expandingButton(
            onPressed: null,
            label: tooltip,
            icon: _buildRadialProgress(progress?.progressPercent),
          );
        }

        // State 4: Paused (can resume)
        if (progress?.status == DownloadStatus.paused) {
          return expandingButton(
            onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
            icon: const AppIcon(Symbols.pause_circle_outline_rounded, fill: 1),
            label: t.downloads.resumeDownload,
            foregroundColor: Colors.amber,
          );
        }

        // State 5: Failed (can retry)
        if (progress?.status == DownloadStatus.failed) {
          return expandingButton(
            onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
            icon: const AppIcon(Symbols.error_outline_rounded, fill: 1),
            label: t.downloads.retryDownload,
            foregroundColor: Colors.red,
          );
        }

        // State 6: Cancelled (can delete or retry)
        if (progress?.status == DownloadStatus.cancelled) {
          return expandingButton(
            onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
            icon: const AppIcon(Symbols.cancel_rounded, fill: 1),
            label: t.downloads.cancelledDownload,
            foregroundColor: Colors.grey,
          );
        }

        // State 7: Partial Download (some episodes downloaded, not all)
        if (progress?.status == DownloadStatus.partial) {
          final hasSyncRule = downloadProvider.hasSyncRule(ruleKey);
          final currentFile = progress?.currentFile;

          if (hasSyncRule) {
            // Synced partial — this is the normal state for sync rules
            final syncRule = downloadProvider.getSyncRule(ruleKey);
            final isEnabled = syncRule?.enabled ?? true;
            final tooltip = currentFile != null
                ? t.downloads.syncingFile(
                    file: currentFile,
                    status: t.downloads.keepNUnwatched(count: syncRule?.episodeCount.toString() ?? '?'),
                  )
                : t.downloads.keepSynced;

            return expandingButton(
              onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
              label: tooltip,
              icon: AppIcon(isEnabled ? Symbols.sync_rounded : Symbols.sync_disabled_rounded, fill: 1),
              foregroundColor: isEnabled ? Colors.teal : Colors.grey,
            );
          }

          final tooltip = currentFile != null
              ? t.downloads.downloadedFileClickToComplete(file: currentFile)
              : t.downloads.partialDownloadClickToComplete;

          return expandingButton(
            onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
            label: tooltip,
            icon: const AppIcon(Symbols.downloading_rounded, fill: 1),
            foregroundColor: Colors.orange,
          );
        }

        // State 8: Downloaded/Completed (can delete)
        if (downloadProvider.isDownloaded(globalKey)) {
          final hasSyncRule = downloadProvider.hasSyncRule(ruleKey);

          if (hasSyncRule) {
            // Synced + complete — show sync icon
            final syncRule = downloadProvider.getSyncRule(ruleKey);
            final isEnabled = syncRule?.enabled ?? true;
            return expandingButton(
              onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
              icon: AppIcon(isEnabled ? Symbols.sync_rounded : Symbols.sync_disabled_rounded, fill: 1),
              label: t.downloads.keepNUnwatched(count: syncRule?.episodeCount.toString() ?? '?'),
              foregroundColor: isEnabled ? Colors.teal : Colors.grey,
            );
          }

          // Shows/seasons may have more episodes to fetch; movies/episodes don't.
          final canDownloadMore = metadata.isShow || metadata.isSeason;

          return expandingButton(
            onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
            icon: const AppIcon(Symbols.download_rounded, fill: 1),
            label: canDownloadMore ? t.downloads.manage : t.downloads.deleteDownload,
            foregroundColor: Colors.orange,
          );
        }

        // State 9: Not downloaded (default - can download)
        return expandingButton(
          onPressed: () => unawaited(_handleDownloadButtonPressed(metadata)),
          icon: const AppIcon(Symbols.download_rounded, fill: 1),
          label: t.downloads.downloadNow,
        );
      },
    );
  }

  /// BACKLOG-X5: whether the plugin has enabled stream replacement for the
  /// active profile (synced; the plugin re-checks server-side).
  bool _canReplaceStream() {
    if (!(_metadata.isMovie || _metadata.isShow)) return false;
    final id = context.read<ActiveProfileProvider>().activeId ?? '';
    return SettingsService.instance.read(
      id.isEmpty ? SettingsService.allowStreamReplace : SettingsService.allowStreamReplaceForProfile(id),
    );
  }

  /// BACKLOG-X5: confirm, then ask the plugin to delete the stream copy
  /// (file first, then Seerr) and file a download request as this user.
  Future<void> _replaceStreamWithLocal() async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.mediaSourceBadges.replaceConfirmTitle,
      message: t.mediaSourceBadges.replaceConfirmMessage,
      confirmText: t.mediaSourceBadges.replaceConfirmButton,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    final client = getServerBoundMediaClient(context);
    if (client is! JellyfinClient) return;

    showLoadingDialog(context);
    SeerrRemovalResult result;
    try {
      final tmdbId = (await client.fetchExternalIds(_metadata.id)).tmdb;
      if (tmdbId == null) {
        result = const SeerrRemovalResult(error: 'no TMDB id for this title');
      } else {
        final sync = ScrunchSyncClient(
          baseUrl: client.connection.baseUrl,
          accessToken: client.connection.accessToken,
          deviceId: client.connection.deviceId,
        );
        result = await sync.replaceStream(tmdbId: tmdbId, isMovie: _metadata.isMovie);
        sync.dispose();
      }
    } catch (e) {
      result = SeerrRemovalResult(error: e.toString());
    }
    if (!mounted) return;
    Navigator.pop(context);
    if (result.ok && result.requested) {
      showSuccessSnackBar(context, t.mediaSourceBadges.replaceDone);
    } else {
      showErrorSnackBar(context, t.mediaSourceBadges.replaceFailed(reason: result.error ?? 'unknown'));
    }
  }
}
