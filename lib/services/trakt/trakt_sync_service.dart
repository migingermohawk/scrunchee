import 'dart:async';
import '../../media/ids.dart';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../models/trakt/trakt_ids.dart';
import '../../utils/app_logger.dart';
import '../../media/episode_collection.dart';
import '../../utils/watch_state_notifier.dart';
import '../multi_server_manager.dart';
import '../settings_service.dart';
import '../trackers/tracker_constants.dart';
import '../trackers/tracker_id_resolver.dart';
import '../trackers/tracker_session.dart';
import '../trackers/tracker_settings.dart';
import '../../models/trackers/tracker_context.dart';
import 'trakt_client.dart';
import 'trakt_constants.dart';
import 'trakt_sync_queue.dart';

/// One-way push of watched/unwatched state from Scrunchee to Trakt.
///
/// Two entry points, one retry queue:
/// - [pushResolved] — manual marks fanned out by `WatchStateService` through
///   `TraktTracker` (library and Discovery items alike).
/// - A `WatchStateNotifier` listener for every *other* library watched
///   change (playback crossing the threshold, offline-queued marks, server
///   sync). Events `WatchStateService` already fanned out carry
///   `trackersDispatched` and are skipped here, so a manual mark reaches
///   Trakt exactly once.
///
/// Both are gated on Trakt's watch-state scope (`TrackerSettings`); the
/// listener only ever sees library items. Failures are queued via
/// `TraktSyncQueue` and drained on app foreground, network restore, and at
/// startup.
class TraktSyncService {
  /// Inter-request delay during queue drain to stay under Trakt's
  /// 1000 req / 5 min rate limit.
  static const Duration _queueRequestSpacing = Duration(milliseconds: 50);

  static TraktSyncService? _instance;
  static TraktSyncService get instance => _instance ??= TraktSyncService._();

  TraktSyncService._();

  bool _isInitialized = false;
  String _activeUserUuid = '';

  TraktClient? _client;
  MultiServerManager? _serverManager;
  StreamSubscription<WatchStateEvent>? _subscription;
  final TraktSyncQueue _queue = TraktSyncQueue();

  /// One resolver per server, kept alive across events so the per-item
  /// external-id cache survives a binge-watch session. Backend-neutral —
  /// Plex resolves via `?includeGuids=1`, Jellyfin reads inline `ProviderIds`.
  final Map<String, TrackerIdResolver> _resolvers = {};

  /// Fallback buffers for items that failed to persist to the on-disk queue
  /// (e.g. SharedPreferences write threw). Keyed by profile so a profile switch
  /// cannot replay one user's failed writes through another user's Trakt client.
  /// Bounded per profile to keep memory pressure finite; oldest items drop first.
  static const int _maxInMemoryFallback = 100;
  final Map<String, Queue<TraktSyncQueueItem>> _inMemoryFallbackByUser = {};

  bool _isFlushing = false;
  bool _flushRequested = false;

  Future<void> initialize({required MultiServerManager serverManager}) async {
    if (_isInitialized) return;
    _isInitialized = true;
    _serverManager = serverManager;

    _subscription = WatchStateNotifier().stream.listen(
      _onWatchStateEvent,
      onError: (Object e, StackTrace st) =>
          appLogger.w('Trakt sync: watch event handler error', error: e, stackTrace: st),
    );
  }

  /// Switch to a different account. Drops cached resolvers (their backing
  /// clients are tied to the previous user's tokens) and rebinds the queue.
  void rebindToProfile(
    String userUuid,
    TrackerSession? session, {
    required void Function() onSessionInvalidated,
    void Function(TrackerSession session)? onSessionUpdated,
  }) {
    _client?.dispose();
    _client = session != null
        ? TraktClient(session, onSessionInvalidated: onSessionInvalidated, onSessionUpdated: onSessionUpdated)
        : null;
    _activeUserUuid = userUuid;
    _resolvers.clear();
    if (_client != null) unawaited(flushQueue());
  }

  void updateSession(TrackerSession session) {
    _client?.updateSession(session);
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    _client?.dispose();
    _client = null;
    _resolvers.clear();
  }

