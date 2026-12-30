part of '../../media_detail_screen.dart';

/// The hero, title, overview, badges and buttons.
extension _MediaDetailHeader on _MediaDetailScreenState {
  /// The round back / up / home buttons in the corner, through the shared
  /// [TitlePageCornerButtons]: with [scrollOffset] (the scrolling layout) a
  /// scrim comes in behind them once the page scrolls (UI-26).
  Widget _buildDetailLeadingButtons(BuildContext context, {ValueListenable<double>? scrollOffset}) {
    return TitlePageCornerButtons(
      scrollOffset: scrollOffset,
      buttons: [
        AppBarBackButton(
          style: BackButtonStyle.circular,
          focusNode: _backButtonFocusNode,
          onNavigateRight: _showHomeAndUpButtons ? _upOneLevelFocusNode.requestFocus : null,
          onPressed: () => Navigator.pop(context, _watchStateChanged),
        ),
        if (_showHomeAndUpButtons) ...[
          CircularIconActionButton(
            icon: Symbols.arrow_upward_rounded,
            semanticLabel: t.common.upOneLevel,
            focusNode: _upOneLevelFocusNode,
            onNavigateLeft: _backButtonFocusNode.requestFocus,
            onNavigateRight: _showHomeButton ? _homeButtonFocusNode.requestFocus : null,
            onPressed: _goUpOneLevel,
          ),
          if (_showHomeButton)
            CircularIconActionButton(
              icon: Symbols.home_rounded,
              semanticLabel: t.common.home,
              focusNode: _homeButtonFocusNode,
              onNavigateLeft: _upOneLevelFocusNode.requestFocus,
              onPressed: _goHome,
            ),
        ],
      ],
    );
  }

  /// Build title text widget for clear logo fallback.
  ///
  /// BACKLOG-Y4 phase 2: now a thin call into the shared [DetailTitleText]
  /// (also used by `request_detail_screen.dart`'s three title call sites)
  /// — `color`/`shadowColor` used to default silently to white/black here;
  /// now explicit, since the shared widget makes no such assumption (see
  /// its own doc comment for why: Discovery's titles need the opposite
  /// default in some cases).
  Widget _buildDetailTitle(
    BuildContext context,
    String title, {
    double? fontSize,
    FontWeight fontWeight = FontWeight.bold,
    double shadowBlur = 8,
    Color? color,
    Color? shadowColor,
    TextAlign? textAlign,
    AlignmentGeometry alignment = Alignment.centerLeft,
  }) {
    return DetailTitleText(
      title,
      fontSize: fontSize,
      fontWeight: fontWeight,
      shadowBlur: shadowBlur,
      color: color ?? Colors.white,
      shadowColor: shadowColor,
      textAlign: textAlign,
      alignment: alignment,
    );
  }

