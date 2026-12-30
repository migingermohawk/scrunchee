part of '../../discover_screen.dart';

/// The hero carousel: slides, auto-scroll and its progress dots.
extension _DiscoverHero on _DiscoverScreenState {
  /// Trending Seerr titles appended after Continue Watching in the hero
  /// carousel (BACKLOG-D16) — opt-in (off by default), gated on Seerr being
  /// configured. Deliberately only affects the hero PageView itself: the
  /// "Continue Watching" hub row below it (`_homeHubs`)
  /// and the TV spotlight background stay `_onDeck`-only (owned items),
  /// unrelated concepts from the hero.
  List<DiscoverMediaItem> get _seerrHeroExtras {
    final profileId = _activeProfileId;
    final includeInHero = profileId == null
        ? SettingsService.instance.read(SettingsService.includeSeerrInHero)
        : SettingsService.instance.read(SettingsService.includeSeerrInHeroForProfile(profileId));
    if (!includeInHero) return const [];
    final seerr = context.read<SeerrProvider>();
    if (!seerr.isConfigured) return const [];
    final movieCount = profileId == null
        ? SettingsService.instance.read(SettingsService.seerrHeroMovieCount)
        : SettingsService.instance.read(SettingsService.seerrHeroMovieCountForProfile(profileId));
    final tvCount = profileId == null
        ? SettingsService.instance.read(SettingsService.seerrHeroTvCount)
        : SettingsService.instance.read(SettingsService.seerrHeroTvCountForProfile(profileId));
    return [...seerr.trendingMovies.take(movieCount), ...seerr.trendingTv.take(tvCount)];
  }

  /// Total hero slide count — owned Continue Watching items plus any
  /// trending Seerr extras. Every hero-specific index/bounds calculation
  /// (auto-scroll, keyboard nav, dot indicators, the PageView itself) uses
  /// this instead of `_onDeck.length` directly; non-hero concepts (the
  /// Continue Watching hub row, TV spotlight) still use `_onDeck` alone.
  int get _heroSlideCount => _onDeck.length + _seerrHeroExtras.length;

  /// A [MediaItem] (owned) or [DiscoverMediaItem] (Seerr trending) at a
  /// hero slide index — see [_heroSlideCount].
  Object _heroSlideAt(int index) {
    if (index < _onDeck.length) return _onDeck[index];
    return _seerrHeroExtras[index - _onDeck.length];
  }

  bool get _isHeroSectionVisible => _heroSlideCount > 0 && context.settingsRead(SettingsService.showHeroSection);

  MediaItem? get _defaultSpotlightItem {
    if (_onDeck.isNotEmpty) return _onDeck.first;
    for (final hub in _hubs) {
      if (hub.items.isNotEmpty) return hub.items.first;
    }
    return null;
  }

  MediaItem? get _effectiveSpotlightItem {
    final current = _spotlightItem.value;
    if (current == null) return _defaultSpotlightItem;
    if (current.isDiscoverItem) return current;
    if (_onDeck.any((item) => item.globalKey == current.globalKey)) return current;
    for (final hub in _hubs) {
      if (hub.items.any((item) => item.globalKey == current.globalKey)) return current;
    }
    return _defaultSpotlightItem;
  }

  void _setSpotlightItem(MediaItem item) {
    // Same-key check lives inside the callback: an A→B→A scrub must cancel
    // the pending B, not early-return and let it fire.
    _spotlightDebouncer.run(() {
      if (!mounted) return;
      if (_spotlightItem.value?.globalKey == item.globalKey) return;
      _spotlightItem.value = item;
    });
  }

  void _onHeroFocusChanged() {
    if (!PlatformDetector.isTV()) return;

    if (_heroFocusNode.hasFocus) {
      _heroFocusPausedAutoScroll = true;
      _autoScrollTimer?.cancel();
      _stopIndicatorProgress();
      return;
    }

    if (_heroFocusPausedAutoScroll) {
      _heroFocusPausedAutoScroll = false;
      if (_isTabVisible && !_isAutoScrollPaused) _startAutoScroll();
    }
  }