  /// Signed in for the active profile.
  bool get hasClient => _client != null;

  /// The signed-in client, for other Trakt write actions made through
  /// `TraktTracker` (comments). Don't dispose it.
  TraktClient? get client => _client;

  bool get _canPushLibraryEvents =>
      _client != null && TrackerSettings.watchScope(TrackerService.trakt).covers(WatchOrigin.library);

  TrackerIdResolver? _resolverFor(ServerId serverId) {
    final cached = _resolvers[serverId];
    if (cached != null) return cached;

    // Backend-neutral: TrackerIdResolver pulls external IDs through
    // MediaServerClient.fetchExternalIds — Plex hits `?includeGuids=1`,
    // Jellyfin reads the inline `ProviderIds` map.
    final mediaClient = _clientFor(serverId);
    if (mediaClient == null) return null;

    final resolver = TrackerIdResolver(mediaClient);
    _resolvers[serverId] = resolver;
    return resolver;
  }

  MediaServerClient? _clientFor(ServerId serverId) => _serverManager?.getClient(serverId);

  Future<void> _onWatchStateEvent(WatchStateEvent event) async {
    if (event.trackersDispatched || !_canPushLibraryEvents) return;
    if (event.changeType != WatchStateChangeType.watched && event.changeType != WatchStateChangeType.unwatched) return;

    if (!_isLibraryAllowed(event.librarySectionGlobalKey)) {
      appLogger.d('Trakt sync: library filtered out for ${event.itemId}');
      return;
    }

    final op = event.changeType == WatchStateChangeType.watched ? TraktSyncOp.add : TraktSyncOp.remove;
    final watchedAtIso = DateTime.now().toUtc().toIso8601String();

    switch (event.mediaType) {
      case 'movie':
        await _push(
          op: op,
          ratingKey: event.itemId,
          serverId: ServerId(event.serverId),
          libraryGlobalKey: event.librarySectionGlobalKey,
          kind: TraktMediaKind.movie,
          watchedAtIso: watchedAtIso,
        );
      case 'episode':
        await _push(
          op: op,
          ratingKey: event.itemId,
          serverId: ServerId(event.serverId),
          libraryGlobalKey: event.librarySectionGlobalKey,
          kind: TraktMediaKind.episode,
          watchedAtIso: watchedAtIso,
        );
      case 'show' || 'season':
        await _pushPlayableDescendants(op: op, event: event, watchedAtIso: watchedAtIso);
    }
  }

  Future<void> _pushPlayableDescendants({
    required TraktSyncOp op,
    required WatchStateEvent event,
    required String watchedAtIso,
  }) async {
    final mediaClient = _clientFor(ServerId(event.serverId));
    if (mediaClient == null) {
      appLogger.d('Trakt sync: no client registered for server ${event.serverId}, skipping ${event.mediaType}');
      return;
    }

    final fallback = MediaItem(
      id: event.itemId,
      backend: mediaClient.backend,
      kind: MediaKind.fromString(event.mediaType),
      serverId: event.serverId,
      serverName: mediaClient.serverName,
      libraryId: event.librarySectionID,
      parentId: event.mediaType == 'season' && event.parentChain.isNotEmpty ? event.parentChain.first : null,
    );
    final episodes = <MediaItem>[];
    if (fallback.kind == MediaKind.show) {
      await collectEpisodesForShow(mediaClient, event.itemId, unwatchedOnly: false, out: episodes, fallback: fallback);
    } else {
      await collectEpisodesForSeason(
        mediaClient,
        event.itemId,
        unwatchedOnly: false,
        out: episodes,
        fallback: fallback,
      );
    }

    for (final episode in episodes) {
      if (episode.kind != MediaKind.episode) continue;
      await _push(
        op: op,
        ratingKey: episode.id,
        serverId: ServerId(event.serverId),
        libraryGlobalKey: episode.libraryGlobalKey ?? event.librarySectionGlobalKey,
        kind: TraktMediaKind.episode,
        watchedAtIso: watchedAtIso,
        episodeMeta: episode,
      );
    }
  }

