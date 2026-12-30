part of '../../media_detail_screen.dart';

/// What the buttons and chips do: play, download, open a library chip, refresh.
extension _MediaDetailActions on _MediaDetailScreenState {
  void _patchItemEverywhere(MediaItem item) {
    final base = _fullMetadata ?? widget.metadata;
    if (base.id == item.id) {
      _fullMetadata = _normalizeRefreshedItem(item, base);
    }

    final onDeckEpisode = _onDeckEpisode;
    if (onDeckEpisode != null && onDeckEpisode.id == item.id) {
      _onDeckEpisode = _normalizeRefreshedItem(item, onDeckEpisode);
    }

    _patchItemInList(_seasons, item);
    _patchItemInList(_episodes, item);
    _syncFlattenEpisodeState();
    _seasonEpisodePager.patchEpisode(item.id, (existing) => _normalizeRefreshedItem(item, existing));
    final extras = _extras;
    if (extras != null) {
      _patchItemInList(extras, item);
    }

    _relatedHubs = _patchItemInHubs(_relatedHubs, item);
  }

  void _patchItemInList(List<MediaItem> items, MediaItem item) {
    for (var i = 0; i < items.length; i++) {
      if (items[i].id == item.id) {
        items[i] = _normalizeRefreshedItem(item, items[i]);
      }
    }
  }

  List<MediaHub> _patchItemInHubs(List<MediaHub> hubs, MediaItem item) {
    var changed = false;
    final updatedHubs = <MediaHub>[];
    for (final hub in hubs) {
      var hubChanged = false;
      final items = List<MediaItem>.of(hub.items);
      for (var i = 0; i < items.length; i++) {
        if (items[i].id == item.id) {
          items[i] = _normalizeRefreshedItem(item, items[i]);
          hubChanged = true;
        }
      }
      changed = changed || hubChanged;
      updatedHubs.add(hubChanged ? hub.copyWith(items: items) : hub);
    }
    return changed ? updatedHubs : hubs;
  }

  Future<void> _refreshItemInPlace(String itemId) async {
    final client = _getMediaClientForMetadata(context);
    if (client == null) return;

    try {
      final refreshed = await client.fetchItem(itemId);
      if (refreshed == null || !mounted) return;
      setStateIfMounted(() {
        _patchItemEverywhere(refreshed);
      });
    } catch (e) {
      appLogger.d('Item refresh failed for $itemId', error: e);
    }
  }

  /// Lightweight refresh for watch state changes - no loader, preserves scroll
  Future<void> _refreshWatchState() async {
    // Backend-neutral. Plex bundles metadata + on-deck in one round-trip
    // (`?includeOnDeck=1`); Jellyfin's [fetchItemWithOnDeck] returns
    // onDeckEpisode=null and on-deck repopulates from cached lists on
    // the next navigation.
    final mediaClient = _getMediaClientForMetadata(context);
    if (mediaClient == null) return;
    final serverId = _metadata.serverId;
    if (serverId == null) return;
    final serverName = _metadata.serverName;

    try {
      final result = await mediaClient.fetchItemWithOnDeck(_metadata.id);
      final metadata = result.item;
      final onDeckEpisode = result.onDeckEpisode;
      if (metadata != null) {
        final refreshedMetadata = _withFallbackLibrary(
          metadata.copyWith(serverId: serverId, serverName: serverName ?? metadata.serverName),
          _metadata,
        );
        final refreshedOnDeck = onDeckEpisode == null
            ? null
            : _withFallbackLibrary(
                onDeckEpisode.copyWith(serverId: serverId, serverName: serverName ?? onDeckEpisode.serverName),
                refreshedMetadata,
              );
        setStateIfMounted(() {
          _fullMetadata = refreshedMetadata;
          _onDeckEpisode = refreshedOnDeck;
        });
      }

      // Do not refresh seasons/episodes here. The watch event has already
      // patched loaded rows, and rebuilding those lists causes visible rail
      // churn on TV/detail layouts.
    } catch (e) {
      appLogger.d('Watch-state refresh failed', error: e);
    }
  }

  KeyEventResult _handleMediaDetailBackKey(FocusNode _, KeyEvent event) {
    if (_consumeBackAfterChildPop(event)) return KeyEventResult.handled;
    return handleBackKeyNavigation(context, event, result: _watchStateChanged);
  }

  /// Home/"up one level" buttons (BACKLOG-C6/C9) only make sense for
  /// movie/show/episode pages — not collections (own screen), music (unsupported
  /// here), or any other non-hierarchical content this screen might show.
  bool get _showHomeAndUpButtons => _metadata.kind == MediaKind.movie || _metadata.kind.isShowRelated;

  /// Feature 76: inside a tab the navigation is on screen and choosing Home there does this, so the
  /// button only shows on a page that covers the navigation.
  bool get _showHomeButton => !isInsideTab(context);

