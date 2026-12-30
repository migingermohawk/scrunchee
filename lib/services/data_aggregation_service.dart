import 'dart:async';
import '../media/ids.dart';

import '../media/media_hub.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_library.dart';
import '../media/media_server_client.dart';
import '../exceptions/media_server_exceptions.dart';
import '../utils/app_logger.dart';
import '../utils/external_ids.dart';
import '../utils/future_extensions.dart';
import '../utils/global_key_utils.dart';
import '../utils/search_relevance.dart';
import 'jellyfin_client.dart';
import 'multi_server_manager.dart';
import 'tagged_collection_filter.dart';
import 'tagged_collection_hub_builder.dart';
import 'row_item_limit.dart';

typedef OnDeckAggregationResult = ({
  List<MediaItem> items,
  Set<String> succeededServerIds,
  Set<String> cancelledServerIds,
});
typedef HubAggregationResult = ({List<MediaHub> hubs, Set<String> succeededServerIds, Set<String> cancelledServerIds});
typedef LibraryAggregationResult = ({
  List<MediaLibrary> libraries,
  Set<String> succeededServerIds,
  Set<String> cancelledServerIds,
});

/// Whether [error] is a client-side abort (client teardown mid-request)
/// rather than a genuine server failure. Aggregation reports these servers
/// in `cancelledServerIds` so callers can tell a *disrupted* pass — whose
/// results say nothing about actual content — from a settled failure.
bool _isCancellation(Object error) => error is MediaServerHttpException && error.isCancellation;

/// Cross-server aggregation: fans calls out to every online client and
/// merges the results. Single-server operations now go through the
/// [MediaServerClient] interface directly (resolved via
/// [ProviderExtensions.tryGetMediaClientForServer] etc.), so this service
/// only owns the genuinely multi-server flows: home/discover hubs, on-deck,
/// search, and the global library list.
class DataAggregationService {
  final MultiServerManager _serverManager;

  DataAggregationService(this._serverManager);

  /// Online clients, optionally restricted to [serverIds] — delta refreshes
  /// fan out to newly-online servers only.
  Map<String, MediaServerClient> _clientsFor(Set<String>? serverIds) {
    final clients = _serverManager.onlineClients;
    if (serverIds == null) return clients;
    return {
      for (final entry in clients.entries)
        if (serverIds.contains(entry.key)) entry.key: entry.value,
    };
  }

  /// Fetch libraries from all online clients regardless of backend, returning
  /// the merged neutral [MediaLibrary]s alongside the ids of the servers whose
  /// fetch actually succeeded. [serverIds] restricts the fan-out to those
  /// servers.
  ///
  /// A per-server `fetchLibraries()` failure is swallowed (that server simply
  /// contributes no libraries) so one unreachable server doesn't sink the whole
  /// list. [succeededServerIds] lets callers tell a *failed* fetch apart from a
  /// server that genuinely has no libraries — both contribute nothing, so
  /// conflating them would let a transient failure be cached as "loaded" and
  /// never retried. Servers whose fetch was aborted client-side land in
  /// `cancelledServerIds` — a disrupted pass, unlike a settled failure, must
  /// never be committed as authoritative.
  Future<LibraryAggregationResult> getMediaLibrariesFromAllServers({Set<String>? serverIds}) async {
    final clients = _clientsFor(serverIds);
    if (clients.isEmpty) {
      appLogger.w('No online servers available for fetching libraries (neutral)');
      return (
        libraries: const <MediaLibrary>[],
        succeededServerIds: const <String>{},
        cancelledServerIds: const <String>{},
      );
    }
    final succeededServerIds = <String>{};
    final cancelledServerIds = <String>{};
    final futures = clients.entries.map((entry) async {
      try {
        final libraries = await entry.value.fetchLibraries();
        succeededServerIds.add(entry.key);
        return libraries;
      } catch (e, stackTrace) {
        if (_isCancellation(e)) cancelledServerIds.add(entry.key);
        appLogger.e('Failed neutral library fetch from ${entry.key}', error: e, stackTrace: stackTrace);
        return <MediaLibrary>[];
      }
    });
    final results = await Future.wait(futures);
    return (
      libraries: [for (final list in results) ...list],
      succeededServerIds: succeededServerIds,
      cancelledServerIds: cancelledServerIds,
    );
  }

