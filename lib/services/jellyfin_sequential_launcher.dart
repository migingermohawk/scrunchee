import 'dart:async';
import 'dart:math';
import '../media/ids.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_server_client.dart';
import '../media/paged_media_list_state.dart';
import '../media/play_queue.dart';
import '../providers/multi_server_provider.dart';
import '../providers/playback_state_provider.dart';
import '../utils/snackbar_helper.dart';
import 'jellyfin_client.dart';
import 'local_queue_page_loader.dart';
import 'media_list_playback_launcher.dart';
import 'playlist_items_loader.dart';

/// Backend-neutral launcher for Jellyfin collections, playlists, and folders.
///
/// Jellyfin has no server-side queue resource — the client fetches
/// children (collection) or playlist items, applies shuffle locally,
/// and hands the flat list to [PlaybackStateProvider] via
/// [PlaybackStateProvider.setPlaybackFromLocalQueue] which the player
/// already consumes (mirrors the path
/// [EpisodeNavigationService] uses for episode windows).
class JellyfinSequentialLauncher extends MediaListPlaybackLauncher {
  final BuildContext context;

  /// Hook for tests — bypasses [Provider.of] so callers can inject a
  /// fake [MediaServerClient]. Production callers leave this null and
  /// the launcher resolves the client through [MultiServerProvider].
  final MediaServerClient? clientForTesting;

  /// Hook for tests — bypasses [Provider.of] so callers can inject a
  /// fake [PlaybackStateProvider]. Production callers leave this null.
  final PlaybackStateProvider? playbackStateForTesting;

  /// Hook for tests — replaces the real player navigation so the unit
  /// test doesn't need a Navigator/route stack.
  final Future<void> Function(MediaItem item)? navigateForTesting;

  JellyfinSequentialLauncher({
    required this.context,
    this.clientForTesting,
    this.playbackStateForTesting,
    this.navigateForTesting,
  });

  @override
  Future<PlayQueueResult> launchFromCollectionOrPlaylist({
    required Object item,
    required bool shuffle,
    MediaItem? startItem,
    bool showLoadingIndicator = true,
  }) async {
    final facts = MediaListPlaybackLauncher.classifyItem(item);
    if (facts == null) {
      return PlayQueueError(Exception('Item must be a collection or playlist'));
    }
    final serverId = facts.serverId;
    if (serverId == null) {
      return PlayQueueError(Exception('Item is missing serverId'));
    }

    return executeWithLoading(
      context: context,
      showLoading: showLoadingIndicator,
      actionLabel: shuffle ? t.common.shuffle : t.common.play,
      execute: (dismissLoading) async {
        final client = clientForTesting ?? _resolveClient(ServerId(serverId));
        if (client == null) {
          await dismissLoading();
          if (context.mounted) {
            showErrorSnackBar(context, t.errors.noClientAvailable);
          }
          return PlayQueueError(Exception('No client for server $serverId'));
        }

        // Playlists go through the dedicated `/Playlists/{id}/Items` endpoint
        // so playlist-defined order is preserved; collections fall back to
        // recursive descendant expansion (which skips unplayable Series
        // containers and surfaces Movies + Episodes flat).
        if (shuffle) {
          // Shuffle needs the complete list to fairly pick a random start —
          // stays fully blocking (BACKLOG-B1 decision), no fast-start here.
          List<MediaItem> items;
          if (facts.isPlaylist) {
            items = await fetchAllPlaylistItems(client, facts.id);
          } else {
            items = await client.fetchPlayableDescendants(facts.id);
          }
          if (items.isEmpty) return const PlayQueueEmpty();
          items = List.of(items)..shuffle(Random());

          await dismissLoading();
          if (!context.mounted && navigateForTesting == null) {
            return const PlayQueueError('Context not mounted');
          }
          final playbackState = playbackStateForTesting ?? context.read<PlaybackStateProvider>();
          return launchLocalQueuePlayback(
            context: context,
            playbackState: playbackState,
            queue: LocalPlayQueue(
              id: 'jellyfin:${facts.id}',
              items: items,
              currentIndex: 0,
              shuffled: true,
              backendId: client.backend.id,
            ),
            contextKey: facts.id,
            navigateForTesting: navigateForTesting,
          );
        }

        // Non-shuffle: page 0 first, keep filling in the background
        // (BACKLOG-B1) so Play doesn't block on the entire collection/
        // playlist for large lists. When startItem is given, loadFirst keeps
        // paging until it's found (or the list is exhausted) before we
        // unblock, same as today's "search the full list, fall back to
        // index 0" semantics, just resolved against true exhaustion.
        final loader = LocalQueuePageLoader(
          pageSize: playlistItemsPageSize, // matches fetchAllPlaylistItems'/Jellyfin's own internal page size
          fetchPage: facts.isPlaylist
              ? (start, size, abort) => client.fetchPlaylistPage(facts.id, start: start, size: size, abort: abort)
              : (start, size, abort) =>
                    client.fetchPlayableDescendantsPage(facts.id, start: start, size: size, abort: abort),
        );
        final first = await loader.loadFirst(startItem: startItem);
        if (first.itemsFetchedSoFar.isEmpty) return const PlayQueueEmpty();

        await dismissLoading();
        if (!context.mounted && navigateForTesting == null) {
          return const PlayQueueError('Context not mounted');
        }

        final playbackState = playbackStateForTesting ?? context.read<PlaybackStateProvider>();
        final stillLoading = first.totalCount > first.itemsFetchedSoFar.length;
        final result = await launchLocalQueuePlayback(
          context: context,
          playbackState: playbackState,
          queue: LocalPlayQueue(
            id: 'jellyfin:${facts.id}',
            items: first.itemsFetchedSoFar,
            currentIndex: first.startIndex,
            shuffled: false,
            backendId: client.backend.id,
          ),
          contextKey: facts.id,
          totalCount: first.totalCount,
          stillLoading: stillLoading,
          navigateForTesting: navigateForTesting,
        );

        if (stillLoading) {
          unawaited(
            loader.continueInBackground(
              initial: const PagedMediaListState<MediaItem>().completeInitialLoad(
                first.itemsFetchedSoFar,
                first.totalCount,
              ),
              onPage: (newItems, total) {
                playbackState.appendToLocalQueue(newItems, expectedContextKey: facts.id, totalCount: total);
              },
              onDone: () {
                playbackState.appendToLocalQueue(
                  const [],
                  expectedContextKey: facts.id,
                  totalCount: playbackState.queueTotalCount,
                  done: true,
                );
              },
            ),
          );
        }

        return result;
      },
    );
  }

