import 'dart:async';
import '../media/ids.dart';
import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../providers/watch_state_store.dart';
import '../media/media_backend.dart';
import '../media/discover_media_item.dart';
import '../media/media_item.dart';
import '../media/media_item_types.dart';
import '../media/media_kind.dart';
import '../media/media_playlist.dart';
import '../media/media_server_client.dart';
import '../metadata_edit/metadata_edit_adapters.dart';
import '../media/media_version.dart';
import '../mixins/controller_disposer_mixin.dart';
import '../services/downloads_availability.dart';
import '../services/plex_client.dart';
import '../services/media_list_playback_launcher.dart';
import '../services/offline_watch_sync_service.dart';
import '../services/playlist_items_loader.dart';
import '../services/watch_actions.dart';
import '../services/watch_state/library_match_finder.dart';
import '../services/watch_state/watch_state_service.dart';
import '../services/watch_state/watch_state_snackbar.dart';
import '../services/trackers/tracker.dart';
import '../services/trackers/tracker_registry.dart';
import '../providers/discover_watched_cache.dart';
import '../models/transcode_quality_preset.dart';
import '../utils/download_version_utils.dart';
import '../utils/download_utils.dart';
import '../utils/quality_preset_labels.dart';
import '../utils/media_version_resolver.dart';
import '../utils/global_key_utils.dart';
import '../providers/download_provider.dart';
import '../providers/multi_server_provider.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/profile.dart';
import '../services/jellyfin_client.dart';
import '../utils/provider_extensions.dart';
import '../utils/app_logger.dart';
import '../utils/library_refresh_notifier.dart';
import '../utils/media_navigation_helper.dart';
import '../utils/media_server_http_client.dart';
import '../services/companion_remote/send_to.dart';
import '../utils/platform_detector.dart';
import '../utils/snackbar_helper.dart';
import '../utils/dialogs.dart';
import '../services/external_player_service.dart';
import '../focus/focusable_button.dart';
import '../focus/focusable_text_field.dart';
import '../screens/plex_match_screen.dart';
import '../screens/media_detail_screen.dart';
import '../screens/metadata_edit_screen.dart';
import '../utils/smart_deletion_handler.dart';
import '../utils/video_player_navigation.dart';
import '../utils/deletion_notifier.dart';
import '../widgets/app_menu.dart';
import '../widgets/file_info_bottom_sheet.dart';
import 'pill_input_decoration.dart';
import '../widgets/focusable_list_tile.dart';
import '../widgets/overlay_sheet.dart';
import '../widgets/rating_bottom_sheet.dart';
import '../services/trackers/tracker_id_resolver.dart';
import '../utils/external_ids.dart';
import 'package:collection/collection.dart';
import '../providers/seerr_provider.dart';
import '../screens/discovery/seerr_request_cancel.dart';
import '../i18n/strings.g.dart';
import 'fix_version_flow.dart';
import 'app_popup.dart';
import '../navigation/tab_navigator.dart';

part 'media_context_menu/actions.dart';
part 'media_context_menu/entries.dart';
part 'media_context_menu/pickers.dart';

class _MenuAction {
  final String value;
  final IconData icon;
  final String label;
  final bool destructive;

  _MenuAction({required this.value, required this.icon, required this.label, this.destructive = false});
}

bool isAdminActionAllowedForMediaItem({
  required bool isOwnerOrAdmin,
  required MediaBackend? itemBackend,
  required Profile? activeProfile,
}) {
  final blockedByPlexHomeRole =
      itemBackend == MediaBackend.plex && activeProfile != null && activeProfile.isPlexHome && !activeProfile.plexAdmin;
  return isOwnerOrAdmin && !blockedByPlexHomeRole;
}

/// A reusable wrapper widget that adds a context menu (long press / right click)
/// to any media item with appropriate actions based on the item type.
class MediaContextMenu extends StatefulWidget {
  /// Either a [MediaItem] or a [MediaPlaylist]. Typed as [Object] because
  /// Dart has no nominal union type — guarded at runtime via the
  /// [_itemAsMediaItem] / [_itemAsPlaylist] helpers.
  final Object item;
  final void Function(String itemId)? onRefresh;
  final VoidCallback? onRemoveFromContinueWatching;
  final VoidCallback? onListRefresh; // For refreshing list after deletion
  final VoidCallback? onTap;

  /// Plays the item's trailer. When non-null a "Play trailer" item is added to
  /// the menu. Only the detail screen passes this (it resolves the trailer from
  /// Plex extras), so the item never appears on card/browse context menus. This
  /// keeps the trailer reachable even when the detail row hides its trailer
  /// button to fit a small screen.
  final VoidCallback? onPlayTrailer;
  final Widget child;
  final bool isInContinueWatching;
  final String? collectionId; // The collection ID if displaying within a collection