  /// Build radial progress indicator for download button
  /// If progressPercent is null or 0, shows indeterminate spinner
  Widget _buildRadialProgress(double? progressPercent) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = PlatformDetector.isTV() ? 26.0 : 20.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: .center,
        children: [
          // Background circle (only show if we have determinate progress)
          if (progressPercent != null && progressPercent > 0)
            CircularProgressIndicator(
              value: 1.0,
              strokeWidth: 2.0,
              valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary.withValues(alpha: 0.2)),
            ),
          // Progress circle (indeterminate if no progress, determinate otherwise)
          CircularProgressIndicator(
            value: (progressPercent != null && progressPercent > 0) ? progressPercent : null, // null = indeterminate
            strokeWidth: 2.0,
            valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
          ),
        ],
      ),
    );
  }

  /// Build action buttons row (play, shuffle, download, mark watched)
  /// Build a metadata chip with optional leading icon or widget
  Widget _buildMetadataChip(String text, {IconData? icon, Widget? leading}) {
    final colorScheme = Theme.of(context).colorScheme;
    final isTv = PlatformDetector.isTV();
    final resolvedLeading =
        leading ??
        (icon != null ? AppIcon(icon, fill: 1, color: colorScheme.onSecondaryContainer, size: isTv ? 20 : 16) : null);

    return DetailPillChip(
      label: text,
      backgroundColor: colorScheme.secondaryContainer.withValues(alpha: 0.8),
      foregroundColor: colorScheme.onSecondaryContainer,
      horizontalPadding: isTv ? 14 : 12,
      verticalPadding: isTv ? 8 : 6,
      fontSize: isTv ? 16 : 13,
      leading: resolvedLeading,
      leadingGap: isTv ? 6 : 4,
    );
  }

  /// Build a rating chip that shows a source icon when available,
  /// falling back to a generic Material icon.
  Widget _buildRatingChip(String? imageUri, double value, IconData fallbackIcon) {
    final colorScheme = Theme.of(context).colorScheme;
    final isTv = PlatformDetector.isTV();
    return MediaRatingBadge.chip(
      imageUri: imageUri,
      value: value,
      fallbackIcon: fallbackIcon,
      foregroundColor: colorScheme.onSecondaryContainer,
      backgroundColor: colorScheme.secondaryContainer.withValues(alpha: 0.8),
      iconSize: isTv ? 20 : 16,
      spacing: isTv ? 6 : 4,
      padding: EdgeInsets.symmetric(horizontal: isTv ? 14 : 12, vertical: isTv ? 8 : 6),
      textStyle: TextStyle(color: colorScheme.onSecondaryContainer, fontSize: isTv ? 16 : 13, fontWeight: .w600),
    );
  }

  /// Build all rating chips for the metadata.
  /// When both critic and audience ratings are from Rotten Tomatoes,
  /// they are combined into a single badge.
  List<Widget> _buildRatingChips(MediaItem metadata) {
    final chips = <Widget>[];
    // Plex-only fields (audienceRating / ratingImage / audienceRatingImage)
    // — Jellyfin lacks rating-source attribution. Pull them via a typed
    // narrow so the rest of the chip layout stays backend-neutral.
    final plex = metadata is PlexMediaItem ? metadata : null;
    final audienceRating = plex?.audienceRating;
    final ratingImage = plex?.ratingImage;
    final audienceRatingImage = plex?.audienceRatingImage;
    final bothRT =
        metadata.rating != null &&
        audienceRating != null &&
        isRottenTomatoes(ratingImage) &&
        isRottenTomatoes(audienceRatingImage);

    if (bothRT) {
      chips.add(_buildCombinedRtChip(ratingImage, metadata.rating!, audienceRatingImage, audienceRating));
    } else {
      if (metadata.rating != null) {
        chips.add(_buildRatingChip(ratingImage, metadata.rating!, Symbols.star_rounded));
      }
      if (audienceRating != null) {
        chips.add(_buildRatingChip(audienceRatingImage, audienceRating, Symbols.people_rounded));
      }
    }

    // Friends' aggregate rating chip (BACKLOG-U3) and the scrob own-rating
    // chip (BACKLOG-U6 follow-up, 2026-09-10 user request: "I would like
    // this at the top next to the other ratings") — both built first so
    // earlier chips' right-arrow keys can be wired to whichever of these
    // actually exist, in this same left-to-right order.
    final scrobChip = _buildScrobRatingChip();
    final friendsChip = _buildFriendsRatingChip(onNavigateRight: scrobChip?.focusNode);

    // User rating chip (tappable)
    if (!widget.isOffline) {
      chips.add(_buildUserRatingChip(metadata, onNavigateRight: friendsChip?.focusNode ?? scrobChip?.focusNode));
    }

    if (friendsChip != null) chips.add(friendsChip.widget);
    if (scrobChip != null) chips.add(scrobChip.widget);

    return chips;
  }

  /// The "Friends" rating chip (BACKLOG-U3) — null when there's nothing
  /// to show yet (not loaded, or no friend has touched this title).
  /// Returned alongside its focus node so [_buildRatingChips] can wire
  /// the user rating chip's right-arrow into it. [onNavigateRight] chains
  /// into the scrob chip when it exists (BACKLOG-U6 follow-up), same
  /// pattern [_buildUserRatingChip] already uses to chain into this one.
  ({Widget widget, FocusNode focusNode})? _buildFriendsRatingChip({FocusNode? onNavigateRight}) {
    final activity = _friendsActivityForChip;
    if (activity == null || activity.isEmpty) return null;

    final rated = activity.where((a) => a.rating != null).toList();
    final label = rated.isNotEmpty
        ? formatRating(rated.map((a) => a.rating!).reduce((a, b) => a + b) / rated.length / 2.0)
        : t.trakt.friendsWatchedCount(count: activity.length);

    void activate() => scrollContextToCenter(_friendsRailKey.currentContext);

    final widget = ListenableBuilder(
      listenable: _friendsRatingChipFocusNode,
      builder: (context, _) {
        final colorScheme = Theme.of(context).colorScheme;
        // Feature 75: the wrapper's accent ring shows focus; the chip keeps its own colours.
        final bgColor = colorScheme.secondaryContainer.withValues(alpha: 0.8);
        final fgColor = colorScheme.onSecondaryContainer;

        return FocusableWrapper(
          focusNode: _friendsRatingChipFocusNode,
          onSelect: activate,
          borderRadius: 100,
          disableScale: true,
          useBackgroundFocus: true,
          onKeyEvent: (_, event) {
            if (!event.isActionable) return KeyEventResult.ignored;
            final key = event.logicalKey;
            if (key.isDownKey) {
              _playButtonFocusNode.requestFocus();
              return KeyEventResult.handled;
            }
            if (key.isUpKey) {
              _focusAboveRatingChips();
              return KeyEventResult.handled;
            }
            if (key.isLeftKey) {
              _ratingChipFocusNode.requestFocus();
              return KeyEventResult.handled;
            }
            if (key.isRightKey) {
              // Chains into the scrob chip when it exists, same reasoning
              // as _buildUserRatingChip's own right-arrow chaining.
              if (onNavigateRight != null) onNavigateRight.requestFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: GestureDetector(
            onTap: activate,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: bgColor, borderRadius: const BorderRadius.all(Radius.circular(100))),
              child: Row(
                mainAxisSize: .min,
                children: [
                  AppIcon(Symbols.group_rounded, fill: 1, color: fgColor, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(color: fgColor, fontSize: 13, fontWeight: .w500),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return (widget: widget, focusNode: _friendsRatingChipFocusNode);
  }

  /// The scrob own-rating chip (BACKLOG-U6 follow-up, 2026-09-10 user
  /// request: "I would like this at the top next to the other ratings...
  /// under the Jellyfin one") — same pattern as [_buildFriendsRatingChip]:
  /// a compact summary up here, tapping scrolls down to the full
  /// `ScrobRatingsSection` (kept, not replaced — it also shows friends'
  /// ratings and the "Rate" action, neither of which fit in a chip). Null
  /// when there's nothing to show yet (not loaded, or the viewer hasn't
  /// rated this on scrob).
  ({Widget widget, FocusNode focusNode})? _buildScrobRatingChip() {
    final own = _scrobOwnRatingForChip;
    if (own == null) return null;

    final label = formatRating(own.rating / 2.0);

    void activate() => scrollContextToCenter(_friendsRailKey.currentContext);

    final widget = ListenableBuilder(
      listenable: _scrobRatingChipFocusNode,
      builder: (context, _) {
        final colorScheme = Theme.of(context).colorScheme;
        // Feature 75: the wrapper's accent ring shows focus; the chip keeps its own colours.
        final bgColor = colorScheme.secondaryContainer.withValues(alpha: 0.8);
        final fgColor = colorScheme.onSecondaryContainer;

        return FocusableWrapper(
          focusNode: _scrobRatingChipFocusNode,
          onSelect: activate,
          borderRadius: 100,
          disableScale: true,
          useBackgroundFocus: true,
          onKeyEvent: (_, event) {
            if (!event.isActionable) return KeyEventResult.ignored;
            final key = event.logicalKey;
            if (key.isDownKey) {
              _playButtonFocusNode.requestFocus();
              return KeyEventResult.handled;
            }
            if (key.isUpKey) {
              _focusAboveRatingChips();
              return KeyEventResult.handled;
            }
            if (key.isLeftKey) {
              // Falls back to the user rating chip directly when there's
              // no Friends chip between them - same "nothing to the left
              // of the first real chip" reasoning _buildUserRatingChip's
              // own left-arrow handling already uses.
              (_friendsActivityForChip?.isNotEmpty == true ? _friendsRatingChipFocusNode : _ratingChipFocusNode)
                  .requestFocus();
              return KeyEventResult.handled;
            }
            if (key.isRightKey) return KeyEventResult.handled; // consume — last chip
            return KeyEventResult.ignored;
          },
          child: GestureDetector(
            onTap: activate,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: bgColor, borderRadius: const BorderRadius.all(Radius.circular(100))),
              child: Row(
                mainAxisSize: .min,
                children: [
                  Image.asset('assets/scrob_mark.png', width: 16, height: 16),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(color: fgColor, fontSize: 13, fontWeight: .w500),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return (widget: widget, focusNode: _scrobRatingChipFocusNode);
  }

  Widget _buildUserRatingChip(MediaItem metadata, {FocusNode? onNavigateRight}) {
    final mediaClient = _getMediaClientForMetadata(context);
    final isNumeric = mediaClient?.capabilities.numericUserRating ?? true;
    final hasRating = metadata.userRating != null && metadata.userRating! > 0;
    final starValue = hasRating ? metadata.userRating! / 2.0 : 0.0;
    final active = isNumeric ? hasRating : metadata.isFavorite == true;

    final iconData = isNumeric ? Symbols.star_rounded : Symbols.favorite_rounded;
    final activeIconColor = isNumeric ? Colors.amber : Colors.redAccent;
    // Numeric backends show the formatted rating when set; favorite backends
    // rely on the filled heart to communicate the favorite state and keep the
    // "Rate" label as the action prompt either way.
    final label = isNumeric && hasRating ? formatRating(starValue) : t.mediaMenu.rate;

    return ListenableBuilder(
      listenable: _ratingChipFocusNode,
      builder: (context, _) {
        void activate() => _showRatingDialog(context, metadata);
        final colorScheme = Theme.of(context).colorScheme;
        final isKeyboardMode = InputModeTracker.isKeyboardMode(context);
        final showFocus = _ratingChipFocusNode.hasFocus && isKeyboardMode;
        // Feature 75: the wrapper's accent ring shows focus; the chip keeps its own colours.
        final bgColor = colorScheme.secondaryContainer.withValues(alpha: 0.8);
        final fgColor = colorScheme.onSecondaryContainer;

        return FocusableWrapper(
          focusNode: _ratingChipFocusNode,
          onSelect: activate,
          borderRadius: 100,
          disableScale: true,
          useBackgroundFocus: true,
          onKeyEvent: (_, event) {
            if (!event.isActionable) return KeyEventResult.ignored;
            final key = event.logicalKey;
            if (key.isDownKey) {
              _playButtonFocusNode.requestFocus();
              return KeyEventResult.handled;
            }
            if (key.isUpKey) {
              _focusAboveRatingChips();
              return KeyEventResult.handled;
            }
            if (key.isLeftKey) {
              return KeyEventResult.handled; // consume — single chip, nothing beside it (#1181)
            }
            if (key.isRightKey) {
              // BACKLOG-U3: right goes to the Friends chip when it exists,
              // otherwise consume like before (#1181).
              if (onNavigateRight != null) onNavigateRight.requestFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: GestureDetector(
            onTap: activate,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: bgColor, borderRadius: const BorderRadius.all(Radius.circular(100))),
              child: Row(
                mainAxisSize: .min,
                children: [
                  AppIcon(
                    iconData,
                    fill: active ? 1 : 0,
                    color: showFocus ? fgColor : (active ? activeIconColor : fgColor),
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(color: fgColor, fontSize: 13, fontWeight: .w500),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Build a combined RT chip showing critic + audience side by side.
  Widget _buildCombinedRtChip(
    String? criticImageUri,
    double criticValue,
    String? audienceImageUri,
    double audienceValue,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final textStyle = TextStyle(color: colorScheme.onSecondaryContainer, fontSize: 13, fontWeight: .w500);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.8),
        borderRadius: const BorderRadius.all(Radius.circular(100)),
      ),
      child: Row(
        mainAxisSize: .min,
        children: [
          MediaRatingBadge.inline(
            imageUri: criticImageUri,
            value: criticValue,
            fallbackIcon: Symbols.star_rounded,
            foregroundColor: colorScheme.onSecondaryContainer,
            iconSize: 16,
            spacing: 4,
            textStyle: textStyle,
          ),
          const SizedBox(width: 10),
          MediaRatingBadge.inline(
            imageUri: audienceImageUri,
            value: audienceValue,
            fallbackIcon: Symbols.people_rounded,
            foregroundColor: colorScheme.onSecondaryContainer,
            iconSize: 16,
            spacing: 4,
            textStyle: textStyle,
          ),
        ],
      ),
    );
  }

  Widget? _buildOfflineArtworkIfAvailable(
    BuildContext context, {
    required Iterable<String?> artworkPaths,
    required BoxFit fit,
    required ImageType imageType,
    Alignment alignment = Alignment.center,
    Widget Function(BuildContext, String, dynamic)? errorWidget,
  }) {
    if (!widget.isOffline || _metadata.serverId == null) return null;

    for (final artworkPath in artworkPaths) {
      final localPath = _offlineArtworkLocalPath(context, artworkPath);
      if (localPath == null) continue;

      return OptimizedMediaImage(
        client: null,
        imagePath: null,
        localFilePath: localPath,
        fit: fit,
        alignment: alignment,
        imageType: imageType,
        errorWidget: errorWidget,
      );
    }

    return null;
  }

  Widget _buildHeroNetworkArtwork(
    BuildContext context, {
    required MediaServerClient? client,
    required List<String> artworkPaths,
    required Size mediaSize,
    required double dpr,
    required int memCacheHeight,
    int index = 0,
  }) {
    if (index >= artworkPaths.length) return const PlaceholderContainer();

    final imageUrl = MediaImageHelper.getOptimizedImageUrl(
      client: client,
      thumbPath: artworkPaths[index],
      maxWidth: mediaSize.width,
      maxHeight: mediaSize.height * 0.6,
      devicePixelRatio: dpr,
      imageType: ImageType.art,
    );
    if (imageUrl.isEmpty) {
      return _buildHeroNetworkArtwork(
        context,
        client: client,
        artworkPaths: artworkPaths,
        mediaSize: mediaSize,
        dpr: dpr,
        memCacheHeight: memCacheHeight,
        index: index + 1,
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheManager: ArtworkCacheManager.instance,
      fit: BoxFit.cover,
      memCacheHeight: memCacheHeight,
      placeholder: (context, url) => const PlaceholderContainer(),
      errorBuilder: (context, error, stackTrace) => _buildHeroNetworkArtwork(
        context,
        client: client,
        artworkPaths: artworkPaths,
        mediaSize: mediaSize,
        dpr: dpr,
        memCacheHeight: memCacheHeight,
        index: index + 1,
      ),
    );
  }

  bool get _showCommentsSection =>
      _commentsAvailable && (_traktIds?.hasAny ?? false) && (_metadata.isMovie || _metadata.isShow);

  /// BACKLOG-U3 — same gating shape as [_showCommentsSection]. The
  /// section itself further hides when no friend has touched this
  /// title (see `TraktFriendsActivitySection`'s own empty-state doc),
  /// so this only needs to gate on availability/id/media-type.
  bool get _showFriendsActivitySection =>
      _friendsActivityAvailable && (_traktIds?.hasAny ?? false) && (_metadata.isMovie || _metadata.isShow);

  /// BACKLOG-U6 — separate, additive section alongside
  /// [_showFriendsActivitySection] above, not a replacement (per the
  /// user's explicit direction). Gated on `_traktIds?.tmdb` specifically
  /// (not just `.hasAny`) since scrob's rating lookup needs a real tmdb id,
  /// unlike Trakt's own sections which accept any resolved id type.
  /// Your own Rate tile needs only a Scrob connection; friends' ratings in the rail still follow
  /// "Show friends' Scrob ratings" (inside the rail).
  bool get _showScrobRatingsSection =>
      _scrobRatingsConnected && (_traktIds?.tmdb != null) && (_metadata.isMovie || _metadata.isShow);

  /// Feature 55 / BACKLOG-AA32: the one Friends rail — your rate tile plus a
  /// card per friend from every tracker. Shown when either source can
  /// contribute; the rail hides itself if it ends up with nothing to show.
  bool get _showFriendsRail => _showFriendsActivitySection || _showScrobRatingsSection;

  Widget _buildDetailLogoOrTitle(
    BuildContext context,
    MediaItem metadata, {
    required double width,
    required double height,
    required Widget Function(BuildContext context, String title) titleBuilder,
    Alignment alignment = Alignment.centerLeft,
  }) {
    Widget titleFallback(BuildContext context) => titleBuilder(context, metadata.displayTitle);

    if (metadata.clearLogoPath == null) {
      return SizedBox(width: width, height: height, child: titleFallback(context));
    }

    return SizedBox(
      width: width,
      height: height,
      child: Builder(
        builder: (context) {
          final localArtwork = _buildOfflineArtworkIfAvailable(
            context,
            artworkPaths: [metadata.clearLogoPath],
            fit: BoxFit.contain,
            alignment: alignment,
            imageType: ImageType.logo,
            errorWidget: (context, url, error) => titleFallback(context),
          );
          if (localArtwork != null) return localArtwork;

          final client = _getArtworkMediaClient(context);
          final dpr = MediaImageHelper.effectiveDevicePixelRatio(context);
          final logoUrl = MediaImageHelper.getOptimizedImageUrl(
            client: client,
            thumbPath: metadata.clearLogoPath,
            maxWidth: width,
            maxHeight: height,
            devicePixelRatio: dpr,
            imageType: ImageType.logo,
          );

          if (logoUrl.isEmpty) return titleFallback(context);

          return blurArtwork(
            CachedNetworkImage(
              imageUrl: logoUrl,
              cacheManager: ArtworkCacheManager.instance,
              filterQuality: FilterQuality.medium,
              fit: BoxFit.contain,
              alignment: alignment,
              memCacheWidth: (width * dpr).clamp(200, 1000).round(),
              placeholder: (context, url) => const SizedBox.shrink(),
              errorBuilder: (context, error, stackTrace) => titleFallback(context),
            ),
            sigma: 10,
            clip: false,
          );
        },
      ),
    );
  }

  /// The Overview text with its keyboard-focus ring (focusable so Down from the
  /// actions and Up from the episodes can land on it).
  Widget _buildOverviewBlock(MediaItem metadata, ThemeData theme, {required int maxLines, Key? key}) {
    return Focus(
      key: key,
      focusNode: _overviewFocusNode,
      onKeyEvent: _handleOverviewKeyEvent,
      child: ListenableBuilder(
        listenable: _overviewFocusNode,
        builder: (context, _) {
          final showFocus = _overviewFocusNode.hasFocus && InputModeTracker.isKeyboardMode(context);
          return AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(4),
            // Feature 75: the shared accent ring.
            decoration: FocusTheme.focusDecoration(context, isFocused: showFocus, borderRadius: 8),
            child: CollapsibleText(
              text: metadata.summary!,
              maxLines: maxLines,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
          );
        },
      ),
    );
  }

  /// Desktop hero (BACKLOG-AA52): the TV arrangement — logo, overview, pills,
  /// then the controls, all left-aligned — on a page that scrolls. The backdrop
  /// is the fixed one behind the whole page (see [build]), so this just sits
  /// over it and scrolls away.
  Widget _buildDesktopHeroHeader(BuildContext context, MediaItem metadata) {
    final theme = Theme.of(context);
    final chips = _heroChips(metadata);
    final heroWatchers = _heroWatchers ?? const <ScrobWatcher>[];
    final hasSummary = metadata.summary != null && metadata.summary!.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 72, 16, 24),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          _buildDetailLogoOrTitle(
            context,
            metadata,
            width: 400,
            height: 120,
            alignment: Alignment.centerLeft,
            titleBuilder: (context, title) => _buildDetailTitle(
              context,
              title,
              fontSize: 40,
              fontWeight: .bold,
              shadowBlur: 8,
              textAlign: TextAlign.left,
              alignment: Alignment.centerLeft,
            ),
          ),
          if (hasSummary) ...[
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: TvLayoutConstants.heroContentMaxWidth),
              child: _buildOverviewBlock(metadata, theme, maxLines: 4, key: _overviewSectionKey),
            ),
          ],
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Wrap(spacing: 8, runSpacing: 8, children: chips),
            ),
          ],
          if (heroWatchers.isNotEmpty && _traktIds?.tmdb != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 30,
              child: ScrobWatchersRow(
                tmdbId: _traktIds!.tmdb!,
                isShow: metadata.isShow,
                asChip: true,
                watchers: heroWatchers,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(height: 48, child: _buildActionButtons(metadata)),
        ],
      ),
    );
  }

  Widget _buildHeroHeader(BuildContext context, MediaItem metadata, Size size, double headerHeight) {
    return Stack(
      children: [
        // Background Art (fixed height, no parallax)
        SizedBox(
          height: headerHeight,
          width: double.infinity,
          child: Builder(
            builder: (context) {
              final containerAspect = size.width / headerHeight;
              final heroArtPaths = metadata.heroArtCandidates(containerAspectRatio: containerAspect);
              if (heroArtPaths.isEmpty) return const PlaceholderContainer();

              final localArtwork = _buildOfflineArtworkIfAvailable(
                context,
                artworkPaths: heroArtPaths,
                fit: BoxFit.cover,
                imageType: ImageType.art,
                errorWidget: (context, url, error) => const PlaceholderContainer(),
              );
              if (localArtwork != null) return localArtwork;

              final client = _getArtworkMediaClient(context);
              final mqSize = MediaQuery.sizeOf(context);
              final dpr = MediaImageHelper.effectiveDevicePixelRatio(context);
              final (_, memHeight) = MediaImageHelper.getMemCacheDimensions(
                displayWidth: (mqSize.width * dpr).round(),
                displayHeight: (headerHeight * dpr).round(),
                imageType: ImageType.art,
              );

              return blurArtwork(
                _buildHeroNetworkArtwork(
                  context,
                  client: client,
                  artworkPaths: heroArtPaths,
                  mediaSize: mqSize,
                  dpr: dpr,
                  memCacheHeight: memHeight,
                ),
              );
            },
          ),
        ),

        // Gradient overlay
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          bottom: -1, // Extend 1px past to prevent subpixel gap
          child: Builder(
            builder: (context) {
              final bgColor = Theme.of(context).scaffoldBackgroundColor;
              // BACKLOG-Y29 follow-up (2026-10-03, real-device report):
              // "the fading isn't quick enough... start the fading process
              // from [the end of the hero box] all the way down" — this
              // used to ramp to solid at a fixed 94% of the WHOLE backdrop
              // height regardless of how tall the actual hero content
              // (logo/chips/action row) was, so a tall content box could
              // sit most of its height against still-vivid artwork. Now the
              // same eased curve is compressed into the real measured
              // content box's own span instead — flat at the lightest dim
              // (0.20) above it, reaching fully solid exactly at the
              // content box's own bottom edge (matches
              // `_buildHeroHeaderContent`'s `bottom: 16` inset below).
              // `_heroContentHeight` is live-measured (see
              // `onContentHeightChanged` at this method's call site) — 0
              // falls back to ramping across the whole height for one
              // frame before the first real measurement lands, never worse
              // than the old fixed curve.
              const scrimAlphas = [0.20, 0.234, 0.325, 0.453, 0.60, 0.747, 0.875, 0.985, 0.998, 1.0];
              const scrimXs = [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 0.9375, 1.0];
              final contentBottom = (headerHeight - 16).clamp(0.0, headerHeight);
              final contentTop = (contentBottom - _heroContentHeight).clamp(0.0, contentBottom);
              final rampStart = headerHeight > 0 ? (contentTop / headerHeight).clamp(0.0, 1.0) : 0.0;
              final rampEnd = headerHeight > 0 ? (contentBottom / headerHeight).clamp(0.0, 1.0) : 1.0;
              final rampSpan = (rampEnd - rampStart).clamp(0.0001, 1.0);
              return RasterizedGradient(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    bgColor.withValues(alpha: scrimAlphas.first),
                    for (final a in scrimAlphas) bgColor.withValues(alpha: a),
                    bgColor,
                  ],
                  stops: [0.0, for (final x in scrimXs) (rampStart + rampSpan * x).clamp(0.0, 1.0), 1.0],
                ),
              );
            },
          ),
        ),

        // Content at bottom
        Positioned(
          top: 0,
          bottom: 16,
          left: 0,
          right: 0,
          // bottom: false — the hero is the top sliver, so the bottom safe-area
          // inset would otherwise push the action row far up off the hero edge.
          // Left/right stay enabled for the landscape notch.
          child: SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildHeroHeaderContent(
                context,
                metadata,
                onContentHeightChanged: (height) {
                  if (height == _heroContentHeight) return;
                  _setDetailState(() => _heroContentHeight = height);
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroHeaderContent(
    BuildContext context,
    MediaItem metadata, {
    ValueChanged<double>? onContentHeightChanged,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight <= 0 || constraints.maxWidth <= 0) return const SizedBox.shrink();

        final availableHeight = constraints.maxHeight.isFinite ? constraints.maxHeight : 264.0;
        const desiredLogoHeight = 120.0;
        const desiredLogoWidth = 400.0;
        // One line of buttons, or two with Play on its own (UI-23).
        final actionRow = _actionRow(metadata, constraints.maxWidth, maxHeight: availableHeight);
        final actionHeight = actionRow.height;
        final chips = _heroChips(metadata);

        final showActions = availableHeight >= actionHeight;
        // Feature 46: "Watched by" gets its own line under the chips, outside
        // their height-clipped Wrap — as the last chip it landed on a 4th
        // line that was clipped away (real-device report, 2026-10-15).
        final heroWatchers = _heroWatchers ?? const <ScrobWatcher>[];
        const watchersLineHeight = 30.0;
        const watchersGap = 8.0;
        final showWatchers =
            heroWatchers.isNotEmpty &&
            availableHeight - (showActions ? actionHeight : 0) >= watchersLineHeight + watchersGap + 88;
        final remainingAfterActions =
            availableHeight - (showActions ? actionHeight : 0) - (showWatchers ? watchersLineHeight + watchersGap : 0);
        final showChips = chips.isNotEmpty && remainingAfterActions >= 88;
        final chipActionGap = showChips && showActions ? (availableHeight < 180 ? 8.0 : 16.0) : 0.0;
        final logoGap = showChips || showActions ? (availableHeight < 180 ? 8.0 : 12.0) : 0.0;
        // The chips take the height they really need and the logo gets what is
        // left. Their lines used to be guessed from the number of chips, which
        // cut the last line off whenever the guess was short. Only a hero too
        // low for both (a phone on its side) limits them, to keep a title.
        const minLogoHeight = 40.0;
        final chipLine = _MediaDetailScreenState._heroChipLineHeight(MediaQuery.textScalerOf(context));
        final maxChipHeight = math.max(chipLine, remainingAfterActions - chipActionGap - logoGap - minLogoHeight);
        final logoWidth = desiredLogoWidth.clamp(0.0, constraints.maxWidth).toDouble();
        final contentKey = _heroContentKey;
        if (onContentHeightChanged != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final height = contentKey.currentContext?.size?.height;
            if (mounted && height != null) onContentHeightChanged(height);
          });
        }

        return ClipRect(
          child: SizedBox(
            height: availableHeight,
            child: Align(
              // BACKLOG-Y29 follow-up (2026-10-03, real-device Plex mobile
              // comparison, explicit user direction): "the controls for
              // ours are left centered along with the logo and on Plex they
              // are centered" — logo/title, chips, and the action row all
              // switched from left- to center-aligned to match. TV's own
              // `_buildTvDetailForeground` is untouched (still left-aligned,
              // never compared against Plex mobile here).
              alignment: .bottomCenter,
              child: Column(
                key: contentKey,
                crossAxisAlignment: .center,
                mainAxisSize: .min,
                children: [
                  Flexible(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final logoHeight = (box.maxHeight - logoGap).clamp(0.0, desiredLogoHeight).toDouble();
                        if (logoHeight < 24) return const SizedBox.shrink();
                        return Padding(
                          padding: EdgeInsets.only(bottom: logoGap),
                          child: _buildDetailLogoOrTitle(
                            context,
                            metadata,
                            width: logoWidth,
                            height: logoHeight,
                            alignment: Alignment.center,
                            titleBuilder: (context, title) => _buildDetailTitle(
                              context,
                              title,
                              fontSize: (logoHeight * 0.38).clamp(24.0, 40.0).toDouble(),
                              fontWeight: .bold,
                              shadowBlur: 8,
                              textAlign: TextAlign.center,
                              alignment: Alignment.center,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (showChips)
                    ClipRect(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: maxChipHeight),
                        child: Align(
                          alignment: .bottomCenter,
                          heightFactor: 1,
                          child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: chips),
                        ),
                      ),
                    ),
                  if (showWatchers) ...[
                    const SizedBox(height: watchersGap),
                    SizedBox(
                      height: watchersLineHeight,
                      child: Center(
                        child: ScrobWatchersRow(
                          tmdbId: _traktIds!.tmdb!,
                          isShow: metadata.isShow,
                          asChip: true,
                          watchers: heroWatchers,
                        ),
                      ),
                    ),
                  ],
                  if (chipActionGap > 0) SizedBox(height: chipActionGap),
                  if (showActions) SizedBox(height: actionHeight, child: actionRow.row),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