  /// Handle key events for the hero section.
  KeyEventResult _handleHeroKeyEvent(FocusNode node, KeyEvent event) {
    final backResult = handleBackKeyAction(event, _navigateToSidebar);
    if (backResult != KeyEventResult.ignored) return backResult;

    return dpadKeyHandler(
      onDown: () => _homeRowListKey.currentState?.requestFocusAtStart(),
      onUp: _focusTopActions,
      onLeft: () {
        if (_currentHeroIndex > 0) {
          _heroController.previousPage(duration: tokens(context).slow, curve: Curves.easeInOut);
        } else {
          _navigateToSidebar();
        }
      },
      onRight: () {
        if (_currentHeroIndex < _heroSlideCount - 1) {
          _heroController.nextPage(duration: tokens(context).slow, curve: Curves.easeInOut);
        }
      },
      onSelect: () {
        if (_heroSlideCount > 0 && _currentHeroIndex < _heroSlideCount) {
          _activateHeroSlide(_heroSlideAt(_currentHeroIndex));
        }
      },
    )(node, event);
  }

  /// Activates a hero slide, whichever kind it is (BACKLOG-D16): owned
  /// items behave exactly as before (respecting the Continue Watching
  /// Action setting); Seerr trending titles always open their details
  /// screen — they're not owned, so there's nothing to play directly.
  void _activateHeroSlide(Object slide) {
    if (slide is DiscoverMediaItem) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(item: slide)));
      return;
    }
    appLogger.d('Activating hero item: ${(slide as MediaItem).title}');
    navigateToMediaItem(context, slide, playDirectly: true);
  }

  /// SP-19: the carousel only runs while Home is seen: its tab shown, not
  /// paused, and no page (a title page, the player) on top. Every start goes
  /// through this, so a slide change while covered (Continue Watching
  /// refreshing under the player, say) can't set the timers going again.
  bool get _heroCanRun => mounted && _isTabVisible && !_isAutoScrollPaused && isRouteOnTop(context);

  void _stopHeroTimers() {
    _autoScrollTimer?.cancel();
    _stopIndicatorProgress();
  }

  void _startAutoScroll() {
    _autoScrollTimer?.cancel();
    if (PlatformDetector.isTV()) return;
    if (!_heroCanRun) {
      _stopIndicatorProgress();
      return;
    }

    _startIndicatorProgress();
    _autoScrollTimer = Timer.periodic(_DiscoverScreenState._heroAutoScrollDuration, (timer) {
      if (!_heroCanRun) {
        _stopHeroTimers();
        return;
      }
      if (_heroSlideCount == 0 || !_heroController.hasClients) {
        return;
      }

      // Validate current index is within bounds before calculating next page
      if (_currentHeroIndex >= _heroSlideCount) {
        _currentHeroIndex = 0;
      }

      final nextPage = (_currentHeroIndex + 1) % _heroSlideCount;
      _heroController.animateToPage(nextPage, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
      // Wait for page transition to complete before resetting progress
      Future.delayed(const Duration(milliseconds: 500), () {
        if (_heroCanRun) _startIndicatorProgress();
      });
    });
  }

  void _startIndicatorProgress() {
    if (!mounted) return;
    _indicatorTimer?.cancel();
    _indicatorProgress.value = 0.0;
    final totalSteps =
        _DiscoverScreenState._heroAutoScrollDuration.inMilliseconds ~/
        _DiscoverScreenState._indicatorUpdateInterval.inMilliseconds;
    int step = 0;
    _indicatorTimer = Timer.periodic(_DiscoverScreenState._indicatorUpdateInterval, (timer) {
      if (!mounted || !_isTabVisible || _isAutoScrollPaused) {
        timer.cancel();
        return;
      }
      step++;
      _indicatorProgress.value = (step / totalSteps).clamp(0.0, 1.0);
      if (step >= totalSteps) {
        timer.cancel();
      }
    });
  }

  void _stopIndicatorProgress() {
    _indicatorTimer?.cancel();
  }

  void _resetAutoScrollTimer() {
    _autoScrollTimer?.cancel();
    _startAutoScroll();
  }

  void _pauseAutoScroll() {
    _setDiscoverState(() {
      _isAutoScrollPaused = true;
    });
    _autoScrollTimer?.cancel();
    _stopIndicatorProgress();
  }

  void _resumeAutoScroll() {
    _setDiscoverState(() {
      _isAutoScrollPaused = false;
    });
    _startAutoScroll();
  }

  // Helper method to determine dot size based on position
  double _getDotSize(int dotIndex, int start, int end) {
    final totalDots = _heroSlideCount;

    // If we have 5 or fewer dots, all are full size (8px)
    if (totalDots <= 5) {
      return 8.0;
    }

    // First and last visible dots are smaller if there are more items beyond them
    final isFirstVisible = dotIndex == start && start > 0;
    final isLastVisible = dotIndex == end && end < totalDots - 1;

    if (isFirstVisible || isLastVisible) {
      return 5.0; // Smaller edge dots
    }

    return 8.0; // Normal size
  }

  /// How much bigger the hero's logo, text and Play button are drawn: 1 on
  /// phones, tablets and TV (which has its own sizes), growing with the window
  /// height on desktop (1.0 at 900 px, up to 2.0), so a 1440p or 4K window
  /// doesn't leave a tiny logo and caption in a huge image.
  double get _heroScale => PlatformDetector.isDesktopOS() ? desktopHeroScale(MediaQuery.sizeOf(context).height) : 1.0;

  Widget _buildHeroSection() {
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final useSideNav = PlatformDetector.shouldUseSideNavigation(context);
    final isTv = PlatformDetector.isTV();
    final heroHeight = isTv
        ? MediaQuery.sizeOf(context).height * 0.82
        : PlatformDetector.isDesktopOS()
        // A desktop window is big and the text used to be phone-sized: a
        // shorter hero (user, 2026-10-22) with the content scaled up.
        ? MediaQuery.sizeOf(context).height * 0.62
        : useSideNav
        ? MediaQuery.sizeOf(context).height * 0.75
        : 500 + statusBarHeight;
    return SliverToBoxAdapter(
      child: Focus(
        focusNode: _heroFocusNode,
        onKeyEvent: _handleHeroKeyEvent,
        child: SizedBox(
          height: heroHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PageView.builder(
                controller: _heroController,
                itemCount: _heroSlideCount,
                onPageChanged: (index) {
                  // Validate index is within bounds before updating
                  if (index >= 0 && index < _heroSlideCount) {
                    _setDiscoverState(() {
                      _currentHeroIndex = index;
                    });
                    _resetAutoScrollTimer();
                  }
                },
                itemBuilder: (context, index) {
                  final slide = _heroSlideAt(index);
                  if (slide is DiscoverMediaItem) return _buildSeerrHeroItem(slide, heroHeight);
                  return _buildHeroItem(slide as MediaItem, heroHeight);
                },
              ),
              // Page indicators with animated progress and pause/play button.
              // Hidden on TV only (issue #600: pointer-only control unreachable
              // via d-pad) — never gated on transient input mode, which back-key
              // events, BT keyboards, and gamepads can flip on phones/desktop.
              if (!isTv)
                Positioned(
                  bottom: 16,
                  left: -26,
                  right: 0,
                  child: SidebarBleedInset(
                    child: Row(
                      mainAxisAlignment: .center,
                      children: [
                        // Pause/Play button
                        ClickableCursor(
                          child: GestureDetector(
                            onTap: () {
                              if (_isAutoScrollPaused) {
                                _resumeAutoScroll();
                              } else {
                                _pauseAutoScroll();
                              }
                            },
                            child: AppIcon(
                              _isAutoScrollPaused ? Symbols.play_arrow_rounded : Symbols.pause_rounded,
                              fill: 1,
                              color: Theme.of(context).colorScheme.onSurface,
                              size: 18,
                              semanticLabel: '${_isAutoScrollPaused ? t.common.play : t.common.pause} auto-scroll',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ...() {
                          final range = _getVisibleDotRange();
                          return List.generate(range.end - range.start + 1, (i) {
                            final index = range.start + i;
                            final isActive = _currentHeroIndex == index;
                            final dotSize = _getDotSize(index, range.start, range.end);

                            return isActive
                                // Progress indicator for active page (~5fps via Timer)
                                ? ValueListenableBuilder<double>(
                                    valueListenable: _indicatorProgress,
                                    builder: (context, progress, child) {
                                      final maxWidth = dotSize * 3; // 24px for normal, 15px for small
                                      final fillWidth = dotSize + ((maxWidth - dotSize) * progress);
                                      final onSurface = Theme.of(context).colorScheme.onSurface;
                                      return Container(
                                        margin: const EdgeInsets.symmetric(horizontal: 4),
                                        width: maxWidth,
                                        height: dotSize,
                                        decoration: BoxDecoration(
                                          color: onSurface.withValues(alpha: 0.4),
                                          borderRadius: BorderRadius.circular(dotSize / 2),
                                        ),
                                        child: Align(
                                          alignment: .centerLeft,
                                          child: Container(
                                            width: fillWidth,
                                            height: dotSize,
                                            decoration: BoxDecoration(
                                              color: onSurface,
                                              borderRadius: BorderRadius.circular(dotSize / 2),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  )
                                // Static indicator for inactive pages
                                : AnimatedContainer(
                                    duration: tokens(context).slow,
                                    curve: Curves.easeInOut,
                                    margin: const EdgeInsets.symmetric(horizontal: 4),
                                    width: dotSize,
                                    height: dotSize,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(dotSize / 2),
                                    ),
                                  );
                          });
                        }(),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroItem(MediaItem heroItem, double heroHeight) {
    final heroClient = _getMediaClientForItem(heroItem);
    final isEpisode = heroItem.isEpisode;
    final showName = heroItem.grandparentTitle ?? heroItem.displayTitle;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isLargeScreen = ScreenBreakpoints.isWideTabletOrLarger(screenWidth);
    final isTv = PlatformDetector.isTV();
    final alignLeft = isTv || isLargeScreen;
    final scale = _heroScale;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final heroLogoWidth = isTv ? TvLayoutConstants.heroLogoWidth : 400.0 * scale;
    final heroLogoHeight = isTv ? TvLayoutConstants.heroLogoHeight : 120.0 * scale;
    final heroTitleStyle = theme.textTheme.displaySmall?.copyWith(
      color: colorScheme.onSurface,
      fontWeight: .bold,
      fontSize: isTv ? 52 : (scale > 1 ? 40 * scale : null),
      shadows: [Shadow(color: colorScheme.surface.withValues(alpha: 0.8), blurRadius: 8)],
    );

    // Determine content type label for chip
    final contentTypeLabel = heroItem.isMovie ? t.discover.movie : t.discover.tvShow;

    // Spoiler protection
    final hideSpoilers = SettingsService.instance.read(SettingsService.hideSpoilers);
    final shouldHideSpoiler = hideSpoilers && heroItem.shouldHideSpoiler;

    // Build semantic label for hero item
    final heroLabel = isEpisode ? "${heroItem.grandparentTitle}, ${heroItem.title}" : heroItem.title;

    return Semantics(
      label: heroLabel,
      button: true,
      hint: t.accessibility.tapToPlay,
      child: ClickableCursor(
        child: GestureDetector(
          onTap: () => _activateHeroSlide(heroItem),
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              // Background Image with fade/zoom animation and parallax
              if (heroItem.artPath != null ||
                  heroItem.backgroundSquarePath != null ||
                  heroItem.grandparentArtPath != null)
                ClipRect(
                  child: AnimatedBuilder(
                    animation: _scrollController,
                    builder: (context, child) {
                      final scrollOffset = _scrollController.hasClients ? _scrollController.offset : 0.0;
                      return Transform.translate(offset: Offset(0, scrollOffset * 0.3), child: child);
                    },
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.0, end: 1.0),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOut,
                      builder: (context, value, child) {
                        return Transform.scale(
                          scale: 1.0 + (0.1 * (1 - value)),
                          child: Opacity(opacity: value, child: child),
                        );
                      },
                      child: Builder(
                        builder: (context) {
                          // heroClient resolves to the actual server's client
                          // (Plex or Jellyfin) so each backend's transcoder
                          // builds sized URLs.
                          final size = MediaQuery.sizeOf(context);
                          final dpr = MediaImageHelper.effectiveDevicePixelRatio(context);
                          final containerAspect = screenWidth / heroHeight;
                          final imageUrl = MediaImageHelper.getOptimizedImageUrl(
                            client: heroClient,
                            thumbPath:
                                heroItem.heroArt(containerAspectRatio: containerAspect) ?? heroItem.grandparentArtPath,
                            maxWidth: size.width,
                            maxHeight: size.height * 0.7,
                            devicePixelRatio: dpr,
                            imageType: ImageType.art,
                          );

                          final (_, memHeight) = MediaImageHelper.getMemCacheDimensions(
                            displayWidth: (screenWidth * dpr).round(),
                            displayHeight: (heroHeight * dpr).round(),
                            imageType: ImageType.art,
                          );

                          return blurArtwork(
                            CachedNetworkImage(
                              imageUrl: imageUrl,
                              cacheManager: ArtworkCacheManager.instance,
                              fit: BoxFit.cover,
                              memCacheHeight: memHeight,
                              placeholder: (context, url) =>
                                  ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest),
                              errorBuilder: (context, error, stackTrace) =>
                                  ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                )
              else
                ColoredBox(color: colorScheme.surfaceContainerHighest),

              // Gradient Overlay - blends into scaffold background
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: -4, // Extend past stack bounds to ensure coverage
                child: IgnorePointer(
                  child: Builder(
                    builder: (context) {
                      final bgColor = Theme.of(context).scaffoldBackgroundColor;
                      return Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            // Reach full bg before the bottom edge so the hero
                            // blends seamlessly into the content below and the
                            // page dots sit on a solid band.
                            colors: [Colors.transparent, bgColor.withValues(alpha: 0.9), bgColor, bgColor],
                            stops: isTv ? const [0.25, 0.78, 0.94, 1.0] : const [0.5, 0.85, 0.94, 1.0],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              const SidebarBleedScrim(),

              // Content with responsive alignment
              Positioned(
                bottom: isTv
                    ? 88
                    : isLargeScreen
                    ? 80
                    : 50,
                left: 0,
                right: isTv
                    ? screenWidth * 0.36
                    : isLargeScreen
                    ? 200
                    : 0,
                child: SidebarBleedInset(
                  child: Padding(
                    padding: .symmetric(
                      horizontal: isTv
                          ? TvLayoutConstants.horizontalInset
                          : isLargeScreen
                          ? 40
                          : 24,
                    ),
                    child: Align(
                      alignment: alignLeft ? Alignment.centerLeft : Alignment.center,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isTv
                              ? TvLayoutConstants.heroContentMaxWidth
                              : scale > 1
                              ? 760 * scale
                              : double.infinity,
                        ),
                        child: Column(
                          crossAxisAlignment: alignLeft ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                          mainAxisSize: .min,
                          children: [
                            // Show logo or name/title
                            if (heroItem.clearLogoPath != null)
                              SizedBox(
                                height: heroLogoHeight,
                                width: heroLogoWidth,
                                child: Builder(
                                  builder: (context) {
                                    final dpr = MediaImageHelper.effectiveDevicePixelRatio(context);
                                    final logoUrl = MediaImageHelper.getOptimizedImageUrl(
                                      client: heroClient,
                                      thumbPath: heroItem.clearLogoPath,
                                      maxWidth: heroLogoWidth,
                                      maxHeight: heroLogoHeight,
                                      devicePixelRatio: dpr,
                                      imageType: ImageType.logo,
                                    );

                                    return blurArtwork(
                                      CachedNetworkImage(
                                        imageUrl: logoUrl,
                                        cacheManager: ArtworkCacheManager.instance,
                                        filterQuality: FilterQuality.medium,
                                        fit: BoxFit.contain,
                                        memCacheWidth: (heroLogoWidth * dpr).clamp(200, isTv ? 1000 : 800).round(),
                                        alignment: alignLeft ? Alignment.bottomLeft : Alignment.bottomCenter,
                                        placeholder: (context, url) => const SizedBox.shrink(),
                                        errorBuilder: (context, error, stackTrace) {
                                          // Fallback to text if logo fails to load
                                          return FittingTitleText(
                                            showName,
                                            style: heroTitleStyle,
                                            textAlign: alignLeft ? TextAlign.left : TextAlign.center,
                                            alignment: alignLeft ? Alignment.centerLeft : Alignment.center,
                                          );
                                        },
                                      ),
                                      sigma: 10,
                                      clip: false,
                                    );
                                  },
                                ),
                              )
                            else
                              SizedBox(
                                height: heroLogoHeight,
                                width: heroLogoWidth,
                                child: FittingTitleText(
                                  showName,
                                  style: heroTitleStyle,
                                  textAlign: alignLeft ? TextAlign.left : TextAlign.center,
                                  alignment: alignLeft ? Alignment.centerLeft : Alignment.center,
                                ),
                              ),

                            // Metadata as dot-separated text with content type
                            if (heroItem.year != null || heroItem.contentRating != null || heroItem.rating != null) ...[
                              SizedBox(height: 16 * scale),
                              Text(
                                [
                                  contentTypeLabel,
                                  if (heroItem.rating != null) '★ ${formatRating(heroItem.rating!)}',
                                  if (heroItem.contentRating != null) formatContentRating(heroItem.contentRating!),
                                  if (heroItem.year != null) heroItem.year.toString(),
                                ].join(' • '),
                                style: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontSize: isTv ? 18 : 14 * scale,
                                  fontWeight: .w600,
                                ),
                                textAlign: alignLeft ? TextAlign.left : TextAlign.center,
                              ),
                            ],

                            // On small screens: show button before summary
                            if (!alignLeft) ...[SizedBox(height: 20 * scale), _buildSmartPlayButton(heroItem)],

                            // Summary with episode info (Apple TV style)
                            if (heroItem.summary != null && !shouldHideSpoiler) ...[
                              SizedBox(height: 12 * scale),
                              RichText(
                                maxLines: isTv || scale > 1 ? 3 : 2,
                                overflow: .ellipsis,
                                textAlign: alignLeft ? TextAlign.left : TextAlign.center,
                                text: TextSpan(
                                  style: TextStyle(
                                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                                    fontSize: isTv ? 18 : 14 * scale,
                                    height: isTv ? 1.45 : 1.4,
                                  ),
                                  children: [
                                    if (isEpisode && heroItem.parentIndex != null && heroItem.index != null)
                                      TextSpan(
                                        text: 'S${heroItem.parentIndex}, E${heroItem.index}: ',
                                        style: TextStyle(fontWeight: .bold, color: colorScheme.onSurface),
                                      ),
                                    TextSpan(
                                      text: heroItem.summary?.isNotEmpty == true
                                          ? heroItem.summary!
                                          : t.messages.noDescriptionAvailable,
                                    ),
                                  ],
                                ),
                              ),
                            ] else if (shouldHideSpoiler &&
                                isEpisode &&
                                heroItem.parentIndex != null &&
                                heroItem.index != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                'S${heroItem.parentIndex}, E${heroItem.index}: ${heroItem.title}',
                                maxLines: 2,
                                overflow: .ellipsis,
                                textAlign: alignLeft ? TextAlign.left : TextAlign.center,
                                style: TextStyle(
                                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                                  fontSize: isTv ? 18 : 14 * scale,
                                  height: isTv ? 1.45 : 1.4,
                                ),
                              ),
                            ],

                            // On large screens: show button after summary
                            if (alignLeft) ...[
                              SizedBox(height: isTv ? 28 : 20 * scale),
                              _buildSmartPlayButton(heroItem),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Hero slide for a trending Seerr title (BACKLOG-D16) — deliberately
  /// simpler than [_buildHeroItem]: no logo art/progress/quality chips
  /// (none of that exists for a title that isn't owned yet), just a
  /// backdrop, title, and a "Trending" label. Tapping always opens the
  /// title's details screen via [_activateHeroSlide] — never attempts
  /// playback, since there's nothing owned to play.
  Widget _buildSeerrHeroItem(DiscoverMediaItem item, double heroHeight) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isLargeScreen = ScreenBreakpoints.isWideTabletOrLarger(screenWidth);
    final isTv = PlatformDetector.isTV();
    final alignLeft = isTv || isLargeScreen;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final contentTypeLabel = item.mediaType == DiscoverMediaKind.movie ? t.discover.movie : t.discover.tvShow;

    return Semantics(
      label: item.title,
      button: true,
      hint: t.accessibility.tapForDetails,
      child: ClickableCursor(
        child: GestureDetector(
          onTap: () => _activateHeroSlide(item),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.posterPath != null)
                TmdbImage(
                  url: 'https://image.tmdb.org/t/p/w780${item.posterPath}',
                  decodeWidth: screenWidth,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => ColoredBox(color: colorScheme.surfaceContainerHighest),
                  errorWidget: (context, url, error) => ColoredBox(color: colorScheme.surfaceContainerHighest),
                )
              else
                ColoredBox(color: colorScheme.surfaceContainerHighest),
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, theme.scaffoldBackgroundColor],
                        stops: const [0.4, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              const SidebarBleedScrim(),
              Positioned(
                left: alignLeft ? 48 : 16,
                right: 16,
                bottom: 48,
                child: SidebarBleedInset(
                  child: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Row(
                        children: [
                          AppIcon(Symbols.trending_up_rounded, fill: 1, color: colorScheme.primary, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            '${t.seerr.trending} · $contentTypeLabel',
                            style: theme.textTheme.labelLarge?.copyWith(color: colorScheme.primary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        item.title,
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: .bold,
                          shadows: [Shadow(color: colorScheme.surface.withValues(alpha: 0.8), blurRadius: 8)],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmartPlayButton(MediaItem rawHeroItem) {
    return Builder(
      builder: (context) {
        // The on-deck snapshot refetches shortly after a watch event; the store
        // patch bridges the gap so "minutes left" never lags.
        final heroItem = context.withFreshWatchState(rawHeroItem);
        final hasProgress = heroItem.hasActiveProgress;
        final isTv = PlatformDetector.isTV();
        final scale = _heroScale;

        final minutesLeft = hasProgress ? ((heroItem.durationMs! - heroItem.viewOffsetMs!) / 60_000).round() : 0;

        final progress = hasProgress ? heroItem.viewOffsetMs! / heroItem.durationMs! : 0.0;

        return ListenableBuilder(
          listenable: _heroFocusNode,
          builder: (context, _) {
            final showFocus = isTv && _heroFocusNode.hasFocus && InputModeTracker.isKeyboardMode(context);
            final colorScheme = Theme.of(context).colorScheme;
            // Off-TV, the button always carries the theme accent; on TV, white
            // signals "not focused" and only the D-pad focus state gets the
            // accent, matching the rest of the TV focus-highlight convention.
            final backgroundColor = (!isTv || showFocus) ? colorScheme.primary : Colors.white;
            final foregroundColor = (!isTv || showFocus) ? colorScheme.onPrimary : Colors.black;
            return InkWell(
              onTap: () {
                appLogger.d('Playing: ${heroItem.title}');
                navigateToVideoPlayer(context, metadata: heroItem);
              },
              borderRadius: BorderRadius.all(Radius.circular(isTv ? 32 : 24 * scale)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                padding: .symmetric(horizontal: isTv ? 34 : 24 * scale, vertical: isTv ? 16 : 12 * scale),
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.all(Radius.circular(isTv ? 32 : 24 * scale)),
                  boxShadow: showFocus
                      ? [BoxShadow(color: colorScheme.primary.withValues(alpha: 0.35), blurRadius: 28, spreadRadius: 4)]
                      : null,
                ),
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    AppIcon(Symbols.play_arrow_rounded, fill: 1, size: isTv ? 28 : 20 * scale, color: foregroundColor),
                    SizedBox(width: isTv ? 12 : 8 * scale),
                    if (hasProgress) ...[
                      // Progress bar
                      Container(
                        width: isTv ? 56 : 40 * scale,
                        height: isTv ? 8 : 6 * scale,
                        decoration: BoxDecoration(
                          color: foregroundColor.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.all(Radius.circular(isTv ? 4 : 3)),
                        ),
                        child: FractionallySizedBox(
                          alignment: .centerLeft,
                          widthFactor: progress,
                          child: Container(
                            decoration: BoxDecoration(
                              color: foregroundColor,
                              borderRadius: BorderRadius.all(Radius.circular(isTv ? 3 : 2)),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: isTv ? 12 : 8 * scale),
                      Text(
                        t.discover.minutesLeft(minutes: minutesLeft),
                        style: TextStyle(
                          color: foregroundColor,
                          fontSize: isTv ? 18 : 14 * scale,
                          fontWeight: isTv ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ] else
                      Text(
                        t.common.play,
                        style: TextStyle(
                          color: foregroundColor,
                          fontSize: isTv ? 18 : 14 * scale,
                          fontWeight: isTv ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