  /// Launch playback from a Jellyfin folder row. Jellyfin has no server-side
  /// queue resource, so folders use the same local queue path as collections.
  /// The client query is video-only; music-only folders return [PlayQueueEmpty].
  Future<PlayQueueResult> launchFromFolder({
    required MediaItem folder,
    required bool shuffle,
    bool showLoadingIndicator = true,
  }) async {
    final serverId = folder.serverId;
    if (serverId == null) {
      return PlayQueueError(Exception('Item is missing serverId'));
    }

    return executeWithLoading(
      context: context,
      showLoading: showLoadingIndicator,
      actionLabel: shuffle ? t.common.shuffle : t.common.play,
      execute: (dismissLoading) async {
        final client = clientForTesting ?? _resolveClient(ServerId(serverId));
        if (client == null) {
          await dismissLoading();
          if (context.mounted) {
            showErrorSnackBar(context, t.errors.noClientAvailable);
          }
          return PlayQueueError(Exception('No client for server $serverId'));
        }

        List<MediaItem> transformPage(List<MediaItem> raw) => raw.where((item) => item.kind.isVideo).map((item) {
          return item.copyWith(
            serverId: item.serverId ?? serverId,
            serverName: item.serverName ?? folder.serverName,
            libraryId: item.libraryId ?? folder.libraryId,
            libraryTitle: item.libraryTitle ?? folder.libraryTitle,
          );
        }).toList();

        if (shuffle) {
          // Stays fully blocking (BACKLOG-B1 decision) — needs the complete
          // list to fairly pick a random order.
          final fetched = client is JellyfinClient
              ? await client.fetchPlayableFolderDescendants(folder.id)
              : await client.fetchPlayableDescendants(folder.id);
          var items = transformPage(fetched);
          if (items.isEmpty) return const PlayQueueEmpty();
          items = List.of(items)..shuffle(Random());

          await dismissLoading();
          if (!context.mounted && navigateForTesting == null) {
            return const PlayQueueError('Context not mounted');
          }
          final playbackState = playbackStateForTesting ?? context.read<PlaybackStateProvider>();
          return launchLocalQueuePlayback(
            context: context,
            playbackState: playbackState,
            queue: LocalPlayQueue(
              id: 'jellyfin:folder:${folder.id}',
              items: items,
              currentIndex: 0,
              shuffled: true,
              backendId: client.backend.id,
            ),
            contextKey: folder.id,
            navigateForTesting: navigateForTesting,
          );
        }

        // Non-shuffle: page 0 first, keep filling in the background
        // (BACKLOG-B1). The video-only filter + serverId/library backfill is
        // applied to each page's items at the point they leave the loader,
        // not inside fetchPage, so the loader's own offset bookkeeping stays
        // based on the server's raw (pre-filter) sequence — some items in a
        // page being filtered out must not shift where the next page starts.
        // The reported totalCount is therefore the raw (pre-filter) server
        // total, which can slightly overcount the true queued item count in
        // folders mixing video with other kinds — acceptable for a progress
        // indicator, and matches the imprecision the previous full-fetch code
        // already had (just applied once instead of incrementally).
        final loader = LocalQueuePageLoader(
          pageSize: playlistItemsPageSize, // matches Jellyfin's own internal page size for this class of request
          fetchPage: client is JellyfinClient
              ? (start, size, abort) =>
                    client.fetchPlayableFolderDescendantsPage(folder.id, start: start, size: size, abort: abort)
              : (start, size, abort) =>
                    client.fetchPlayableDescendantsPage(folder.id, start: start, size: size, abort: abort),
        );
        final first = await loader.loadFirst();
        final firstItems = transformPage(first.itemsFetchedSoFar);
        if (firstItems.isEmpty) return const PlayQueueEmpty();

        await dismissLoading();
        if (!context.mounted && navigateForTesting == null) {
          return const PlayQueueError('Context not mounted');
        }

        final playbackState = playbackStateForTesting ?? context.read<PlaybackStateProvider>();
        final stillLoading = first.totalCount > first.itemsFetchedSoFar.length;
        final result = await launchLocalQueuePlayback(
          context: context,
          playbackState: playbackState,
          queue: LocalPlayQueue(
            id: 'jellyfin:folder:${folder.id}',
            items: firstItems,
            currentIndex: 0,
            shuffled: false,
            backendId: client.backend.id,
          ),
          contextKey: folder.id,
          totalCount: first.totalCount,
          stillLoading: stillLoading,
          navigateForTesting: navigateForTesting,
        );

        if (stillLoading) {
          unawaited(
            loader.continueInBackground(
              initial: const PagedMediaListState<MediaItem>().completeInitialLoad(
                first.itemsFetchedSoFar,
                first.totalCount,
              ),
              onPage: (newItems, total) {
                final filtered = transformPage(newItems);
                if (filtered.isNotEmpty) {
                  playbackState.appendToLocalQueue(filtered, expectedContextKey: folder.id, totalCount: total);
                }
              },
              onDone: () {
                playbackState.appendToLocalQueue(
                  const [],
                  expectedContextKey: folder.id,
                  totalCount: playbackState.queueTotalCount,
                  done: true,
                );
              },
            ),
          );
        }

        return result;
      },
    );
  }

