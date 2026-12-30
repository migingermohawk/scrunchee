part of '../../media_detail_screen.dart';

/// The TV layout: foreground, reveal, info badges and the detail rows.
extension _MediaDetailTvLayout on _MediaDetailScreenState {
  bool _isTvDetailReadyToReveal(MediaItem metadata) {
    if (_isLoadingMetadata) return false;
    if (!_hasLoadedTvDetailSupplementalSections(metadata)) return false;

    if (metadata.isShow) {
      if (_isLoadingSeasons || (!_hasLoadedSeasons && _seasons.isEmpty)) return false;
      if (_showEpisodesDirectly) return _hasLoadedEpisodes && !_isLoadingEpisodes;
      if (_seasons.isEmpty) return true;
      if (_selectedSeasonIndex < 0 || _selectedSeasonIndex >= _seasons.length) return false;
      if (_seasonEpisodesFirstPageError) return true;
      return !_isLoadingSeasonEpisodes && _seasonEpisodePager.hasState(_seasons[_selectedSeasonIndex].id);
    }

    if (metadata.isSeason) {
      return _hasLoadedEpisodes && !_isLoadingEpisodes;
    }

    return true;
  }

  bool _hasLoadedTvDetailSupplementalSections(MediaItem metadata) {
    if (widget.isOffline || (!metadata.isMovie && !metadata.isShow)) return true;
    return _hasLoadedExtras && _hasLoadedRelatedHubs;
  }