  /// Fetch "On Deck" (Continue Watching) from all servers and merge by recency.
  /// Items are tagged with server info by the underlying client. Returns
  /// neutral [MediaItem]s plus the ids of servers whose fetch succeeded.
  /// [serverIds] restricts the fan-out to those servers.
  Future<OnDeckAggregationResult> getOnDeckFromAllServers({
    int? limit,
    Set<String>? hiddenLibraryKeys,
    Set<String>? hiddenContinueWatchingKeys,
    Set<String>? serverIds,
  }) async {
    final clients = _clientsFor(serverIds);
    if (clients.isEmpty) {
      appLogger.w('No online servers available for fetching on deck');
      return (items: const <MediaItem>[], succeededServerIds: const <String>{}, cancelledServerIds: const <String>{});
    }

    final cancelledServerIds = <String>{};
    final futures = clients.entries.map((entry) async {
      final client = entry.value;
      try {
        final items = await client.fetchContinueWatching(count: limit);
        return (serverId: entry.key, items: items);
      } catch (e, st) {
        if (_isCancellation(e)) cancelledServerIds.add(entry.key);
        appLogger.e('Failed on-deck fetch from ${entry.key}', error: e, stackTrace: st);
        return (serverId: null, items: <MediaItem>[]);
      }
    });
    final results = await Future.wait(futures);
    final succeededServerIds = {
      for (final result in results)
        if (result.serverId != null) result.serverId!,
    };
    final allOnDeck = results.expand((result) => result.items).toList();

    // Filter out items from hidden libraries
    List<MediaItem> filteredOnDeck = allOnDeck;
    if (hiddenLibraryKeys != null && hiddenLibraryKeys.isNotEmpty) {
      filteredOnDeck = allOnDeck.where((item) {
        if (item.libraryId == null || item.serverId == null) return true;
        final globalKey = buildGlobalKey(ServerId(item.serverId!), item.libraryId!);
        return !hiddenLibraryKeys.contains(globalKey);
      }).toList();
    }

    // BACKLOG-E30 follow-up: items the user explicitly removed from
    // Continue Watching (WatchActions.removeFromContinueWatching), still
    // filtered here because Jellyfin's NextUp can keep re-suggesting a
    // removed episode independent of its (now-zeroed) playback position —
    // see StorageService.saveHiddenContinueWatchingKeys's doc for the full
    // explanation. Only suppressed while there's no *real* resume progress:
    // if the user genuinely starts watching it again, hasActiveProgress
    // flips true and it's shown normally, same as it would be for anyone
    // who never removed it.
    if (hiddenContinueWatchingKeys != null && hiddenContinueWatchingKeys.isNotEmpty) {
      filteredOnDeck = filteredOnDeck.where((item) {
        if (item.hasActiveProgress) return true;
        return !hiddenContinueWatchingKeys.contains(item.globalKey);
      }).toList();
    }

    // Sort by most recently viewed, falling back to addedAt for unwatched items.
    // Same key as JellyfinClient's continue-watching merge (MediaItem.recencySortKey)
    // so per-server and cross-server ordering can't drift apart.
    filteredOnDeck.sort((a, b) => b.recencySortKey.compareTo(a.recencySortKey));

    filteredOnDeck = await _deduplicateContinueWatching(filteredOnDeck);

    // Apply limit if specified
    final items = limit != null && limit < filteredOnDeck.length ? filteredOnDeck.sublist(0, limit) : filteredOnDeck;

    appLogger.i('Fetched ${items.length} on deck items from all servers');

    return (items: items, succeededServerIds: succeededServerIds, cancelledServerIds: cancelledServerIds);
  }

  /// Merge an [existing] Continue Watching list with [fresh] rows from
  /// newly-online servers: same recency ordering and cross-server identity
  /// dedup as [getOnDeckFromAllServers], applied to the union.
  Future<List<MediaItem>> mergeContinueWatching(List<MediaItem> existing, List<MediaItem> fresh, {int? limit}) async {
    final combined = [...existing, ...fresh]..sort((a, b) => b.recencySortKey.compareTo(a.recencySortKey));
    final deduped = await _deduplicateContinueWatching(combined);
    return limit != null && limit < deduped.length ? deduped.sublist(0, limit) : deduped;
  }