  void _showRatingDialog(BuildContext sheetContext, MediaItem metadata) {
    OverlaySheetController.showAdaptive(
      sheetContext,
      builder: (context) => RatingBottomSheet(
        item: metadata,
        serverClient: _getMediaClientForMetadata(this.context),
        onServerRatingChanged: (rating) {
          setStateIfMounted(() {
            _fullMetadata = (_fullMetadata ?? widget.metadata).copyWith(userRating: rating);
          });
        },
        onServerFavoriteChanged: (favorite) {
          setStateIfMounted(() {
            _fullMetadata = (_fullMetadata ?? widget.metadata).copyWith(isFavorite: favorite);
          });
        },
      ),
    );
  }

  String _syncRuleKeyForMetadata(BuildContext context, DownloadProvider downloadProvider, MediaItem metadata) {
    final serverId = metadata.serverId;
    final client = _getMediaClientForMetadata(context);
    if (client == null || serverId == null) return metadata.globalKey;
    return downloadProvider.syncRuleKeyForClient(client, metadata.id, serverId: ServerId(serverId));
  }

  /// Genre/studio chip tap-through (BACKLOG-Y3 phase 4, Feature 44): the
  /// landing page, "In your library" first (this item's own library section,
  /// whose View All is the Library grid), then the Discovery rows for the
  /// same name on TMDB — looked up by the landing page itself.
  Future<void> _openGenreInLibrary(String genre) =>
      _openLibraryChip(genre, LandingLookup.genre, (kind) => LibraryQuery(kind: kind, genres: [genre]));

  /// Studio chip — same as [_openGenreInLibrary], via the generic filter
  /// clause (`library_query_translator.dart` maps `field: 'studio'` to each
  /// backend's own studio filter).
  Future<void> _openStudioInLibrary(String studio) => _openLibraryChip(
    studio,
    LandingLookup.company,
    (kind) => LibraryQuery(
      kind: kind,
      filters: [
        LibraryFilter(field: 'studio', values: [studio]),
      ],
    ),
  );

  Future<void> _openLibraryChip(String name, LandingLookup lookup, LibraryQuery Function(MediaKind kind) query) async {
    final libraryId = await _resolveLibraryIdForChipNavigation();
    final serverId = _metadata.serverId;
    final kind = _libraryQueryKind;
    if (libraryId == null || serverId == null || kind == null) {
      if (mounted) showErrorSnackBar(context, t.messages.unableToDetermineLibrarySection);
      return;
    }
    if (!mounted) return;
    unawaited(
      ContextLandingScreen.open(
        context,
        CatalogLanding(
          title: name,
          kind: kind == MediaKind.movie ? DiscoverMediaKind.movie : DiscoverMediaKind.tv,
          lookup: lookup,
          library: LandingLibrarySlice(
            libraryId: libraryId,
            serverId: serverId,
            serverName: _metadata.serverName,
            backend: _metadata.backend,
            baseQuery: query(kind),
            libraryKind: kind,
          ),
        ),
      ),
    );
  }

  /// Shows actions for a synced item: edit count, remove rule, delete downloads.
  Future<void> _showSyncRuleActions(
    BuildContext context,
    DownloadProvider downloadProvider,
    MediaItem metadata, {
    required String ruleKey,
    required String downloadGlobalKey,
  }) async {
    final syncRule = downloadProvider.getSyncRule(ruleKey);
    if (syncRule == null) return;

    final selected = await showOptionPickerDialog<_SyncRuleAction>(
      context,
      title: t.downloads.manageSyncRule,
      options: [
        (icon: Symbols.edit_rounded, label: t.downloads.editSyncRule, value: _SyncRuleAction.edit),
        (icon: Symbols.sync_disabled_rounded, label: t.downloads.removeSyncRule, value: _SyncRuleAction.remove),
        (icon: Symbols.delete_rounded, label: t.downloads.deleteDownload, value: _SyncRuleAction.delete),
      ],
    );

    if (selected == null || !context.mounted) return;

    switch (selected) {
      case _SyncRuleAction.edit:
        final updated = await editSyncRuleCount(
          context,
          downloadProvider: downloadProvider,
          globalKey: ruleKey,
          currentCount: syncRule.episodeCount,
          displayTitle: metadata.displayTitle,
        );
        if (updated && context.mounted) {
          showSuccessSnackBar(context, t.downloads.syncRuleUpdated);
        }

      case _SyncRuleAction.remove:
        final removed = await confirmAndRemoveSyncRule(
          context,
          downloadProvider: downloadProvider,
          globalKey: ruleKey,
          displayTitle: metadata.displayTitle,
        );
        if (removed && context.mounted) {
          showSuccessSnackBar(context, t.downloads.syncRuleRemoved);
        }

      case _SyncRuleAction.delete:
        final confirmed = await showDeleteConfirmation(
          context,
          title: t.downloads.deleteDownload,
          message: t.downloads.deleteConfirm(title: metadata.displayTitle),
        );
        if (confirmed && context.mounted) {
          await downloadProvider.deleteSyncRule(ruleKey);
          await downloadProvider.deleteDownload(downloadGlobalKey);
          if (context.mounted) {
            showSuccessSnackBar(context, t.downloads.downloadDeleted);
          }
        }
    }
  }
}