  void _scheduleTvDetailReveal({required bool focusPrimaryAction}) {
    if (_tvDetailRevealed || _tvDetailRevealScheduled) return;

    _tvDetailRevealScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _setDetailState(() {
        _tvDetailRevealScheduled = false;
        _tvDetailRevealed = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (focusPrimaryAction) {
          _playButtonFocusNode.requestFocus();
        } else {
          _tvDetailRailKey.currentState?.requestFocus();
        }
      });
    });
  }

  Widget _buildTvDetailRevealGate(Widget child, KeyEventResult Function(FocusNode, KeyEvent) handleBack) {
    final revealed = _tvDetailRevealed;
    return Focus(
      canRequestFocus: !revealed,
      onKeyEvent: revealed ? null : handleBack,
      child: ExcludeFocus(
        excluding: !revealed,
        child: IgnorePointer(
          ignoring: !revealed,
          child: AnimatedOpacity(
            opacity: revealed ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _buildTvDetailScreen(
    BuildContext context,
    MediaItem metadata,
    KeyEventResult Function(FocusNode, KeyEvent) handleBack,
  ) {
    final size = MediaQuery.sizeOf(context);
    final detailHubs = _tvDetailHubs(metadata);
    if (widget.initialEpisodeId != null && !_initialEpisodePagingDone) {
      _maybeLoadMoreForInitialEpisode();
    }
    final hideSpoilers = SettingsService.instance.read(SettingsService.hideSpoilers);
    final detailScale = TvLayoutConstants.scaleForSize(size);
    // Reported cutting into the backdrop/header image — pushed down a bit
    // further than before (was 8% of height, clamped 44-110px scaled) so
    // more of the header art stays visible above the title/metadata block.
    // A larger first attempt at this (14%/72-160) shrank the foreground
    // content box enough that the sizing logic below sacrificed the
    // description entirely to protect the logo's minimum height (#29) — keep
    // this increase modest so there's still slack for description text.
    // Nudged back up (real-device report, 2026-09-22): now that the rail
    // below follows the content's real measured height (not a fixed box),
    // there's no longer a reason to hold this as far down — pulled in a
    // little to sit closer to the top chrome, matching the request to bring
    // every TV detail section up.
    final spotlightTop = (size.height * 0.08).clamp(44.0 * detailScale, 100.0 * detailScale).toDouble();
    // BACKLOG-Y9 phase 3.2: was a synchronous TvBrowseRailLayout.estimateHeight
    // formula call, computable before the rail ever laid out (including a
    // dedicated small placeholder reserve for the empty-hubs case).
    // HubRowList's spotlight height is live-measured instead (see
    // onHeightChanged below) — _tvDetailLiveRailHeight starts at the shared
    // fallback constant and updates once the rail has actually rendered.
    // That fallback (460, tuned for a real populated row) is the wrong
    // placeholder for "no rail at all" — real device/test finding: on a
    // compact viewport it can push the foreground title box to zero/negative
    // height, and _buildTvDetailForeground correctly renders nothing rather
    // than lay out with impossible constraints. 0 is the right reservation
    // for "no rail" — if hubs populate shortly after, the stable-height
    // mechanism below already allows the reservation to grow once the rail
    // mounts and reports a real measurement; it just can't shrink back down
    // after reveal, which is what actually prevents the old jump-then-shrink
    // pop this whole mechanism exists for.
    if (!_tvDetailRevealed && _isTvDetailReadyToReveal(metadata)) {
      _scheduleTvDetailReveal(focusPrimaryAction: metadata.isMovie);
    }
    // BACKLOG-Y15 rework (2026-09-24): was `((railHeight - railTopPadding) +
    // gap).clamp(0, inf)`, where `railHeight` came from `_tvDetailLiveRailHeight`
    // — the CURRENTLY ACTIVE hub's own measured height. That's what made the
    // hero's logo/description size (and in the worst case, whether the title
    // showed at all — the fit-safety loop below squeezes `logoHeight` to 0
    // under a tight budget, which also hides the plain-text title fallback,
    // not just the logo image) change every time the user switched hub rows
    // (Episodes/Genres/Studio/Cast/More Like This are all genuinely different
    // heights) — real-device report, 2026-09-23/24. `_buildTvDetailForeground`'s
    // own loop already caps logo/description growth at fixed values (170*scale
    // logo, 3-line description) once there's "enough" room, so all this needs
    // to guarantee is that much — a small fixed margin, not a hub-height-
    // derived one. `railTop` (below) still correctly follows the foreground's
    // own real measured height via `onContentHeightChanged`, so the rail keeps
    // sitting right after the hero regardless of this change.
    final foregroundBottom = 24.0 * detailScale;
    final spotlightLeft = (24 * detailScale).clamp(18.0, 40.0).toDouble();
    // Dynamic — follows wherever the content actually ended last frame
    // (_tvDetailForegroundHeight, live-measured below), not the screen's
    // bottom edge. Same "pull the rail up to the content" technique as
    // discover_screen.dart/library_recommended_tab.dart's hero-to-rail gap.
    final railTop = spotlightTop + _tvDetailForegroundHeight + TvLayoutConstants.railGap(detailScale);

    final revealContent = Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: spotlightLeft,
          right: size.width * 0.43,
          top: spotlightTop,
          bottom: foregroundBottom,
          child: ValueListenableBuilder<MediaItem?>(
            valueListenable: _tvDetailFocusedEpisode,
            builder: (context, _, _) => _buildTvDetailForeground(
              context,
              metadata,
              hideSpoilers: hideSpoilers,
              scale: detailScale,
              onContentHeightChanged: (height) {
                if (height == _tvDetailForegroundHeight) return;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _setDetailState(() => _tvDetailForegroundHeight = height);
                });
              },
            ),
          ),
        ),
        // BACKLOG-Y29 (2026-10-03, Plex comparison, explicit user
        // direction): genre moved out of the left text column (see
        // _buildTvDetailInfoBadges's own doc comment) into this
        // bottom-right overlay instead. Follow-up (same day, real-device
        // report): shares the text column's own `top: spotlightTop` /
        // `height: _tvDetailForegroundHeight` box instead of
        // `bottom: foregroundBottom` (which spans almost the full screen
        // height) — that had placed the badges at the literal bottom of
        // the screen, overlapping the Cast rail below, not "in the hero"
        // the way Plex's own badges sit. This box's bottom edge now lines
        // up with the text column's own bottom edge (the action row), so
        // the badge renders level with it, inside the hero.
        Positioned(
          left: size.width * 0.57,
          right: spotlightLeft,
          top: spotlightTop,
          height: _tvDetailForegroundHeight,
          child: Align(
            alignment: Alignment.bottomRight,
            child: ValueListenableBuilder<MediaItem?>(
              valueListenable: _tvDetailFocusedEpisode,
              builder: (context, _, _) =>
                  _buildTvDetailInfoBadges(context, metadata, detailScale) ?? const SizedBox.shrink(),
            ),
          ),
        ),
        Positioned(top: 0, left: 0, right: 0, child: _buildDetailLeadingButtons(context)),
        if (detailHubs.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: railTop,
            // BACKLOG-Y16-follow-up (2026-09-24): was unbounded (no
            // `bottom`) — see `HubRowList`'s own `LayoutBuilder` doc
            // comment for why that let a tall active hub get silently
            // clipped by the Stack's default hard-edge clip instead of
            // fitting/scrolling. Less visible here than on Discovery's
            // detail screen since `railTop` is itself already
            // live-measurement-informed via `onHeightChanged` below, but
            // the same structural gap existed — nothing clamped the
            // rail's own height against what's actually left on screen.
            bottom: TvLayoutConstants.railBottomSafeMargin(detailScale),
            // BACKLOG-Y24 (2026-09-25, live debug trace): `Positioned` with
            // both `top` and `bottom` set gives its child a TIGHT height
            // constraint, defeating `HubRowList`'s own internal
            // `SizedBox(height: clampedHeight)` clamp entirely — it could
            // never render smaller than the full available space. `Align`
            // loosens that back to a max-only constraint. See
            // discover_screen.dart's identical fix for the full writeup.
            child: Align(
              alignment: Alignment.topLeft,
              child: HubRowList(
                key: _tvDetailRailKey,
                spotlight: true,
                hubs: detailHubs,
                iconForHub: _getTvDetailHubIcon,
                onFocusedHubItemChanged: _handleTvDetailFocusedRailItemChanged,
                onRefresh: (itemId) => unawaited(_refreshItemInPlace(itemId)),
                onActiveHubChanged: _handleTvDetailHubChanged,
                onActivateItem: _handleTvDetailRailItemActivated,
                trailingForHub: _tvDetailTrailingState,
                onRetryHub: _retryTvDetailHub,
                onNavigateUp: _focusTvDetailActionRow,
                onBack: _popMediaDetailIfBackNotSuppressed,
                tvCardScale: _tvDetailCardScale,
                initialHubId: _tvDetailInitialHubId(metadata),
                initialItemId: _tvDetailInitialItemId(metadata),
                episodePosterModeForHub: _tvDetailEpisodePosterModeForHub,
                limitItemsForHub: (hub) => hub.type != 'episode',
                genreBackdropBuilder: _tvDetailGenreBackdropBuilder(metadata),
                embeddedSectionBuilderForHub: _tvDetailEmbeddedSectionBuilder,
                embeddedFocusFirstForHub: _tvDetailEmbeddedFocusFirst,
                hubSkipsFocus: (hub) =>
                    hub.id == _tvDetailCommentsHubId && (_commentsKey.currentState?.hasNothingToFocus ?? false),
                onHeightChanged: (height) {
                  if (height == _tvDetailLiveRailHeight) return;
                  _setDetailState(() => _tvDetailLiveRailHeight = height);
                },
              ),
            ),
          ),
      ],
    );

    final blockSystemBack = InputModeTracker.shouldBlockSystemBack(context);
    final content = OverlaySheetHost(
      // blockSystemBack keeps the route from double-popping on Android keyboard/
      // TV (the key handler owns dpad back); the host also closes an open sheet.
      canPop: !blockSystemBack,
      child: Focus(
        onKeyEvent: handleBack,
        child: Scaffold(
          body: Stack(
            // The backdrop reaches under the sidebar on a page inside a tab (Feature 76).
            clipBehavior: Clip.none,
            children: [
              TvSpotlightBackground(
                item: metadata,
                client: _getArtworkMediaClient(context),
                showInfo: false,
                localArtworkPathResolver: widget.isOffline ? (path) => _offlineArtworkLocalPath(context, path) : null,
                // BACKLOG-Y29 follow-up (2026-10-03, real-device report):
                // this screen renders its own hero text separately (see
                // `_buildTvDetailForeground`), so unlike every other
                // `TvSpotlightBackground` caller, it has a real measured
                // content box (`_tvDetailForegroundHeight`, anchored
                // between `spotlightTop` and `foregroundBottom`) to fade
                // against instead of the generic fixed 0.38/1.0 default.
                fadeRampStart: size.height > 0
                    ? ((size.height - foregroundBottom - _tvDetailForegroundHeight) / size.height).clamp(0.0, 1.0)
                    : 0.38,
                fadeRampEnd: size.height > 0 ? ((size.height - foregroundBottom) / size.height).clamp(0.0, 1.0) : 1.0,
              ),
              _buildTvDetailRevealGate(revealContent, handleBack),
            ],
          ),
        ),
      ),
    );

    return content;
  }

  Widget _buildTvDetailForeground(
    BuildContext context,
    MediaItem metadata, {
    required bool hideSpoilers,
    required double scale,
    required ValueChanged<double> onContentHeightChanged,
  }) {
    final theme = Theme.of(context);
    final description = _tvDetailDescription(metadata, hideSpoilers: hideSpoilers);
    final foregroundColor = _tvDetailForegroundColor(context);
    final mutedForegroundColor = foregroundColor.withValues(alpha: 0.78);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight <= 0 || constraints.maxWidth <= 0) return const SizedBox.shrink();

        final availableHeight = constraints.maxHeight.isFinite ? constraints.maxHeight : 264.0;
        // Logo desired/min sizes trimmed (was 220/60) to leave more of the
        // box's budget for the description by default — the previous sizes
        // meant the logo claimed most of the available height before the
        // description got a look-in, reading as "squashed" even once the
        // 1-line floor below guaranteed something would show (#29 follow-up).
        //
        // BACKLOG-Y24 follow-up (2026-09-25, real device report + Plex
        // comparison): trimmed again (170->130) — this box's height feeds
        // directly into `railTop` below, so a smaller logo also means more
        // real room left for the rail + its peek, not just a cosmetic
        // change.
        final desiredLogoHeight = 130 * scale;
        final minLogoHeight = 36 * scale;
        final desiredLogoWidth = 790 * scale;
        final metadataLineHeight = 22 * scale;
        final logoMetadataGap = 10 * scale;
        final summaryGap = 6 * scale;
        // BACKLOG-Y15 (2026-09-23, real device report): was a two-step
        // switch on availableHeight (16.2 vs 18) — since HubRowList swaps
        // which single hub is "active" (Episodes/Genres/Studio/Cast/More
        // Like This all genuinely differ in height), this made the
        // description's own font size visibly jump every time the user
        // changed rail, not just its line count. A constant size fixes that
        // without touching the fit-safety loop below (which still protects
        // the action row from clipping by trimming maxLines/logoHeight).
        // BACKLOG-Y28 follow-up (2026-09-26, real device report + Plex
        // comparison): was 18 — reduced alongside the metadata line font
        // (below) and TvSpotlightBackground's own matching reduction.
        final summaryFontSize = 16 * scale;
        final summaryLineHeight = summaryFontSize * 1.35;
        final summaryStyle = theme.textTheme.bodyLarge?.copyWith(
          color: mutedForegroundColor,
          fontSize: summaryFontSize,
          height: 1.35,
        );
        final actionHeight = _tvDetailActionSize * scale;
        // BACKLOG-Y28 follow-up (2026-09-27, real device report): was 12 —
        // description text has real descenders ('y', 'g', 'p') and the
        // "···" expand badge sitting right at its baseline, so 12px read as
        // the last line touching the action row's icons, not just close to
        // them. Bumped for real breathing room; the fit-safety loop above
        // already accounts for whatever this is when trimming lines.
        final actionGap = 20 * scale;
        final hasDescription = description != null && description.isNotEmpty;
        var summaryMaxLines = 0;
        var logoHeight = 0.0;

        // Whether the collapsed (3-line) form would truncate at all — this
        // is what gates the expand affordance's existence, independent of
        // whether it's currently expanded (once expanded, the rendered text
        // may no longer truncate at the *wider* cap below, but the toggle
        // must stay reachable to collapse back).
        var descriptionOverflowsCollapsed = false;
        if (hasDescription) {
          final collapsedPainter = TextPainter(
            text: TextSpan(text: description, style: summaryStyle),
            maxLines: 3,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: constraints.maxWidth);
          descriptionOverflowsCollapsed = collapsedPainter.didExceedMaxLines;
          collapsedPainter.dispose();
        }
        final tvDescriptionExpanded =
            hasDescription && descriptionOverflowsCollapsed && _tvDescriptionExpandedFor == description;

        // Expanded: let the loop try up to however many lines the full text
        // actually needs (capped — a summary this long is pathological, not
        // a real case to lay out for), so it grows toward showing everything
        // rather than stopping at the collapsed 3-line default.
        var summaryLineCeiling = 3;
        if (tvDescriptionExpanded) {
          final fullPainter = TextPainter(
            text: TextSpan(text: description, style: summaryStyle),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: constraints.maxWidth);
          summaryLineCeiling = fullPainter.computeLineMetrics().length.clamp(3, 12);
          fullPainter.dispose();
        }

        // Never drop below 1 description line once there's real description
        // text — the previous floor of 0 let a tight box (e.g. after pushing
        // spotlightTop down) silently drop the description entirely to
        // protect the logo's minimum height, which read as a missing
        // synopsis rather than a layout squeeze (#29). The logo is the
        // element that yields first under pressure now, not the summary —
        // and when expanded (BACKLOG-V3), it yields *first*, not just under
        // pressure: dropping the logo's own minimum floor to 0 so the loop
        // grows the description into the logo's space before it grows the
        // logo at all.
        // BACKLOG-Y28 follow-up (2026-09-26, real device report): was
        // `hasDescription ? 1 : 0` / `hasDescription ? summaryLineCeiling :
        // 0` — an item with *no* description at all reserved zero space for
        // it, shrinking this whole foreground (and so the rail below it,
        // live-measured off this box's real height) for that one item
        // only. Same bug, same fix as TvSpotlightBackground's own
        // description reservation (see that widget's doc comment) — always
        // reserve the same block regardless of whether real text fills it.
        const minLines = 1;
        final effectiveMinLogoHeight = tvDescriptionExpanded ? 0.0 : minLogoHeight;
        for (var lines = summaryLineCeiling; lines >= minLines; lines--) {
          final descriptionHeight = lines > 0 ? summaryGap + (summaryLineHeight * lines) : 0.0;
          final reservedHeight = logoMetadataGap + metadataLineHeight + descriptionHeight + actionGap + actionHeight;
          final remainingForLogo = availableHeight - reservedHeight;
          if (remainingForLogo >= effectiveMinLogoHeight || lines == minLines) {
            summaryMaxLines = lines;
            logoHeight = remainingForLogo <= 0 ? 0 : remainingForLogo.clamp(0, desiredLogoHeight).toDouble();
            break;
          }
        }

        // Reset here; _buildTvDescriptionBlock flips it back to true only
        // when the collapsed form would truncate (there's a "more"/"less" to
        // reach in either direction). Not called at all when
        // hasDescription/summaryMaxLines is false, so the reset covers that
        // case too.
        _tvDescriptionFocusable = false;

        final showLogo = logoHeight > 0;
        var descriptionHeight = summaryMaxLines > 0 ? summaryGap + (summaryLineHeight * summaryMaxLines) : 0.0;
        var contentHeight =
            (showLogo ? logoHeight + logoMetadataGap : 0) +
            metadataLineHeight +
            descriptionHeight +
            actionGap +
            actionHeight;
        // Real device report (2026-09-20): the loop above only guarantees the
        // *logo's* own minimum is respected (or dropped to 0) — it never
        // verified metadata + description + the action row themselves
        // actually fit availableHeight. On a real device with a genuinely
        // tight box (e.g. a Cast row with many circular avatars pushing the
        // live-measured rail height, and so foregroundBottom, up), that sum
        // could still exceed availableHeight even with the logo fully
        // dropped — silently clipping the description and, worse, the
        // action row itself off the bottom of the screen in a release
        // build (no error, just gone — which also took the TV-only
        // comments/scrob-ratings buttons living in that row with it, since
        // TV has no other entry point to them). The action row is the most
        // important thing on this screen; keep trimming description lines
        // — already an accepted sacrifice per the loop above — down to 0
        // before ever letting that happen.
        while (contentHeight > availableHeight && summaryMaxLines > 0) {
          summaryMaxLines--;
          descriptionHeight = summaryMaxLines > 0 ? summaryGap + (summaryLineHeight * summaryMaxLines) : 0.0;
          contentHeight =
              (showLogo ? logoHeight + logoMetadataGap : 0) +
              metadataLineHeight +
              descriptionHeight +
              actionGap +
              actionHeight;
        }
        final logoWidth = desiredLogoWidth < constraints.maxWidth ? desiredLogoWidth : constraints.maxWidth;
        final clampedContentHeight = contentHeight <= availableHeight ? contentHeight : availableHeight;
        // Reports the real measured height back up so the rail below can be
        // pulled up to sit right after it (see _tvDetailForegroundHeight) —
        // otherwise topLeft-anchoring here just moves the same dead space
        // from above the title to below it, still pinned against a rail
        // sitting at the screen's bottom edge regardless of content height
        // (real-device report, 2026-09-21).
        onContentHeightChanged(clampedContentHeight);

        return ClipRect(
          child: SizedBox(
            height: availableHeight,
            child: Align(
              // Real-device report (2026-09-21): bottom-aligning within the
              // full spotlightTop..rail box left a massive empty gap above
              // the title on large/4K screens, where that box is far taller
              // than the content ever needs. TvSpotlightBackground's own
              // scrim (dark at the very top, fading through the middle) is
              // already built to support top-anchored text — same widget,
              // same treatment already shipped for Home's spotlight hero
              // (BACKLOG-Y9) — so pin here the same way instead of scaling
              // the gap with screen height.
              alignment: .topLeft,
              // BACKLOG-Y15 rework (2026-09-24): was wrapped in an
              // `AnimatedSize` to smooth over logoHeight changing per active
              // hub — but `AnimatedSize` clips its child to its *animating*
              // size, top-aligned, so during any shrink the bottom of the
              // box (the action row — the play button) was the first thing
              // clipped, for the whole transition. Now that `foregroundBottom`
              // no longer derives from the active hub's height (see above),
              // the fit-safety loop below settles on the same capped
              // logoHeight/summaryMaxLines regardless of which hub is
              // active, so there's no longer a per-row size change to
              // animate away — a plain `SizedBox` is both simpler and safer.
              child: SizedBox(
                height: clampedContentHeight,
                child: Column(
                  mainAxisSize: .min,
                  crossAxisAlignment: .start,
                  children: [
                    if (showLogo) ...[
                      _buildDetailLogoOrTitle(
                        context,
                        metadata,
                        width: logoWidth,
                        height: logoHeight,
                        titleBuilder: (context, title) => _buildDetailTitle(
                          context,
                          title,
                          fontSize: 56 * scale,
                          fontWeight: .w800,
                          shadowBlur: 12,
                          color: foregroundColor,
                          shadowColor: _tvDetailTitleShadowColor(context),
                        ),
                      ),
                      SizedBox(height: logoMetadataGap),
                    ],
                    SizedBox(
                      height: metadataLineHeight,
                      child: Align(alignment: .centerLeft, child: _buildTvDetailMetadataLine(context, metadata, scale)),
                    ),
                    // BACKLOG-Y29 (2026-10-03, Plex comparison, explicit user
                    // direction): genre line moved out of this column
                    // entirely, into _buildTvDetailInfoBadges's own
                    // bottom-right overlay (with quality labels and file
                    // size) - reclaims a full text line + its gap from this
                    // box's height budget, which feeds directly into
                    // railTop below.
                    if (summaryMaxLines > 0) ...[
                      SizedBox(height: summaryGap),
                      SizedBox(
                        height: summaryLineHeight * summaryMaxLines,
                        child: hasDescription
                            ? _buildTvDescriptionBlock(
                                description: description,
                                maxLines: summaryMaxLines,
                                canExpand: descriptionOverflowsCollapsed,
                                maxWidth: constraints.maxWidth,
                                style: summaryStyle,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                    SizedBox(height: actionGap),
                    SizedBox(height: actionHeight, child: _buildActionButtons(metadata)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The TV hero's description expands in place (BACKLOG-V3), matching
  /// [CollapsibleText]'s mobile/desktop behaviour — [_buildTvDetailForeground]
  /// grows [maxLines] and shrinks the logo to make room rather than this
  /// widget popping a separate dialog. [canExpand] (whether the *collapsed*
  /// 3-line form would truncate at all) gates the affordance's existence
  /// regardless of the current expand state, since once expanded the text
  /// may no longer truncate at the wider [maxLines] passed in — the toggle
  /// must stay reachable to collapse back. Otherwise this is a plain, inert
  /// [Text], matching the pre-existing behaviour (#29 follow-up).
  Widget _buildTvDescriptionBlock({
    required String description,
    required int maxLines,
    required bool canExpand,
    required double maxWidth,
    required TextStyle? style,
  }) {
    if (!canExpand) {
      return Text(description, maxLines: maxLines, overflow: .ellipsis, style: style);
    }

    final painter = TextPainter(
      text: TextSpan(text: description, style: style),
      maxLines: maxLines,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    final isTruncated = painter.didExceedMaxLines;

    Widget text;
    if (!isTruncated) {
      painter.dispose();
      text = Text(description, maxLines: maxLines, overflow: .ellipsis, style: style);
    } else {
      // A plain overflow ellipsis reads as "just truncated text", identical
      // to every other clipped label in the app — nothing marked it as
      // tappable (#29 follow-up: "I need the description to be obvious you
      // can click it"). Mirrors CollapsibleText's own "···" badge (used for
      // the mobile/desktop overview) so truncated text reads the same way
      // everywhere — same 54px end-of-text reservation for the badge.
      final cutPoint = painter.getPositionForOffset(Offset(maxWidth - 54, painter.height - 1));
      final displayText = description.substring(0, cutPoint.offset).trimRight();
      painter.dispose();

      text = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: displayText, style: style),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                ),
                child: Text(
                  '···',
                  style: TextStyle(fontSize: 12, fontWeight: .bold, color: style?.color, letterSpacing: 2),
                ),
              ),
            ),
          ],
        ),
      );
    }

    _tvDescriptionFocusable = true;
    return GestureDetector(
      onTap: () => _toggleTvDescriptionExpanded(description),
      child: FocusableWrapper(
        focusNode: _tvDescriptionFocusNode,
        borderRadius: 8,
        onSelect: () => _toggleTvDescriptionExpanded(description),
        onNavigateUp: _backButtonFocusNode.requestFocus,
        onNavigateDown: _playButtonFocusNode.requestFocus,
        semanticLabel: t.common.readMore,
        child: text,
      ),
    );
  }

  void _toggleTvDescriptionExpanded(String description) {
    _setDetailState(() {
      _tvDescriptionExpandedFor = _tvDescriptionExpandedFor == description ? null : description;
    });
  }

  Color _tvDetailForegroundColor(BuildContext context) => Theme.of(context).colorScheme.onSurface;

  Color _tvDetailTitleShadowColor(BuildContext context) {
    final brightness = Theme.of(context).colorScheme.brightness;
    return brightness == Brightness.dark ? Colors.black.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.55);
  }

  Widget _buildTvDetailMetadataLine(BuildContext context, MediaItem metadata, double scale) {
    final lineMetadata = _tvDetailFocusedEpisode.value ?? metadata;
    final episodeLabel = formatSeasonEpisodeLabel(lineMetadata.parentIndex, lineMetadata.index);
    final qualityLabels = buildMediaQualityLabels(lineMetadata);
    // BACKLOG-Y29 follow-up (2026-10-03, real-device report): only the
    // genre line moved out to _buildTvDetailInfoBadges's bottom-right
    // overlay in the end — quality labels and file size came back here per
    // direct instruction ("put it back into the hero on the left... clearly
    // space we can put more back"), confirmed by the real screenshot: this
    // line has visible slack next to type/rating/content-rating/duration/
    // year.
    // BACKLOG-Y28 follow-up (2026-09-26, real device report + Plex
    // comparison): was 18 — matches TvSpotlightBackground's own metadata
    // line reduction (16 compact).
    final textStyle = TextStyle(
      color: _tvDetailForegroundColor(context),
      fontSize: 16 * scale,
      fontWeight: .w700,
      letterSpacing: 0.1,
    );
    // One line of spans that ends with "…" when it doesn't fit, instead of
    // a row clipped mid-word (UI-09).
    final children = <InlineSpan>[];

    void addSeparator() {
      if (children.isNotEmpty) children.add(const TextSpan(text: '  •  '));
    }

    void addTextPart(String text) {
      addSeparator();
      children.add(TextSpan(text: text));
    }

    void addWidgetPart(Widget widget) {
      addSeparator();
      children.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: widget));
    }

    if (lineMetadata.isEpisode && episodeLabel != null) addTextPart(episodeLabel);
    if (lineMetadata.isMovie) {
      addTextPart(t.discover.movie);
    } else if (lineMetadata.isShow) {
      addTextPart(t.discover.tvShow);
    }
    final ratingBadge = MediaRatingBadge.inlineForMedia(
      item: lineMetadata,
      fallbackItem: metadata,
      foregroundColor: textStyle.color,
      iconSize: textStyle.fontSize,
      spacing: 4 * scale,
      textStyle: textStyle,
    );
    if (ratingBadge != null) {
      addWidgetPart(ratingBadge);
    }
    if (lineMetadata.contentRating != null) addTextPart(formatContentRating(lineMetadata.contentRating!));
    if (lineMetadata.durationMs != null) addTextPart(formatDurationTextual(lineMetadata.durationMs!));
    if (lineMetadata.isEpisode && lineMetadata.originallyAvailableAt != null) {
      addTextPart(formatAbbreviatedDate(lineMetadata.originallyAvailableAt!));
    } else if (lineMetadata.year != null) {
      addTextPart(lineMetadata.year.toString());
    }
    for (final label in qualityLabels) {
      addTextPart(label);
    }
    if (_heroFileSizeBytes != null) addTextPart(ByteFormatter.formatBytes(_heroFileSizeBytes!));

    if (children.isEmpty) return const SizedBox.shrink();

    return Text.rich(
      TextSpan(children: children),
      style: textStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// Small pill chip for [_buildTvDetailInfoBadges] — deliberately smaller
  /// than [_buildMetadataChip] (used by the left metadata line and every
  /// other chip on this screen): BACKLOG-Y29 follow-up (2026-10-03,
  /// real-device report) — "move those to the bottom right of the actual
  /// hero itself and make them a little bit smaller", matching how small
  /// Plex's own equivalent bottom-right badges render.
  Widget _buildTvInfoBadgeChip(String text, double scale) {
    final colorScheme = Theme.of(context).colorScheme;
    return DetailPillChip(
      label: text,
      backgroundColor: colorScheme.secondaryContainer.withValues(alpha: 0.8),
      foregroundColor: colorScheme.onSecondaryContainer,
      horizontalPadding: 10 * scale,
      verticalPadding: 5 * scale,
      fontSize: 12 * scale,
    );
  }

  /// The genre list, overlaid at the bottom-right of the hero/backdrop
  /// image — `BACKLOG-Y29` (2026-10-03, direct Plex Android TV comparison,
  /// explicit user direction: "moving the hero genre row to the bottom
  /// right similar to Plex will let us claim that space"). Quality labels
  /// and file size came back to the left metadata line in the same-day
  /// follow-up round (see `_buildTvDetailMetadataLine`) — only genre stays
  /// here now. Positioned by the caller to share the same top/height box as
  /// `_buildTvDetailForeground`'s own text column (not the full screen
  /// height down to `foregroundBottom`), so this renders inside the hero
  /// itself, level with the action row, matching where Plex's own badges
  /// sit — not pinned to the literal bottom of the screen where it
  /// overlapped the Cast rail below (real-device report, 2026-10-03).
  ///
  /// Returns null (render nothing) when there's genuinely no genre to show,
  /// so the caller doesn't reserve dead space.
  Widget? _buildTvDetailInfoBadges(BuildContext context, MediaItem metadata, double scale) {
    // Genres come from the show/movie, not the focused episode, so this
    // stays stable as episode rows gain focus — same reasoning the old
    // in-column genre line had (see its own removed doc comment history).
    final genres = metadata.genres ?? const <String>[];
    // Feature 46: "Watched by" sits above the genre chip (display-only on
    // TV — not in the D-pad order yet), same as Discovery's TV hero.
    final tmdbId = _traktIds?.tmdb;
    final showWatchers = tmdbId != null && (metadata.isMovie || metadata.isShow);
    if (genres.isEmpty && !showWatchers) return null;
    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .end,
      children: [
        if (showWatchers)
          // Same pill as the genre chip below — bare white text vanished
          // over bright artwork (real-device report, 2026-10-15).
          ScrobWatchersRow(
            tmdbId: tmdbId,
            isShow: metadata.isShow,
            interactive: false,
            asChip: true,
            scale: scale,
            padding: const EdgeInsets.only(bottom: 8),
          ),
        // One chip per genre, so a long list wraps between genres and never
        // leaves a bullet at the end of a line (UI-09).
        if (genres.isNotEmpty)
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 6 * scale,
            runSpacing: 6 * scale,
            children: [for (final genre in genres) _buildTvInfoBadgeChip(genre, scale)],
          ),
      ],
    );
  }

  String? _tvDetailDescription(MediaItem metadata, {required bool hideSpoilers}) {
    final focusedEpisode = _tvDetailFocusedEpisode.value;
    if (focusedEpisode == null) return _tvDetailItemDescription(metadata, hideSpoilers: hideSpoilers);

    final episodeDescription = _tvDetailItemDescription(
      focusedEpisode,
      hideSpoilers: hideSpoilers,
      showSpoilerFallback: false,
    );
    if (episodeDescription != null) return episodeDescription;

    final season = _tvDetailSeasonForEpisode(focusedEpisode, metadata);
    final seasonDescription = season == null ? null : _tvDetailItemDescription(season, hideSpoilers: hideSpoilers);
    if (seasonDescription != null) return seasonDescription;

    final showDescription = _tvDetailItemDescription(metadata, hideSpoilers: hideSpoilers);
    if (showDescription != null) return showDescription;

    if (hideSpoilers && focusedEpisode.shouldHideSpoiler) return focusedEpisode.title;
    return null;
  }

  String? _tvDetailItemDescription(MediaItem item, {required bool hideSpoilers, bool showSpoilerFallback = true}) {
    final shouldHideSpoiler = hideSpoilers && item.shouldHideSpoiler;
    final summary = shouldHideSpoiler ? null : item.summary;
    if (summary != null && summary.isNotEmpty) return summary;
    if (showSpoilerFallback && shouldHideSpoiler && item.isEpisode) return item.title;
    return null;
  }

  /// See [HubSection.genreBackdropBuilder]. This item has no per-genre
  /// backdrop source (unlike Discovery's own genre-browse row, which
  /// fetches one per TMDB genre) — uses this item's own `artPath` for
  /// every genre tile instead, the same backdrop already behind the hero.
  /// `null` when there's no art to show, falling back to `GenreTile`'s
  /// flat colour-tint treatment.
  WidgetBuilder? _tvDetailGenreBackdropBuilder(MediaItem metadata) {
    final artPath = metadata.artPath ?? metadata.thumbPath;
    if (artPath == null || artPath.isEmpty) return null;
    final client = _getMediaClientForMetadata(context);
    return (context) =>
        OptimizedMediaImage(client: client, imagePath: artPath, fit: BoxFit.cover, imageType: ImageType.art);
  }

  List<MediaHub> _tvDetailHubs(MediaItem metadata) {
    final hubs = <MediaHub>[];
    if (metadata.isShow && !_showEpisodesDirectly && _seasonsLoadFailed) {
      hubs.add(
        MediaHub(
          id: _tvDetailSeasonsErrorHubId,
          title: t.libraries.groupings.seasons,
          type: 'episode',
          items: const [],
          size: 0,
        ),
      );
    } else if (metadata.isShow && !_showEpisodesDirectly && _seasons.isNotEmpty) {
      // Emit a hub for every season so TV users can choose a season before its
      // episodes are fetched. Extra pages load in-place when focus reaches the
      // last loaded episode; the trailing slot is reserved for loading/retry.
      for (var i = 0; i < _seasons.length; i++) {
        final season = _seasons[i];
        final state = _seasonEpisodePager.stateFor(season.id);
        final episodes = i == _selectedSeasonIndex ? _episodes : state.items;
        final total = state.totalCount > episodes.length ? state.totalCount : (season.leafCount ?? episodes.length);
        hubs.add(
          MediaHub(
            id: '$_tvDetailSeasonHubIdPrefix$i',
            title: season.title?.isNotEmpty == true ? season.title! : (season.displaySubtitle ?? season.displayTitle),
            type: 'episode',
            items: episodes,
            size: total,
          ),
        );
      }
    } else if (_episodes.isNotEmpty) {
      final total = _allEpisodesTotal > _episodes.length ? _allEpisodesTotal : _episodes.length;
      hubs.add(
        MediaHub(
          id: 'detail_episodes',
          title: t.libraries.groupings.episodes,
          type: 'episode',
          items: _episodes,
          size: total,
        ),
      );
    } else if ((metadata.isShow && _showEpisodesDirectly) || metadata.isSeason) {
      if (_allEpisodesPageError || _isLoadingEpisodes) {
        hubs.add(
          MediaHub(
            id: 'detail_episodes',
            title: t.libraries.groupings.episodes,
            type: 'episode',
            items: const [],
            size: 0,
          ),
        );
      }
    }
    // Episodes (built above, when present) always leads, since it's the
    // primary content-navigation hub, not a "details" one.
    hubs.addAll(_detailRowHubs(metadata));
    // BACKLOG-Y29 follow-up (2026-10-03, explicit user direction): "I do
    // want a comments row and rating just like mobile and desktop" — same
    // trailing order mobile/desktop already use (Friends Activity, then
    // Scrob Ratings, then Comments last). Empty `items`/`size: 0` — these
    // render through `_tvDetailEmbeddedSectionBuilder` instead of
    // `GenericHubRow`'s card list (see `_tvDetailHubs`'s own `HubRowList`
    // call site), so there's no MediaItem list to populate.
    if (_showFriendsRail) {
      hubs.add(
        MediaHub(
          id: _tvDetailFriendsActivityHubId,
          title: t.trakt.friendsActivitySectionTitle,
          type: 'friends_activity',
          items: const [],
          size: 0,
        ),
      );
    }
    if (_showCommentsSection) {
      hubs.add(
        MediaHub(
          id: _tvDetailCommentsHubId,
          title: t.trakt.commentsSectionTitle,
          type: 'comments',
          items: const [],
          size: 0,
        ),
      );
    }
    return hubs;
  }

  /// See `HubRowList.embeddedFocusFirstForHub` — each embedded section
  /// widget already exposes a public `focusFirst()` via its own `GlobalKey`
  /// (the same keys the mobile/desktop column above uses — safe to share
  /// since only one of the two build paths is ever mounted for a given
  /// device).
  VoidCallback? _tvDetailEmbeddedFocusFirst(MediaHub hub) {
    if (hub.id == _tvDetailFriendsActivityHubId) return () => _friendsRailKey.currentState?.focusFirst();
    if (hub.id == _tvDetailCommentsHubId) return () => _commentsKey.currentState?.focusFirst();
    return null;
  }

  /// Jumps the TV detail rail's active hub straight to Comments or Ratings
  /// — the action row's own Comments/Ratings buttons' TV behavior
  /// (BACKLOG-Y29 follow-up, 2026-10-03, explicit user direction: "when I
  /// tap/click/press the comments and ratings... button I am taken to that
  /// rail"), replacing the old full-screen/bottom-sheet navigation those
  /// buttons used before this hub existed.
  void _jumpTvDetailRailToHub(String hubId) {
    _clearTvDetailFocusedEpisode();
    _tvDetailRailKey.currentState?.jumpToHub(hubId);
  }

  String? _tvDetailInitialHubId(MediaItem metadata) {
    if (metadata.isShow && !_showEpisodesDirectly && _seasons.isNotEmpty) {
      return '$_tvDetailSeasonHubIdPrefix$_selectedSeasonIndex';
    }
    if ((metadata.isShow && _showEpisodesDirectly) || metadata.isSeason) {
      return 'detail_episodes';
    }
    return null;
  }

  String? _tvDetailInitialItemId(MediaItem metadata) {
    if (widget.initialEpisodeId != null) return widget.initialEpisodeId;
    if (!metadata.isShow) return null;
    return _onDeckEpisode?.id;
  }

  List<MediaItem> _tvDetailActorItems(MediaItem metadata) {
    // Uses _effectiveRoles (not metadata.roles directly) so this picks up
    // Jellyfin's lazily-loaded cast once _loadCast resolves and triggers a
    // rebuild — same data source as the mobile/desktop cast row.
    //
    // Real-device report (2026-10-01): TV showed no Cast rail at all for a
    // title where mobile/desktop's cast row did render - traced to this
    // method previously dropping any role whose `tag` (actor name) was
    // blank, which mobile/desktop's old hand-built cast row never
    // filtered on. For a title where every role happened to have a blank
    // tag, that left TV with zero actors and no hub at all while mobile
    // still showed a (blank-named) row. No longer filters - same roles,
    // same order, on both platforms.
    final roles = _effectiveRoles;
    if (roles == null || roles.isEmpty) return const [];

    return [for (var i = 0; i < roles.length; i++) _tvDetailActorItem(metadata, roles[i], i)];
  }

  MediaItem _tvDetailActorItem(MediaItem metadata, MediaRole actor, int index) {
    final personId = actor.id?.trim();
    return MediaItem(
      id: personId != null && personId.isNotEmpty ? '${metadata.id}_actor_$personId' : '${metadata.id}_actor_$index',
      backend: metadata.backend,
      kind: MediaKind.unknown,
      title: actor.tag,
      parentTitle: actor.role,
      thumbPath: actor.thumbPath,
      serverId: metadata.serverId,
      serverName: metadata.serverName,
      raw: {if (personId != null && personId.isNotEmpty) _tvDetailActorPersonIdRawKey: personId},
    );
  }

  bool _handleTvDetailRailItemActivated(MediaHub hub, MediaItem item) {
    if (hub.id == _tvDetailGenreHubId) {
      final genre = item.raw?[_tvDetailGenreRawKey];
      if (genre is String && genre.isNotEmpty) unawaited(_openGenreInLibrary(genre));
      return true;
    }
    if (hub.id == _tvDetailStudioHubId) {
      final studio = item.raw?[_tvDetailStudioRawKey];
      if (studio is String && studio.isNotEmpty) unawaited(_openStudioInLibrary(studio));
      return true;
    }
    if (hub.id != _tvDetailActorsHubId) return false;
    final personId = item.raw?[_tvDetailActorPersonIdRawKey];
    if (personId is String && personId.isNotEmpty) {
      _navigateToActorMedia(
        MediaRole(id: personId, tag: item.displayTitle, role: item.parentTitle, thumbPath: item.thumbPath),
      );
    }
    return true;
  }

  void _setTvDetailActionRowFocus(bool hasFocus) {
    _tvDetailActionRowHasFocus = hasFocus;
    if (hasFocus) _clearTvDetailFocusedEpisode();
  }

  void _focusTvDetailActionRow() {
    _tvDetailActionRowHasFocus = true;
    _clearTvDetailFocusedEpisode();
    _playButtonFocusNode.requestFocus();
  }

  void _handleTvDetailFocusedRailItemChanged(MediaHub hub, MediaItem item) {
    if (_tvDetailActionRowHasFocus) {
      _clearTvDetailFocusedEpisode();
      return;
    }
    if (!_isTvDetailEpisodeHub(hub) || !item.isEpisode) {
      _clearTvDetailFocusedEpisode();
      return;
    }
    if (_tvDetailFocusedEpisode.value?.id == item.id) return;
    _tvDetailFocusedEpisode.value = item;
    if (hub.id == 'detail_episodes') {
      if (!_allEpisodesPageError && _episodes.isNotEmpty && item.id == _episodes.last.id) {
        unawaited(_loadMoreAllEpisodes());
      }
      return;
    }
    if (hub.id == '$_tvDetailSeasonHubIdPrefix$_selectedSeasonIndex' &&
        !_seasonEpisodesPageError &&
        _episodes.isNotEmpty &&
        item.id == _episodes.last.id) {
      unawaited(_loadMoreSeasonEpisodes());
    }
  }

  void _handleTvDetailHubChanged(MediaHub hub, int index) {
    if (!_isTvDetailEpisodeHub(hub)) {
      _clearTvDetailFocusedEpisode();
      return;
    }
    if (hub.items.isEmpty) _clearTvDetailFocusedEpisode();
    if (!hub.id.startsWith(_tvDetailSeasonHubIdPrefix)) return;
    final seasonIndex = int.tryParse(hub.id.substring(_tvDetailSeasonHubIdPrefix.length));
    if (seasonIndex == null || seasonIndex < 0 || seasonIndex >= _seasons.length) return;
    final season = _seasons[seasonIndex];
    final state = _seasonEpisodePager.stateFor(season.id);
    final hasLoadedState =
        _seasonEpisodePager.hasState(season.id) && !state.isInitialLoading && !state.initialLoadFailed;
    if (_selectedSeasonIndex == seasonIndex &&
        (hasLoadedState || _episodes.isNotEmpty || _isLoadingSeasonEpisodes || _seasonEpisodesFirstPageError)) {
      return;
    }

    if (hasLoadedState) {
      _seasonEpisodePager.completeFirstPage(season.id, state.items, state.totalCount);
      setStateIfMounted(() {
        _selectedSeasonIndex = seasonIndex;
        _episodes = List.of(_seasonEpisodePager.stateFor(season.id).items);
      });
      unawaited(_prefetchAdjacentSeasonEpisodePages(seasonIndex));
      _pruneDistantSeasonPages(seasonIndex);
      return;
    }

    setStateIfMounted(() {
      _selectedSeasonIndex = seasonIndex;
      _episodes = const <MediaItem>[];
      _seasonEpisodePager.markFirstPageLoading(season.id);
    });
    unawaited(_fetchSeasonEpisodes(seasonIndex));
    unawaited(_prefetchAdjacentSeasonEpisodePages(seasonIndex));
    _pruneDistantSeasonPages(seasonIndex);
  }

  /// What the rail should show in a hub's trailing slot: a spinner while the
  /// selected season page loads or a retry tile if it failed. Episode hubs do
  /// not use the legacy "View All" slot; they page in-place on focus.
  HubRowTrailing _tvDetailTrailingState(MediaHub hub) {
    if (hub.id == _tvDetailSeasonsErrorHubId) return HubRowTrailing.error;
    final isFlatten = hub.id == 'detail_episodes';
    final isSeason = hub.id.startsWith(_tvDetailSeasonHubIdPrefix);
    if (!isFlatten && !isSeason) return hub.more ? HubRowTrailing.viewAll : HubRowTrailing.none;
    if (isFlatten) {
      if (_allEpisodesPageError) return HubRowTrailing.error;
      if (_isLoadingEpisodes || _isLoadingAllEpisodes) return HubRowTrailing.loading;
      return HubRowTrailing.none;
    }
    final isSelectedSeason = hub.id == '$_tvDetailSeasonHubIdPrefix$_selectedSeasonIndex';
    if (isSelectedSeason) {
      if (_seasonEpisodesFirstPageError || _seasonEpisodesPageError) return HubRowTrailing.error;
      if (_isLoadingSeasonEpisodes || _isLoadingMoreSeasonEpisodes) return HubRowTrailing.loading;
    }
    return HubRowTrailing.none;
  }

  void _retryTvDetailHub(MediaHub hub) {
    if (hub.id == _tvDetailSeasonsErrorHubId) {
      unawaited(_loadSeasons());
      return;
    }
    if (hub.id == 'detail_episodes') {
      unawaited(_episodes.isEmpty ? _fetchAllEpisodes() : _loadMoreAllEpisodes());
      return;
    }
    if (hub.id.startsWith(_tvDetailSeasonHubIdPrefix)) {
      final seasonIndex = int.tryParse(hub.id.substring(_tvDetailSeasonHubIdPrefix.length));
      if (seasonIndex != null && seasonIndex >= 0 && seasonIndex < _seasons.length) {
        final state = _seasonEpisodePager.stateFor(_seasons[seasonIndex].id);
        unawaited(state.items.isNotEmpty ? _loadMoreSeasonEpisodes() : _fetchSeasonEpisodes(seasonIndex));
      }
    }
  }

  IconData _getTvDetailHubIcon(MediaHub hub, int index) {
    if (hub.id == _tvDetailSeasonsErrorHubId) return Symbols.error_outline_rounded;
    if (hub.id.startsWith(_tvDetailSeasonHubIdPrefix)) return Symbols.tv_rounded;
    if (hub.id == 'detail_episodes') return Symbols.tv_rounded;
    if (hub.id == _tvDetailExtrasHubId) return Symbols.theaters_rounded;
    if (hub.id == _tvDetailGenreHubId) return Symbols.sell_rounded;
    if (hub.id == _tvDetailStudioHubId) return Symbols.business_rounded;
    // 2026-09-20: was Symbols.group_rounded — matches the Cast icon every
    // other Cast header on both screens now uses (mobile/desktop Library
    // and Discovery, and request_detail_screen.dart's own TV Cast hub,
    // fixed alongside this one).
    if (hub.id == _tvDetailActorsHubId) return Symbols.theater_comedy_rounded;
    // Unused by these 3 — their embedded section widgets draw their own
    // title/icon — but `iconForHub` is non-nullable, so this still needs a
    // sensible value rather than falling through to _getRelatedHubIcon's
    // generic default.
    if (hub.id == _tvDetailFriendsActivityHubId) return Symbols.groups_rounded;
    if (hub.id == _tvDetailCommentsHubId) return Symbols.comment_rounded;
    return _getRelatedHubIcon(hub);
  }
}