  Future<void> _push({
    required TraktSyncOp op,
    required String ratingKey,
    required ServerId serverId,
    required String? libraryGlobalKey,
    required TraktMediaKind kind,
    required String watchedAtIso,
    MediaItem? episodeMeta,
  }) async {
    final resolver = _resolverFor(ServerId(serverId));
    if (resolver == null) {
      appLogger.d('Trakt sync: no client registered for server $serverId, skipping');
      return;
    }

    TrackerIds? resolved;
    int? season;
    int? number;

    if (kind == TraktMediaKind.movie) {
      resolved = await resolver.resolveForMovie(ratingKey);
    } else {
      // Episode — need show IDs + season/episode index. The WatchStateEvent
      // doesn't carry the index, so fetch episode metadata via the neutral
      // MediaServerClient surface (Plex `/library/metadata`, Jellyfin
      // `/Users/{id}/Items/{id}`).
      final mediaClient = _clientFor(ServerId(serverId));
      if (mediaClient == null) return;
      final metadata = episodeMeta ?? await mediaClient.fetchItem(ratingKey);
      if (metadata == null) return;
      season = metadata.parentIndex;
      number = metadata.index;
      if (season == null || number == null) return;
      resolved = await resolver.resolveShowForEpisode(metadata);
    }

    if (resolved == null) {
      appLogger.d('Trakt sync: no IDs for ${kind.name} $ratingKey, dropping');
      return;
    }

    final ids = TraktIds.fromExternal(resolved.external);

    final item = TraktSyncQueueItem(
      op: op,
      ratingKey: ratingKey,
      serverId: serverId,
      libraryGlobalKey: libraryGlobalKey,
      kind: kind,
      ids: ids,
      season: season,
      number: number,
      watchedAtIso: watchedAtIso,
    );

    await _trySendOrQueue(item);
  }