  Future<List<MediaItem>> _deduplicateContinueWatching(List<MediaItem> items) async {
    if (items.length < 2) return items;

    final bucketCounts = <String, int>{};
    for (final item in items) {
      final bucket = _continueWatchingTitleBucket(item);
      if (bucket == null) continue;
      bucketCounts[bucket] = (bucketCounts[bucket] ?? 0) + 1;
    }

    final duplicateBuckets = {
      for (final entry in bucketCounts.entries)
        if (entry.value > 1) entry.key,
    };
    if (duplicateBuckets.isEmpty) return items;

    final externalIdLoads = <String, Future<ExternalIds>>{};
    final identityKeysByIndex = <int, Set<String>>{};
    final identityKeyLoads = <Future<void>>[];
    for (var i = 0; i < items.length; i++) {
      if (!duplicateBuckets.contains(_continueWatchingTitleBucket(items[i]))) continue;
      final index = i;
      identityKeyLoads.add(
        _continueWatchingIdentityKeys(items[index], externalIdLoads).then((keys) => identityKeysByIndex[index] = keys),
      );
    }
    await Future.wait(identityKeyLoads);

    final seenKeys = <String>{};
    final result = <MediaItem>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (!duplicateBuckets.contains(_continueWatchingTitleBucket(item))) {
        result.add(item);
        continue;
      }

      final identityKeys = identityKeysByIndex[i] ?? const <String>{};
      if (identityKeys.isEmpty) {
        result.add(item);
        continue;
      }

      if (identityKeys.any(seenKeys.contains)) continue;

      seenKeys.addAll(identityKeys);
      result.add(item);
    }