  @override
  Future<PlayQueueResult> launchShuffledShow({required MediaItem metadata, bool showLoadingIndicator = true}) async {
    final kind = metadata.kind;
    if (kind != MediaKind.show && kind != MediaKind.season) {
      return PlayQueueError(Exception('Shuffle play only works for shows and seasons'));
    }
    final serverId = metadata.serverId;
    if (serverId == null) {
      return PlayQueueError(Exception('Item is missing serverId'));
    }
    final String seriesId;
    if (kind == MediaKind.show) {
      seriesId = metadata.id;
    } else {
      final parent = metadata.parentId;
      if (parent == null) {
        return PlayQueueError(Exception('Season is missing parentId'));
      }
      seriesId = parent;
    }

    return executeWithLoading(
      context: context,
      showLoading: showLoadingIndicator,
      actionLabel: t.common.shuffle,
      execute: (dismissLoading) async {
        final client = clientForTesting ?? _resolveClient(ServerId(serverId));
        if (client == null) {
          await dismissLoading();
          if (context.mounted) {
            showErrorSnackBar(context, t.errors.noClientAvailable);
          }
          return PlayQueueError(Exception('No client for server $serverId'));
        }

        final raw = await client.fetchClientSideEpisodeQueue(seriesId);
        if (raw == null || raw.isEmpty) return const PlayQueueEmpty();

        final shuffled = List.of(raw)..shuffle(Random());
        final items = shuffled
            .map((e) => e.copyWith(serverId: serverId, serverName: metadata.serverName ?? e.serverName))
            .toList();

        await dismissLoading();
        if (!context.mounted && navigateForTesting == null) {
          return const PlayQueueError('Context not mounted');
        }

        final playbackState = playbackStateForTesting ?? context.read<PlaybackStateProvider>();
        return launchLocalQueuePlayback(
          context: context,
          playbackState: playbackState,
          queue: LocalPlayQueue(
            id: 'jellyfin:$seriesId',
            items: items,
            currentIndex: 0,
            shuffled: true,
            backendId: client.backend.id,
          ),
          contextKey: seriesId,
          navigateForTesting: navigateForTesting,
        );
      },
    );
  }

  /// Resolve the [MediaServerClient] for [serverId] through
  /// [MultiServerProvider]. Returns null when the server isn't online or
  /// the provider isn't in scope.
  MediaServerClient? _resolveClient(ServerId serverId) {
    final provider = Provider.of<MultiServerProvider>(context, listen: false);
    return provider.serverManager.getClient(serverId);
  }
}