  /// Sends one already-resolved mark (from `TraktTracker`), queuing it for
  /// retry on failure. Returns true when it reached Trakt now, false when it
  /// was queued.
  Future<bool> pushResolved({
    required TraktSyncOp op,
    required TraktMediaKind kind,
    required TraktIds ids,
    int? season,
    int? number,
    String? ratingKey,
    String? libraryGlobalKey,
  }) {
    final item = TraktSyncQueueItem(
      op: op,
      ratingKey: ratingKey ?? 'tmdb:${ids.tmdb}',
      serverId: '',
      libraryGlobalKey: libraryGlobalKey,
      kind: kind,
      ids: ids,
      season: season,
      number: number,
      watchedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    return _trySendOrQueue(item);
  }

  Future<bool> _trySendOrQueue(TraktSyncQueueItem item) async {
    final userUuid = _activeUserUuid;
    final client = _client;
    if (client == null) {
      await _persistOrBuffer(userUuid, item);
      return false;
    }
    try {
      await _dispatch(client, item);
      appLogger.d('Trakt sync: ${item.op.name} ${item.ratingKey} → ok');
      return true;
    } catch (e) {
      appLogger.d('Trakt sync: ${item.op.name} ${item.ratingKey} failed, queuing', error: e);
      await _persistOrBuffer(userUuid, item);
      return false;
    }
  }

  /// Persist an item to the on-disk queue; fall back to a bounded in-memory
  /// buffer if the disk write throws (e.g. disk full, SAF permission revoked).
  /// Retried at the start of the next `flushQueue` run.
  Future<void> _persistOrBuffer(String userUuid, TraktSyncQueueItem item) async {
    try {
      await _queue.add(userUuid, item);
    } catch (e, st) {
      appLogger.e(
        'Trakt sync: queue persist failed for ${item.op.name} ${item.ratingKey}, buffering in memory',
        error: e,
        stackTrace: st,
      );
      final fallback = _inMemoryFallbackByUser.putIfAbsent(userUuid, Queue<TraktSyncQueueItem>.new);
      if (fallback.length >= _maxInMemoryFallback) {
        final dropped = fallback.removeFirst();
        appLogger.w('Trakt sync: in-memory fallback full, dropping ${dropped.op.name} ${dropped.ratingKey}');
      }
      fallback.addLast(item);
    }
  }

  Future<void> _dispatch(TraktClient client, TraktSyncQueueItem item) {
    return switch (item.op) {
      TraktSyncOp.add => client.addHistoryBody(historyBodyFor(item, watchedAt: item.watchedAtIso)),
      TraktSyncOp.remove => client.removeHistoryBody(historyBodyFor(item)),
    };
  }

  /// Drain the persisted queue. Called on init, on app foreground, and when
  /// `OfflineModeProvider.isOffline` flips false.
  Future<void> flushQueue() async {
    if (_isFlushing) {
      _flushRequested = true;
      return;
    }
    final client = _client;
    if (client == null) return;
    final userUuid = _activeUserUuid;
    _isFlushing = true;
    try {
      await _recoverInMemoryFallback(userUuid);

      await _queue.drainWith(userUuid, (item) async {
        if (!_isLibraryAllowed(item.libraryGlobalKey)) {
          appLogger.d('Trakt sync: queued library filtered out for ${item.ratingKey}');
          return null;
        }
        if (item.attempts >= TraktSyncQueue.maxAttempts) {
          appLogger.w('Trakt sync: dropping ${item.op.name} ${item.ratingKey} after ${item.attempts} attempts');
          return null;
        }
        try {
          await _dispatch(client, item);
          appLogger.d('Trakt sync: drained ${item.op.name} ${item.ratingKey}');
          await Future<void>.delayed(_queueRequestSpacing);
          return null;
        } catch (e) {
          appLogger.d('Trakt sync: drain failed for ${item.ratingKey}, will retry', error: e);
          await Future<void>.delayed(_queueRequestSpacing);
          return item.incrementAttempts();
        }
      });
    } finally {
      _isFlushing = false;
      if (_flushRequested) {
        _flushRequested = false;
        if (_client != null) unawaited(flushQueue());
      }
    }
  }

  /// Try to move items buffered in memory (because prior disk writes failed)
  /// back onto the persistent queue. Best-effort; items that still can't be
  /// persisted stay in the buffer for the next flush.
  Future<void> _recoverInMemoryFallback(String userUuid) async {
    final fallback = _inMemoryFallbackByUser[userUuid];
    if (fallback == null || fallback.isEmpty) return;
    final snapshot = List<TraktSyncQueueItem>.from(fallback);
    fallback.clear();
    if (fallback.isEmpty) _inMemoryFallbackByUser.remove(userUuid);
    for (final item in snapshot) {
      await _persistOrBuffer(userUuid, item);
    }
  }

  bool _isLibraryAllowed(String? libraryGlobalKey) {
    return SettingsService.instanceOrNull?.isLibraryAllowedForTracker(TrackerService.trakt, libraryGlobalKey) ?? true;
  }

  /// `/sync/history` (add or remove) body for one queued mark. A bare show
  /// id marks every aired episode; a season entry with no episodes marks the
  /// whole season.
  @visibleForTesting
  static Map<String, dynamic> historyBodyFor(TraktSyncQueueItem item, {String? watchedAt}) {
    final ids = item.ids.toJson();
    return switch (item.kind) {
      TraktMediaKind.movie => {
        'movies': [
          {'watched_at': ?watchedAt, 'ids': ids},
        ],
      },
      TraktMediaKind.show => {
        'shows': [
          {'watched_at': ?watchedAt, 'ids': ids},
        ],
      },
      TraktMediaKind.season => {
        'shows': [
          {
            'ids': ids,
            'seasons': [
              {'watched_at': ?watchedAt, 'number': item.season},
            ],
          },
        ],
      },
      TraktMediaKind.episode => {
        'shows': [
          {
            'ids': ids,
            'seasons': [
              {
                'number': item.season,
                'episodes': [
                  {'watched_at': ?watchedAt, 'number': item.number},
                ],
              },
            ],
          },
        ],
      },
    };
  }
}