    return result;
  }

  String? _continueWatchingTitleBucket(MediaItem item) {
    final scope = _continueWatchingIdentityScope(item);
    if (scope == null) return null;

    final title = switch (item.kind) {
      MediaKind.episode || MediaKind.season => item.grandparentTitle ?? item.parentTitle ?? item.title,
      _ => item.title,
    };
    final normalized = title?.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized == null || normalized.isEmpty) return null;
    return '$scope:$normalized';
  }

  Future<Set<String>> _continueWatchingIdentityKeys(
    MediaItem item,
    Map<String, Future<ExternalIds>> externalIdLoads,
  ) async {
    final scope = _continueWatchingIdentityScope(item);
    if (scope == null) return const {};

    final keys = <String>{};
    final serverId = item.serverId;
    final targetId = _continueWatchingIdentityTargetId(item);
    final client = serverId == null ? null : _serverManager.getClient(ServerId(serverId));

    if (client != null && targetId != null && targetId.isNotEmpty) {
      try {
        final cacheKey = buildGlobalKey(ServerId(serverId!), targetId);
        final externalIds = await externalIdLoads.putIfAbsent(cacheKey, () => client.fetchExternalIds(targetId));
        _addExternalIdentityKeys(keys, scope, externalIds);
      } catch (e, stackTrace) {
        appLogger.d(
          'Failed to resolve Continue Watching identity for ${item.globalKey}',
          error: e,
          stackTrace: stackTrace,
        );
      }
    }

    final stableGuid = _stableMediaGuid(item.guid);
    if (stableGuid != null) {
      final guidScope = item.kind == MediaKind.episode ? 'episode' : scope;
      keys.add('$guidScope:guid:$stableGuid');
    }

    return keys;
  }

  String? _continueWatchingIdentityScope(MediaItem item) {
    return switch (item.kind) {
      MediaKind.episode || MediaKind.season || MediaKind.show => 'show',
      MediaKind.movie => 'movie',
      _ => null,
    };
  }

  String? _continueWatchingIdentityTargetId(MediaItem item) {
    return switch (item.kind) {
      MediaKind.episode => item.grandparentId,
      MediaKind.season => item.grandparentId ?? item.parentId,
      MediaKind.show || MediaKind.movie => item.id,
      _ => null,
    };
  }

  void _addExternalIdentityKeys(Set<String> keys, String scope, ExternalIds externalIds) {
    final imdb = externalIds.imdb?.trim().toLowerCase();
    if (imdb != null && imdb.isNotEmpty) keys.add('$scope:imdb:$imdb');
    final tmdb = externalIds.tmdb;
    if (tmdb != null) keys.add('$scope:tmdb:$tmdb');
    final tvdb = externalIds.tvdb;
    if (tvdb != null) keys.add('$scope:tvdb:$tvdb');
  }

  String? _stableMediaGuid(String? guid) {
    final value = guid?.trim();
    if (value == null || value.isEmpty) return null;
    if (!value.contains('://')) return null;
    if (value.contains('agents.none://')) return null;
    return value.toLowerCase();
  }

  /// Fetch recommendation hubs from all servers as neutral [MediaHub]s.
  /// When useGlobalHubs is true (default), rich-hub backends use their true
  /// home page hubs (Plex's promoted/global hub endpoint).
  /// Backends without rich home hubs fall back to per-library hubs so one
  /// capped "Latest" response cannot hide whole library types.
  /// [serverIds] restricts the fan-out (including the library prefetch) to
  /// those servers. Returns the ids of servers whose hub fetch succeeded so
  /// callers do not cache transient per-server failures as loaded.
  Future<HubAggregationResult> getHubsFromAllServers({
    int? limit,
    Set<String>? hiddenLibraryKeys,
    bool useGlobalHubs = true,
    bool includePlaybackHubs = true,
    Set<String>? serverIds,
  }) async {
    final clients = _clientsFor(serverIds);
    if (clients.isEmpty) {
      appLogger.w('No online servers available for fetching hubs');
      return (hubs: const <MediaHub>[], succeededServerIds: const <String>{}, cancelledServerIds: const <String>{});
    }

    // Only fallback clients need a library prefetch when home layout is on;
    // rich-hub backends return the intended home rows directly.
    final needsLibraryPrefetch = useGlobalHubs && clients.values.any((client) => !client.capabilities.richHubs);
    final libraries = needsLibraryPrefetch
        ? _groupLibrariesByServer((await getMediaLibrariesFromAllServers(serverIds: serverIds)).libraries)
        : null;

    final cancelledServerIds = <String>{};
    final futures = clients.entries.map((entry) async {
      final serverId = entry.key;
      final client = entry.value;
      try {
        final serverLibraries = libraries?[serverId];
        final shouldUseGlobalHubs = useGlobalHubs && client.capabilities.richHubs;
        final hubItemLimit = limit ?? RowItemLimit.fetchSize();
        final hubs = shouldUseGlobalHubs
            ? await client.fetchGlobalHubs(limit: hubItemLimit, includePlaybackHubs: includePlaybackHubs)
            : await _fetchLibraryHubsForClient(
                client,
                limit: hubItemLimit,
                hiddenLibraryKeys: hiddenLibraryKeys,
                includePlaybackHubs: includePlaybackHubs,
                libraries: useGlobalHubs ? serverLibraries : null,
              );
        return (
          serverId: serverId,
          hubs: _postProcessHubs(hubs, serverId: ServerId(serverId), hiddenLibraryKeys: hiddenLibraryKeys),
        );
      } catch (e, stackTrace) {
        if (_isCancellation(e)) cancelledServerIds.add(serverId);
        appLogger.e('Failed to fetch hubs from server $serverId', error: e, stackTrace: stackTrace);
        return (serverId: null, hubs: <MediaHub>[]);
      }
    });

    final results = await Future.wait(futures);
    final succeededServerIds = {
      for (final result in results)
        if (result.serverId != null) result.serverId!,
    };
    final all = <MediaHub>[];
    for (final result in results) {
      all.addAll(result.hubs);
    }
    final hubs = limit != null && limit < all.length ? all.sublist(0, limit) : all;
    return (hubs: hubs, succeededServerIds: succeededServerIds, cancelledServerIds: cancelledServerIds);
  }

  /// BACKLOG-P7: distinct item-level tags in use across every online
  /// Jellyfin server's movie/show libraries, for the "Tags" row-source
  /// picker in Settings — powers picking a real, already-used tag instead of
  /// typing one blind. Reuses `fetchLibraryFiltersWithValues()` (the same
  /// call the library Filters sheet already makes) rather than a bespoke
  /// endpoint. Best-effort per library/server — one failure just means that
  /// library's tags are missing from the merged set, not a failed picker.
  Future<List<String>> fetchAvailableTagsFromAllServers() async {
    final jellyfinClients = [
      for (final c in _serverManager.onlineClients.values)
        if (c is JellyfinClient) c,
    ];
    if (jellyfinClients.isEmpty) return const [];

    final tags = <String>{};
    for (final client in jellyfinClients) {
      try {
        final libraries = await client.fetchLibraries();
        final relevant = libraries.where((l) => l.kind == MediaKind.movie || l.kind == MediaKind.show);
        // All of a server's libraries are asked together, not in turn (E7 review).
        final results = await Future.wait(relevant.map((library) => client.fetchLibraryFiltersWithValues(library.id)));
        for (final result in results) {
          tags.addAll((result.cachedValues['tag'] ?? const []).map((v) => v.key));
        }
      } catch (e, stackTrace) {
        appLogger.w('Failed to fetch available tags from server ${client.serverId}', error: e, stackTrace: stackTrace);
      }
    }
    return tags.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// BACKLOG-P2/P3: tagged-row hubs (collections or playlists, per
  /// [source]), Jellyfin only (Plex has its own native collection-pinning
  /// mechanism, out of scope for Track P). Each row matching [context]+the
  /// connected user becomes its own [MediaHub], titled after it; rows with
  /// zero items are dropped rather than shown as an empty shelf. A
  /// per-server failure (including "this client isn't Jellyfin") contributes
  /// zero hubs for that server rather than failing the whole pass —
  /// tagged rows are supplementary, not load-bearing for the rest of the
  /// home screen.
  Future<HubAggregationResult> getTaggedCollectionHubsFromAllServers({
    required TaggedCollectionContext context,
    required TaggedRowSource source,
    String? tagName,
    int? limit,
    Set<String>? serverIds,
  }) async {
    final jellyfinClients = {
      for (final entry in _clientsFor(serverIds).entries)
        if (entry.value is JellyfinClient) entry.key: entry.value as JellyfinClient,
    };
    if (jellyfinClients.isEmpty) {
      return (hubs: const <MediaHub>[], succeededServerIds: const <String>{}, cancelledServerIds: const <String>{});
    }

    final cancelledServerIds = <String>{};
    final futures = jellyfinClients.entries.map((entry) async {
      final serverId = entry.key;
      final client = entry.value;
      try {
        final hubs = await fetchTaggedCollectionHubs(
          client,
          context: context,
          source: source,
          tagName: tagName,
          limit: limit,
          serverId: serverId,
        );
        return (serverId: serverId, hubs: hubs);
      } catch (e, stackTrace) {
        if (_isCancellation(e)) cancelledServerIds.add(serverId);
        appLogger.e('Failed to fetch tagged-collection hubs from server $serverId', error: e, stackTrace: stackTrace);
        return (serverId: null, hubs: <MediaHub>[]);
      }
    });

    final results = await Future.wait(futures);
    final succeededServerIds = {
      for (final result in results)
        if (result.serverId != null) result.serverId!,
    };
    final all = <MediaHub>[];
    for (final result in results) {
      all.addAll(result.hubs);
    }
    return (hubs: all, succeededServerIds: succeededServerIds, cancelledServerIds: cancelledServerIds);
  }

  /// Per-library hub fetch for a single client. Filters to visible
  /// movie/show/clip libraries (Plex hides music libraries from this surface;
  /// clip covers Jellyfin musicvideos/homevideos, #1476) and concatenates the
  /// results.
  Future<List<MediaHub>> _fetchLibraryHubsForClient(
    MediaServerClient client, {
    required int limit,
    Set<String>? hiddenLibraryKeys,
    required bool includePlaybackHubs,
    List<MediaLibrary>? libraries,
  }) async {
    final libs = libraries ?? await client.fetchLibraries();
    final visible = libs.where((l) {
      if (l.kind != MediaKind.movie && l.kind != MediaKind.show && l.kind != MediaKind.clip) return false;
      if (l.hidden) return false;
      if (hiddenLibraryKeys != null && hiddenLibraryKeys.contains(l.globalKey)) return false;
      return true;
    }).toList();

    // Three libraries at a time, in their order.
    final perLibrary = await collectInBatches(
      visible,
      concurrency: 3,
      lookup: (l) async {
        try {
          return await client.fetchLibraryHubs(
            l.id,
            libraryName: l.title,
            limit: limit,
            includePlaybackHubs: includePlaybackHubs,
            libraryKind: l.kind,
          );
        } catch (e, st) {
          appLogger.e('Failed to fetch library hubs for ${l.globalKey}', error: e, stackTrace: st);
          return <MediaHub>[];
        }
      },
    );
    final all = [for (final hubs in perLibrary) ...hubs];
    return all;
  }

  /// Filter hidden-library items and drop empty hubs.
  List<MediaHub> _postProcessHubs(List<MediaHub> hubs, {required ServerId serverId, Set<String>? hiddenLibraryKeys}) {
    var filtered = hubs;
    if (hiddenLibraryKeys != null && hiddenLibraryKeys.isNotEmpty) {
      filtered = filtered
          .map((hub) {
            final filteredItems = hub.items.where((item) {
              final libraryId = item.libraryId;
              if (libraryId == null) return true;
              final globalKey = buildGlobalKey(ServerId(serverId), libraryId);
              return !hiddenLibraryKeys.contains(globalKey);
            }).toList();
            if (filteredItems.isEmpty) return null;
            return hub.copyWith(items: filteredItems, size: filteredItems.length);
          })
          .whereType<MediaHub>()
          .toList();
    }
    return filtered;
  }

  /// Search across all online servers (Plex + Jellyfin). Returns neutral
  /// [MediaItem]s.
  Future<List<MediaItem>> searchAcrossServers(String query, {int? limit}) async {
    if (query.trim().isEmpty) {
      return [];
    }

    final clients = _serverManager.onlineClients;
    if (clients.isEmpty) return [];

    final resultLimit = limit ?? defaultMediaSearchLimit;
    final fetchLimit = resultLimit < defaultMediaSearchLimit ? defaultMediaSearchLimit : resultLimit;

    final futures = clients.entries.map((entry) async {
      final client = entry.value;
      try {
        return await client.searchItems(query, limit: fetchLimit);
      } catch (e, st) {
        appLogger.e('Search failed on ${entry.key}', error: e, stackTrace: st);
        return <MediaItem>[];
      }
    });

    final allResults = (await Future.wait(futures)).expand((l) => l).toList();
    final result = rankMediaSearchResults(allResults, query, limit: resultLimit);

    appLogger.i('Found ${result.length} search results across all servers');

    return result;
  }

  /// Page through search results across all online servers, for a "load
  /// more" UI (BACKLOG-B5). Each client's own [MediaServerClient.searchItemsPage]
  /// is called with [start]/[size] — for Jellyfin this is a real server-side
  /// offset query; for Plex it re-returns the same top results every call
  /// (see that method's own doc comment), so callers **must** de-duplicate
  /// by [MediaItem.globalKey] against previously-loaded items themselves.
  /// Ranking is applied within this batch only (relevance scoring is
  /// per-item, not corpus-relative — see [rankMediaSearchResults]/
  /// [mediaSearchRelevanceScore]), not re-applied across the whole
  /// accumulated result set, so earlier pages' on-screen order never shifts.
  Future<List<MediaItem>> searchAcrossServersPage(
    String query, {
    required int start,
    int size = defaultMediaSearchLimit,
  }) async {
    if (query.trim().isEmpty) return [];

    final clients = _serverManager.onlineClients;
    if (clients.isEmpty) return [];

    final futures = clients.entries.map((entry) async {
      try {
        final page = await entry.value.searchItemsPage(query, start: start, size: size);
        return page.items;
      } catch (e, st) {
        appLogger.e('Paged search failed on ${entry.key}', error: e, stackTrace: st);
        return <MediaItem>[];
      }
    });

    final batch = (await Future.wait(futures)).expand((l) => l).toList();
    return rankMediaSearchResults(batch, query, limit: batch.length);
  }

  /// Group libraries by server (internal aggregation helper).
  Map<String, List<MediaLibrary>> _groupLibrariesByServer(List<MediaLibrary> libraries) {
    final grouped = <String, List<MediaLibrary>>{};

    for (final library in libraries) {
      final serverId = library.serverId;
      if (serverId != null) {
        grouped.putIfAbsent(serverId, () => []).add(library);
      }
    }

    return grouped;
  }
}