  const MediaContextMenu({
    super.key,
    required this.item,
    this.onRefresh,
    this.onRemoveFromContinueWatching,
    this.onListRefresh,
    this.onTap,
    this.onPlayTrailer,
    required this.child,
    this.isInContinueWatching = false,
    this.collectionId,
  });

  @override
  State<MediaContextMenu> createState() => MediaContextMenuState();
}

class MediaContextMenuState extends State<MediaContextMenu> {
  bool _openedFromKeyboard = false;
  bool _isContextMenuOpen = false;

  bool get isContextMenuOpen => _isContextMenuOpen;

  /// The widget's [item] cast as a [MediaItem], resolved against the session
  /// watch-state store so the offered actions match what the card shows.
  /// Returns `null` for playlists.
  MediaItem? get _mediaItem {
    final item = widget.item;
    return item is MediaItem ? context.readFreshWatchState(item) : null;
  }

  /// The widget's [item] cast as a [MediaPlaylist]. Returns `null` for media items.
  MediaPlaylist? get _playlist => widget.item is MediaPlaylist ? widget.item as MediaPlaylist : null;

  /// Show the context menu programmatically.
  /// Used for keyboard/gamepad long-press activation; [position] is where a
  /// pointer opened it (null from a key) — the menu itself is the app's one
  /// popup either way (BACKLOG-AA40).
  void showContextMenu(BuildContext menuContext, {Offset? position}) {
    _openedFromKeyboard = position == null;
    _showContextMenu(menuContext);
  }

  /// Get the correct PlexClient for this item's server. Throws on
  /// non-Plex backends — Plex-only flows (Add to Collection, match,
  /// unmatch, etc.) call this directly. Backend-neutral flows must use
  /// [_getMediaClientForItem] instead.
  PlexClient _getClientForItem() => context.getPlexClientWithFallback(serverIdOrNull(_itemServerId));

  /// Backend-neutral client for the active item's server. Used by flows
  /// that work for Jellyfin too (downloads, basic browse).
  MediaServerClient _getMediaClientForItem() => context.getMediaClientWithFallback(serverIdOrNull(_itemServerId));

  T? _tryRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  void _showContextMenu(BuildContext context) async {
    if (_isContextMenuOpen) return;
    _isContextMenuOpen = true;

    final previousFocus = FocusManager.instance.primaryFocus;
    bool didNavigate = false;

    final mediaItem = _mediaItem;
    final playlist = _playlist;
    final isPlaylist = playlist != null;
    final mediaKind = mediaItem?.kind;
    final isCollection = mediaKind == MediaKind.collection;

    // Backend-aware gate: a few menu items remain Plex-only because the
    // server-side feature has no Jellyfin equivalent (match/unmatch).
    // No fallback: items without a backend marker show only neutral actions —
    // dispatching a Plex-only action against an unknown-backend item could
    // crash or hit the wrong server.
    final itemBackend = mediaItem?.backend ?? playlist?.backend;
    final isPlex = itemBackend == MediaBackend.plex;

    final isPartiallyWatched = mediaItem?.isPartiallyWatched ?? false;

    final hasActiveProgress =
        mediaKind != null &&
        (mediaKind == MediaKind.movie || mediaKind == MediaKind.episode) &&
        mediaItem?.hasActiveProgress == true;

    // Check if user has admin privileges. Backend-neutral: Plex uses the
    // server-owned flag (folded with the active Plex Home profile's admin
    // bit, when applicable); Jellyfin uses `JellyfinConnection.isAdministrator`
    // captured at sign-in.
    final multiServerProvider = Provider.of<MultiServerProvider>(context, listen: false);
    final activeProfile = context.read<ActiveProfileProvider>().active;
    final isOwnerOrAdmin =
        _itemServerId != null && multiServerProvider.serverManager.isOwnerOrAdmin(ServerId(_itemServerId!));
    final isAdmin = isAdminActionAllowedForMediaItem(
      isOwnerOrAdmin: isOwnerOrAdmin,
      itemBackend: itemBackend,
      activeProfile: activeProfile,
    );

    // Backend capabilities gate menu items so we don't expose actions the
    // active server cannot perform.
    final mediaClient = _itemServerId != null ? multiServerProvider.getClientForServer(ServerId(_itemServerId!)) : null;
    final canTranscode = mediaClient?.capabilities.videoTranscoding ?? false;
    // Static capabilities stay truthy while the server is unreachable, so
    // version/quality choices need a liveness check on top.
    final itemServerOnline =
        _itemServerId != null && multiServerProvider.serverManager.isClientOnline(ServerId(_itemServerId!));
    final canRemoveFromContinueWatching = mediaClient?.capabilities.continueWatchingRemoval ?? false;
    final canEditMetadata = isAdmin && supportsMetadataEdit(mediaClient, mediaKind);

    final menuActions = <_MenuAction>[];

    // Feature 40: a Discovery stand-in (`DiscoverMediaItem.toMediaItem`, e.g.
    // My/Server Requests or a Discovery category grid) has no server item
    // behind it, so the library actions below can't work on it. It gets its
    // own set instead (Feature 41 — one watch-state framework):
    // - Mark as Watched/Unwatched goes through WatchStateService: the
    //   title's library copy if there is one, plus every tracker whose
    //   watch-state scope covers Discovery.
    // - Rate opens the one rating sheet: a library row when there's a copy,
    //   plus a row per tracker with Rate on.
    // - Cancel Request only on My Requests (inside a RequestMenuScope), for
    //   the signed-in profile's own request.
    final discoverItem = mediaItem?.discoverItem;
    SeerrRequest? ownRequest;
    SeerrRequest? listedRequest;
    if (discoverItem != null) {
      final requestScope = RequestMenuScope.of(context);
      if (requestScope != null) {
        final seerr = _tryRead<SeerrProvider>(context);
        listedRequest = (requestScope.serverWide ? seerr?.serverRequests : seerr?.myRequests)?.firstWhereOrNull(
          (r) => r.media.tmdbId == discoverItem.tmdbId && r.media.mediaType == discoverItem.mediaType,
        );
        ownRequest = requestScope.serverWide ? null : listedRequest;
      }
      if (WatchStateService.instance.hasDiscoverDestination(multiServerProvider)) {
        final knownWatched = _tryRead<DiscoverWatchedCache>(
          context,
        )?.isWatched(discoverItem.tmdbId, isShow: discoverItem.mediaType == DiscoverMediaKind.tv);
        menuActions.add(
          knownWatched == true
              ? _MenuAction(
                  value: 'discover_unwatch',
                  icon: Symbols.remove_done_rounded,
                  label: t.mediaMenu.markAsUnwatched,
                )
              : _MenuAction(
                  value: 'discover_watch',
                  icon: Symbols.check_circle_outline_rounded,
                  label: t.mediaMenu.markAsWatched,
                ),
        );
      }
      if (TrackerRegistry.all.any((t) => t is TrackerBase && t is RateableTracker && t.canRate) ||
          canFindLibraryMatches(multiServerProvider)) {
        menuActions.add(_MenuAction(value: 'discover_rate', icon: Symbols.star_rounded, label: t.mediaMenu.rate));
      }
      // Feature 46: hide the title from every Discovery row (local list,
      // plus a scrob drop when the profile has scrob). Where a turned-down
      // title still shows (Search, a cast member's View All) the same slot
      // offers the way back — the only Undo TV gets.
      final watchedCache = _tryRead<DiscoverWatchedCache>(context);
      // BACKLOG-AA28: a profile with "Not interested" hidden everywhere can
      // still turn titles down, but bringing one back is the admin's job.
      final isShow = discoverItem.mediaType == DiscoverMediaKind.tv;
      final turnedDown = watchedCache?.isNotInterested(discoverItem.tmdbId, isShow: isShow) ?? false;
      if (watchedCache != null && !(turnedDown && watchedCache.notInterestedLocked)) {
        menuActions.add(
          turnedDown
              ? _MenuAction(
                  value: 'discover_interested_again',
                  icon: Symbols.visibility_rounded,
                  label: t.mediaMenu.interestedAgain,
                )
              : _MenuAction(
                  value: 'discover_not_interested',
                  icon: Symbols.visibility_off_rounded,
                  label: t.mediaMenu.notInterested,
                ),
        );
      }
      // Refresh and Cancel: the person's own request, or anyone's for an administrator or someone
      // the plugin lists as a request manager (the plugin checks too).
      final mayManageOthers = mayManageOthersRequests(context);
      final mayManage = listedRequest != null && (ownRequest != null || mayManageOthers);
      if (mayManage) {
        menuActions.add(
          _MenuAction(value: 'refresh_request', icon: Symbols.refresh_rounded, label: t.seerr.refreshRequest),
        );
      }
      if (mayManage) {
        menuActions.add(
          _MenuAction(
            value: 'cancel_request',
            icon: Symbols.cancel_rounded,
            label: t.seerr.cancelRequest,
            destructive: true,
          ),
        );
      }
      if (menuActions.isEmpty) {
        _isContextMenuOpen = false;
        return;
      }
    } else if (isCollection || isPlaylist) {
      menuActions.add(_MenuAction(value: 'play', icon: Symbols.play_arrow_rounded, label: t.common.play));

      menuActions.add(_MenuAction(value: 'shuffle', icon: Symbols.shuffle_rounded, label: t.mediaMenu.shufflePlay));

      // Download + sync-rule management. Video playlists and any collection
      // qualify — collections can contain movies, episodes, and shows.
      final isVideoPlaylist = isPlaylist && playlist.playlistType == 'video';
      if (DownloadsAvailability.enabled && (isVideoPlaylist || isCollection)) {
        final hasRule = Provider.of<DownloadProvider>(context, listen: false).hasSyncRule(_itemSyncRuleKey(context));
        if (hasRule) {
          menuActions.add(
            _MenuAction(value: 'manage_sync', icon: Symbols.sync_rounded, label: t.downloads.manageSyncRule),
          );
          menuActions.add(
            _MenuAction(value: 'remove_sync', icon: Symbols.sync_disabled_rounded, label: t.downloads.removeSyncRule),
          );
        } else {
          menuActions.add(
            _MenuAction(
              value: isPlaylist ? 'download_playlist' : 'download_collection',
              icon: Symbols.download_rounded,
              label: t.downloads.downloadNow,
            ),
          );
        }
      }

      menuActions.add(
        _MenuAction(value: 'delete', icon: Symbols.delete_rounded, label: t.common.delete, destructive: true),
      );
    } else {
      if (hasActiveProgress) {
        menuActions.add(
          _MenuAction(value: 'play_from_beginning', icon: Symbols.replay_rounded, label: t.mediaMenu.playFromBeginning),
        );
      }

      // Trailer playback. The detail row may hide its trailer button on small
      // screens, so surface it here whenever the screen wires up onPlayTrailer.
      if (widget.onPlayTrailer != null) {
        menuActions.add(
          _MenuAction(value: 'play_trailer', icon: Symbols.theaters_rounded, label: t.tooltips.playTrailer),
        );
      }

      if (!mediaItem!.isWatched || isPartiallyWatched || hasActiveProgress) {
        menuActions.add(
          _MenuAction(value: 'watch', icon: Symbols.check_circle_outline_rounded, label: t.mediaMenu.markAsWatched),
        );
      }

      if (mediaItem.isWatched || isPartiallyWatched || hasActiveProgress) {
        menuActions.add(
          _MenuAction(
            value: 'unwatch',
            icon: Symbols.remove_circle_outline_rounded,
            label: t.mediaMenu.markAsUnwatched,
          ),
        );
      }

      if (widget.isInContinueWatching && canRemoveFromContinueWatching) {
        menuActions.add(
          _MenuAction(
            value: 'remove_from_continue_watching',
            icon: Symbols.close_rounded,
            label: t.mediaMenu.removeFromContinueWatching,
          ),
        );
      }

      final isVideoKind = mediaItem.isVideoContent;

      // Continue Watching: the title's own page first in the menu, named for what it opens (the show
      // at this episode, or the movie's details).
      if (widget.isInContinueWatching && isVideoKind) {
        menuActions.insert(
          0,
          mediaKind == MediaKind.episode
              ? _MenuAction(value: 'details', icon: Symbols.tv_rounded, label: t.mediaMenu.goToShow)
              : mediaKind == MediaKind.movie
              ? _MenuAction(value: 'details', icon: Symbols.movie_rounded, label: t.mediaMenu.goToMovie)
              : _MenuAction(value: 'details', icon: Symbols.info_rounded, label: t.mediaMenu.viewDetails),
        );
      }

      if (isVideoKind) {
        menuActions.add(_MenuAction(value: 'rate', icon: Symbols.star_rounded, label: t.mediaMenu.rate));
      }

      // Edit Metadata — admin-only and backend-capability gated.
      if (canEditMetadata) {
        menuActions.add(
          _MenuAction(value: 'edit_metadata', icon: Symbols.edit_rounded, label: t.metadataEdit.editMetadata),
        );
      }

      // Match / Unmatch — Plex-only (Jellyfin doesn't expose match agents).
      if (isPlex && isAdmin && (mediaKind == MediaKind.movie || mediaKind == MediaKind.show)) {
        final isUnmatched = _isUnmatched(mediaItem);
        menuActions.add(
          _MenuAction(
            value: 'match',
            icon: Symbols.search_rounded,
            label: isUnmatched ? t.matchScreen.match : t.matchScreen.fixMatch,
          ),
        );
        if (!isUnmatched) {
          menuActions.add(_MenuAction(value: 'unmatch', icon: Symbols.link_off_rounded, label: t.matchScreen.unmatch));
        }
      }

      // Remove from Collection (only when viewing items within a collection).
      // Plex-only — uses `removeFromCollection` API; Jellyfin's collection
      // membership API isn't wired here yet.
      if (isPlex && widget.collectionId != null) {
        menuActions.add(
          _MenuAction(
            value: 'remove_from_collection',
            icon: Symbols.delete_outline_rounded,
            label: t.collections.removeFromCollection,
          ),
        );
      }

      // Go to Series (for episodes and seasons) — hide if already on that series' detail screen
      final ancestorMediaDetail = context.findAncestorWidgetOfExactType<MediaDetailScreen>();
      final ancestorMeta = ancestorMediaDetail?.metadata;
      final ancestorSeriesKey = ancestorMeta != null && ancestorMeta.kind == MediaKind.season
          ? ancestorMeta.parentId
          : ancestorMeta?.id;
      // For episodes, the show key is grandparentId; for seasons, it's parentId
      final itemSeriesKey = mediaKind == MediaKind.episode ? mediaItem.grandparentId : mediaItem.parentId;
      if ((mediaKind == MediaKind.episode || mediaKind == MediaKind.season) &&
          itemSeriesKey != null &&
          !widget.isInContinueWatching &&
          ancestorSeriesKey != itemSeriesKey) {
        menuActions.add(_MenuAction(value: 'series', icon: Symbols.tv_rounded, label: t.mediaMenu.goToSeries));
      }

      if (mediaKind == MediaKind.show || mediaKind == MediaKind.season) {
        menuActions.add(
          _MenuAction(value: 'shuffle_play', icon: Symbols.shuffle_rounded, label: t.mediaMenu.shufflePlay),
        );
      }

      // Play Version (for episodes and movies). Hidden when there's
      // nothing to choose: a single source on a backend that can't
      // transcode (Jellyfin v1, or Plex installs without a working
      // transcoder) would just bounce straight to playback with default
      // settings, which is what the regular Play action already does.
      // Both backends inline their version list in browse responses
      // (`Media[]` for Plex, `MediaSources` for Jellyfin), so the count
      // is known up front. Also hidden while the item's server is
      // unreachable: at most one version exists locally and plain Play
      // already targets it, so the picker would be a no-op detour
      // offering versions that can't play (issue #1440).
      final versionCount = (mediaItem.mediaVersions ?? const []).length;
      final hasVersionChoice = versionCount > 1;
      if ((mediaKind == MediaKind.episode || mediaKind == MediaKind.movie) &&
          (hasVersionChoice || canTranscode) &&
          itemServerOnline) {
        menuActions.add(
          _MenuAction(value: 'play_version', icon: Symbols.video_file_rounded, label: t.mediaMenu.playVersion),
        );
      }

      // File Info (for episodes and movies). Backend-neutral — both
      // PlexClient and JellyfinClient implement [getFileInfo], reading
      // codec/stream metadata from `Media`/`MediaSources` respectively.
      // Hidden when the item has no backend marker so we don't fan out
      // to an arbitrary client.
      if (itemBackend != null && (mediaKind == MediaKind.episode || mediaKind == MediaKind.movie)) {
        menuActions.add(_MenuAction(value: 'fileinfo', icon: Symbols.info_rounded, label: t.mediaMenu.fileInfo));
      }

      // Feature 42 / BACKLOG-AA20: replace a bad file with a different
      // release (plugin-gated, Jellyfin movies and episodes).
      if (itemServerOnline && canFixVersion(context, mediaItem)) {
        menuActions.add(_MenuAction(value: 'fix_version', icon: Symbols.build_rounded, label: t.mediaMenu.fixVersion));
      }

      if (PlatformDetector.supportsExternalPlayers() &&
          (mediaKind == MediaKind.episode || mediaKind == MediaKind.movie)) {
        menuActions.add(
          _MenuAction(
            value: 'play_external',
            icon: Symbols.open_in_new_rounded,
            label: t.externalPlayer.playInExternalPlayer,
          ),
        );
      }

      // Feature 57: send the title to a TV or desktop signed in as the same
      // account (phones only; never for offline items).
      if (canSendTo(context, mediaItem, online: itemServerOnline)) {
        menuActions.add(
          _MenuAction(value: 'send_to', icon: Symbols.cast_rounded, label: t.companionRemote.send.sendTo),
        );
      }

      // Download options (for episodes, movies, shows, and seasons).
      if (DownloadsAvailability.enabled &&
          (mediaKind == MediaKind.episode ||
              mediaKind == MediaKind.movie ||
              mediaKind == MediaKind.show ||
              mediaKind == MediaKind.season)) {
        final downloadProvider = Provider.of<DownloadProvider>(context, listen: false);
        final globalKey = mediaItem.globalKey;
        final hasSyncRule = downloadProvider.hasSyncRule(_itemSyncRuleKey(context));
        final hasAnyDownload = downloadProvider.getProgress(globalKey) != null;

        if (hasSyncRule) {
          menuActions.add(
            _MenuAction(value: 'manage_sync', icon: Symbols.sync_rounded, label: t.downloads.manageSyncRule),
          );
          menuActions.add(
            _MenuAction(value: 'remove_sync', icon: Symbols.sync_disabled_rounded, label: t.downloads.removeSyncRule),
          );
          if (hasAnyDownload) {
            menuActions.add(
              _MenuAction(
                value: 'delete_download',
                icon: Symbols.delete_rounded,
                label: t.downloads.deleteDownload,
                destructive: true,
              ),
            );
          }
        } else if (hasAnyDownload) {
          menuActions.add(
            _MenuAction(
              value: 'delete_download',
              icon: Symbols.delete_rounded,
              label: t.downloads.deleteDownload,
              destructive: true,
            ),
          );
        } else {
          menuActions.add(
            _MenuAction(value: 'download', icon: Symbols.download_rounded, label: t.downloads.downloadNow),
          );
        }
      }

      // Add to... (for episodes, movies, shows, and seasons). Plex-only —
      // uses `buildMetadataUri` + `addToPlaylist` / `addToCollection`. The
      // Jellyfin item-add API is different and not wired here yet.
      if (isPlex &&
          (mediaKind == MediaKind.episode ||
              mediaKind == MediaKind.movie ||
              mediaKind == MediaKind.show ||
              mediaKind == MediaKind.season)) {
        menuActions.add(_MenuAction(value: 'add_to', icon: Symbols.add_rounded, label: t.common.addTo));
      }

      // Delete media item (for episodes, movies, shows, and seasons) — admin
      // only. Backend-neutral: routed through `MediaServerClient.deleteMediaItem`,
      // which both Plex and Jellyfin implement (DELETE /library/metadata/{id}
      // and DELETE /Items/{id} respectively).
      if (isAdmin &&
          (mediaKind == MediaKind.episode ||
              mediaKind == MediaKind.movie ||
              mediaKind == MediaKind.show ||
              mediaKind == MediaKind.season)) {
        menuActions.add(
          _MenuAction(
            value: 'delete_media',
            icon: Symbols.delete_forever_rounded,
            label: t.mediaMenu.deleteFromServer,
            destructive: true,
          ),
        );
      }
    }

    String? selected;

    final openedFromKeyboard = _openedFromKeyboard;
    _openedFromKeyboard = false;

    // BACKLOG-AA40: a sheet on mobile, a centred panel on TV and desktop.
    selected = await showAppMenu<String>(
      context,
      title: _itemDisplayTitle(),
      entries: _menuEntries(menuActions),
      focusFirstItem: openedFromKeyboard,
    );

    try {
      if (!context.mounted) return;

      switch (selected) {
        case 'discover_watch':
        case 'discover_unwatch':
          // Not _executeAction: its refresh callback targets the stand-in's
          // id, which no server knows.
          final watched = selected == 'discover_watch';
          final result = await WatchActions.setDiscoverWatched(context, discoverItem!, watched: watched);
          if (context.mounted) showWatchStateResult(context, result, watched: watched);
          break;

        case 'discover_rate':
          final isShow = discoverItem!.mediaType == DiscoverMediaKind.tv;
          final match = await findLibraryMatch(multiServerProvider, discoverItem.tmdbId, isShow: isShow);
          if (!context.mounted) break;
          // No server item to resolve tracker ids from — trackers rate by
          // TMDB id; the library row uses the copy when there is one.
          await OverlaySheetController.showAdaptive(
            context,
            showDragHandle: true,
            builder: (context) => RatingBottomSheet(
              item: match?.$1 ?? mediaItem!,
              serverClient: match?.$2,
              trackerContext: TrackerRatingContext(
                ids: TrackerIds(external: ExternalIds(tmdb: discoverItem.tmdbId)),
                kind: isShow ? MediaKind.show : MediaKind.movie,
              ),
            ),
          );
          break;

        case 'discover_not_interested':
        case 'discover_interested_again':
          final watchedCache = context.read<DiscoverWatchedCache>();
          final isShow = discoverItem!.mediaType == DiscoverMediaKind.tv;
          final notInterested = selected == 'discover_not_interested';
          // Captured before the await: the card (and its context) usually
          // leaves the row as soon as the title is hidden.
          final messenger = ScaffoldMessenger.maybeOf(context);
          final scrobOk = await watchedCache.setNotInterested(
            discoverItem.tmdbId,
            isShow: isShow,
            notInterested: notInterested,
            title: discoverItem.title,
          );
          if (!notInterested || messenger == null) break;
          showUndoSnackBar(
            messenger,
            scrobOk ? t.discover.hiddenNotInterested : t.discover.notInterestedScrobFailed,
            undoLabel: t.common.undo,
            // BACKLOG-AA28: no Undo when the way back is the admin's.
            onUndo: watchedCache.notInterestedLocked
                ? null
                : () => unawaited(
                    watchedCache.setNotInterested(discoverItem.tmdbId, isShow: isShow, notInterested: false),
                  ),
          );
          break;

        case 'cancel_request':
          await showSeerrRequestCancelSheet(context, listedRequest!);
          break;

        case 'refresh_request':
          await showSeerrRequestRefresh(context, listedRequest!);
          break;

        case 'play_from_beginning':
          didNavigate = true;
          if (context.mounted) {
            await navigateToVideoPlayer(
              context,
              metadata: mediaItem!.copyWith(viewOffsetMs: 0),
              resolveWatchState: false,
            );
          }
          break;

        case 'play_trailer':
          didNavigate = true;
          widget.onPlayTrailer?.call();
          break;

        case 'watch':
        case 'unwatch':
          final watched = selected == 'watch';
          final item = mediaItem;
          if (item == null) break;
          final result = await WatchActions.setWatched(context, item, watched: watched);
          if (context.mounted) {
            showWatchStateResult(context, result, watched: watched);
            if (result.libraryChanged) _notifyRefresh(item.id);
          }
          break;

        case 'remove_from_continue_watching':
          // Remove from Continue Watching without affecting watch status or progress
          // This preserves the progression for partially watched items
          // and doesn't mark unwatched next episodes as watched
          try {
            await WatchActions.removeFromContinueWatching(context, mediaItem!);
            if (context.mounted) {
              showSuccessSnackBar(context, t.messages.removedFromContinueWatching);
              if (widget.onRemoveFromContinueWatching != null) {
                widget.onRemoveFromContinueWatching!();
              } else {
                _notifyRefresh(mediaItem.id);
              }
            }
          } catch (e) {
            if (context.mounted) {
              showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
            }
          }
          break;

        case 'details':
          didNavigate = true;
          if (context.mounted) {
            await navigateToMediaItemDetails(context, mediaItem!, onRefresh: _notifyRefresh);
          }
          break;

        case 'rate':
          if (context.mounted) {
            try {
              final client = _getMediaClientForItem();
              await _showRatingSheet(context, mediaItem!, client);
            } catch (e) {
              if (context.mounted) {
                showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
              }
            }
          }
          break;

        case 'edit_metadata':
          didNavigate = true;
          if (context.mounted) {
            final item = mediaItem!;
            // The editors always cover the navigation (Feature 76).
            await pushFullScreen(context, MaterialPageRoute(builder: (context) => MetadataEditScreen(metadata: item)));
            _notifyRefresh(item.id);
          }
          break;

        case 'match':
          didNavigate = true;
          if (context.mounted) {
            final item = mediaItem!;
            await pushFullScreen(context, MaterialPageRoute(builder: (context) => PlexMatchScreen(metadata: item)));
            _notifyRefresh(item.id);
          }
          break;

        case 'unmatch':
          await _handleUnmatch(context, mediaItem!);
          break;

        case 'remove_from_collection':
          await _handleRemoveFromCollection(context, mediaItem!);
          break;

        case 'series':
          didNavigate = true;
          await _navigateToRelated(
            context,
            mediaItem!.kind == MediaKind.season ? mediaItem.parentId : mediaItem.grandparentId,
            (item) {
              final target = mediaDetailNavigationTargetFor(mediaItem, metadataOverride: item);
              return mediaDetailRoute(
                metadata: target.metadata,
                initialSeasonIndex: target.initialSeasonIndex,
                initialSeasonId: target.initialSeasonId,
                initialEpisodeId: target.initialEpisodeId,
              );
            },
            t.messages.errorLoadingSeries,
          );
          break;

        case 'play_version':
          didNavigate = await _handlePlayVersion(context);
          break;

        case 'fileinfo':
          await _showFileInfo(context);
          break;

        case 'fix_version':
          await runFixVersion(context, item: _mediaItem!, client: _getMediaClientForItem());
          break;

        case 'add_to':
          await _showAddToSubmenu(context);
          break;

        case 'shuffle_play':
          await _handleShufflePlayWithQueue(context);
          break;

        case 'play':
          await _handlePlay(context, isCollection, isPlaylist);
          break;

        case 'shuffle':
          await _handleShuffle(context, isCollection, isPlaylist);
          break;

        case 'delete':
          await _handleDelete(context, isCollection, isPlaylist);
          break;

        case 'play_external':
          await _handlePlayExternal(context);
          break;

        case 'send_to':
          final request = sendToRequestFor(_mediaItem!);
          if (request != null) await openSendTo(context, request);
          break;

        case 'download_playlist':
          await _handleDownloadPlaylist(context);
          break;

        case 'download_collection':
          await _handleDownloadCollection(context);
          break;

        case 'download':
          await _handleDownload(context);
          break;

        case 'delete_download':
          await _handleDeleteDownload(context);
          break;

        case 'manage_sync':
          await _handleManageSyncRule(context);
          break;

        case 'remove_sync':
          await _handleRemoveSyncRule(context);
          break;

        case 'delete_media':
          await _handleDeleteMediaItem(context, mediaKind);
          break;
      }
    } catch (e, st) {
      appLogger.e('Media context menu action failed', error: e, stackTrace: st);
      if (context.mounted) {
        showErrorSnackBar(context, t.messages.errorLoading(error: e.toString()));
      }
    } finally {
      _isContextMenuOpen = false;

      // Restore focus to the previously focused item after the menu closes,
      // but only if no navigation occurred and the focus node is still valid
      if (!didNavigate && previousFocus != null && previousFocus.canRequestFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (previousFocus.canRequestFocus) {
            previousFocus.requestFocus();
          }
        });
      }
    }
  }

  /// Fire-and-forget: if a sync rule exists for the target list, run it now so
  /// newly-added items download immediately instead of waiting for the next
  /// cooldown-gated general pass. Fails silently — errors are logged only.
  static void _triggerEagerSyncIfRuleExists(BuildContext context, ServerId serverId, String listId) {
    try {
      final downloadProvider = Provider.of<DownloadProvider>(context, listen: false);
      final client = Provider.of<MultiServerProvider>(context, listen: false).getClientForServer(serverId);
      final globalKey = client == null
          ? buildGlobalKey(ServerId(serverId), listId)
          : downloadProvider.syncRuleKeyForClient(client, listId, serverId: serverId);
      if (!downloadProvider.hasSyncRule(globalKey)) return;
      final serverManager = Provider.of<MultiServerProvider>(context, listen: false).serverManager;
      unawaited(
        downloadProvider.executeSyncRuleFor(globalKey, serverManager).catchError((e) {
          appLogger.w('Eager sync-rule run failed for $globalKey: $e');
          return null;
        }),
      );
    } catch (e) {
      appLogger.w('Failed to schedule eager sync-rule run: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // GestureDetector wrapping removed — gesture callbacks are now on InkWell
    // directly in the card widgets, saving 1 element level. The context menu
    // is still accessible programmatically via showContextMenu().
    return widget.child;
  }

  /// setState for the part files: it is protected on State, so they call
  /// this instead (the same as the video player's parts).
  void _setMenuState(VoidCallback fn) => setState(fn);
}

/// Marks a subtree whose Discovery items may offer Cancel Request in their
/// long-press menu — My Requests only (Feature 40); every other Discovery
/// grid offers just Mark as Watched and Rate.
class RequestMenuScope extends InheritedWidget {
  /// [server]: Server Requests (anyone's request, refresh only) rather than My Requests.
  const RequestMenuScope({super.key, required super.child, this.serverWide = false});

  final bool serverWide;

  /// Whether the list offers Cancel request at all (the menu still checks the person may).
  static bool allowsCancelRequest(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RequestMenuScope>() != null;

  /// A request list that offers Refresh request: null outside My/Server Requests.
  static RequestMenuScope? of(BuildContext context) => context.getInheritedWidgetOfExactType<RequestMenuScope>();

  @override
  bool updateShouldNotify(RequestMenuScope oldWidget) => false;
}
