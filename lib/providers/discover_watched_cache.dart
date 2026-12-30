import 'dart:async';

import 'package:flutter/foundation.dart';

import '../media/discover_media_item.dart';
import '../media/ids.dart';
import '../media/media_server_client.dart';
import '../models/scrob/scrob_watched_ids.dart';
import '../models/trackers/tracker_context.dart';
import '../services/hide_watched_scope.dart';
import '../services/jellyfin_client.dart';
import '../services/scrob/scrob_client.dart';
import '../services/scrunch_sync_client.dart';
import '../services/settings_service.dart';
import '../services/trackers/default_tracker.dart';
import '../services/trackers/tracker.dart';
import '../services/watch_state/watch_state_service.dart';
import '../utils/app_logger.dart';
import 'multi_server_provider.dart';

/// Lazily-resolving `tmdbId -> watched` cache for Discovery's catalog rows
/// (BACKLOG-Y35) — `DiscoverMediaItem` carries no watch state of its own
/// (it's a catalog title that may not even be owned yet), so "hide watched
/// content" there needs a library match first (`TmdbLookupClient`,
/// Jellyfin-only — same capability `request_detail_screen.dart`'s own
/// "available in library" affordance already uses, no Plex equivalent).
///
/// Discovery's rows render via ordinary synchronous `Consumer`/`build()`
/// methods (`overlayRequestStatus` and friends), unlike a single detail
/// screen's own async `_loadDetail()` — so this is a reactive cache, not a
/// one-shot async filter: [isWatched] answers immediately from whatever's
/// already resolved (`null` = "don't know yet, don't hide" — matches this
/// app's existing stance of never hiding content on ambiguous data) and
/// kicks off a background resolve as a side effect, notifying listeners
/// once an answer lands so the next build picks it up. Every call site
/// shares one cache (registered once per profile session), so a title
/// looked up by one row never needs re-resolving by another.
///
/// Feature 46 adds what scrob knows (watched movies, fully watched shows,
/// dropped titles — fetched once per profile session) and a per-profile
/// "Not interested" list; see [isHiddenFromDiscovery] for what hides.
///
/// BACKLOG-AA27: the "Not interested" and marked-watched lists are also saved
/// to the Scrunchee Sync plugin when there is one (per user, so they follow
/// the user to every device and the admin can remove entries). The local
/// lists stay the fallback; see [syncHiddenTitles].
///
/// Feature 42 / BACKLOG-AA34: with a default tracker (`DefaultTracker`),
/// watched titles come from that tracker instead: Discovery marks are no
/// longer added to the marked-watched list (the mark itself goes to the
/// tracker like any other), and the old list is moved into the tracker
/// ([migrateToDefaultTracker]). No default: as before (scrob's list, plus
/// the marked-watched list).
class DiscoverWatchedCache extends ChangeNotifier {
  DiscoverWatchedCache(
    this._multiServer, {
    String? profileId,
    @visibleForTesting ScrobClient? Function()? scrobClient,
    @visibleForTesting ScrunchSyncClient? Function()? hiddenTitlesClient,
    @visibleForTesting Tracker? Function()? defaultTracker,
  }) : _profileId = profileId,
       _scrobClientOverride = scrobClient,
       _hiddenClientOverride = hiddenTitlesClient,
       _defaultTrackerOverride = defaultTracker {
    // Feature 41: marks made anywhere in the app (library or Discovery, any
    // tracker) update the answer straight away, so a just-marked title drops
    // out of Discovery and its menu/detail page offer Unwatch.
    _marks = WatchStateService.instance.marks.listen(applyMark);
    unawaited(refreshScrob());
    unawaited(refreshDefaultTracker());
    final profileId = _profileId;
    if (profileId == null) return;
    for (final key in SettingsService.instance.read(SettingsService.discoverMarkedWatchedForProfile(profileId))) {
      final parsed = _parseKey(key);
      if (parsed == null) continue;
      _markedWatched.add(key);
      (parsed.isShow ? _showsWatched : _moviesWatched)[parsed.tmdbId] = true;
    }
    _notInterested.addAll(
      SettingsService.instance
          .read(SettingsService.discoverNotInterestedForProfile(profileId))
          .where((key) => _parseKey(key) != null),
    );
    // The plugin needs a Jellyfin server online; try again as servers come up
    // until one sync has gone through this session.
    _multiServer.addOnlineServersListener(_onOnlineServersChanged);
    unawaited(syncHiddenTitles());
  }

  // ---------------------------------------------------------------------
  // Plugin-saved lists (BACKLOG-AA27)
  // ---------------------------------------------------------------------

  final ScrunchSyncClient? Function()? _hiddenClientOverride;
  bool _hiddenSyncedThisSession = false;

  /// No plugin store this session (no plugin, or one older than v1.40):
  /// changes stay local without asking again; the next session re-checks.
  bool _hiddenUnsupported = false;
  Future<void>? _hiddenSync;
  bool _hiddenSyncAgain = false;

  void _onOnlineServersChanged(Set<String> _) {
    if (!_hiddenSyncedThisSession) unawaited(syncHiddenTitles());
  }

  /// Null when no Jellyfin server is online (the plugin lives on one).
  ScrunchSyncClient? _buildHiddenClient() {
    if (_hiddenClientOverride != null) return _hiddenClientOverride();
    for (final serverId in _multiServer.onlineServerIds) {
      final client = _multiServer.getClientForServer(ServerId(serverId));
      if (client is JellyfinClient) {
        final connection = client.connection;
        return ScrunchSyncClient(
          baseUrl: connection.baseUrl,
          accessToken: connection.accessToken,
          deviceId: connection.deviceId,
        );
      }
    }
    return null;
  }

  StringListPref? get _pendingPref =>
      _profileId == null ? null : SettingsService.discoverHiddenPendingForProfile(_profileId);

  void _queueHiddenChange(ScrunchHiddenTitleChange change) {
    final pref = _pendingPref;
    if (pref == null || _hiddenUnsupported) return;
    final pending = [...SettingsService.instance.read(pref), change.encode()];
    unawaited(SettingsService.instance.write(pref, pending));
    unawaited(syncHiddenTitles());
  }

  /// Sends queued changes to the plugin and takes its lists as the answer
  /// (the plugin wins when reachable — an admin removal, or a change made on
  /// another device, lands here). The first sync for a profile uploads the
  /// local lists. No plugin (or an older one): local lists only, as before.
  /// A failed call keeps the queue for next time. Calls made while one is
  /// running are folded into one follow-up run.
  Future<void> syncHiddenTitles() {
    if (_hiddenSync != null) {
      _hiddenSyncAgain = true;
      return _hiddenSync!;
    }
    final run = _runHiddenSync().whenComplete(() {
      _hiddenSync = null;
      if (_hiddenSyncAgain && !_disposed) {
        _hiddenSyncAgain = false;
        unawaited(syncHiddenTitles());
      }
    });
    return _hiddenSync = run;
  }

  Future<void> _runHiddenSync() async {
    final profileId = _profileId;
    final pendingPref = _pendingPref;
    if (profileId == null || pendingPref == null || _disposed) return;
    final client = _buildHiddenClient();
    if (client == null) return;
    final syncedPref = SettingsService.discoverHiddenSyncedForProfile(profileId);
    final everSynced = SettingsService.instance.read(syncedPref);
    try {
      final queued = SettingsService.instance.read(pendingPref);
      final changes = [
        // First sync: upload what this device already has.
        if (!everSynced) ...[
          for (final key in _notInterested) ScrunchHiddenTitleChange(list: ScrunchHiddenList.notInterested, key: key),
          for (final key in _markedWatched) ScrunchHiddenTitleChange(list: ScrunchHiddenList.markedWatched, key: key),
        ],
        ...queued.map(ScrunchHiddenTitleChange.decode).nonNulls,
      ];
      final result = changes.isEmpty ? await client.fetchHiddenTitles() : await client.updateHiddenTitles(changes);
      if (_disposed) return;
      if (result.unsupported) {
        // Nowhere to save to: drop the queue (it would only grow) and leave
        // "ever synced" off, so a plugin installed later gets everything.
        _hiddenUnsupported = true;
        _hiddenSyncedThisSession = true;
        await SettingsService.instance.write(pendingPref, const <String>[]);
        return;
      }
      if (!result.ok) return;
      // Keep anything queued while the call was in flight.
      final nowQueued = SettingsService.instance.read(pendingPref);
      await SettingsService.instance.write(pendingPref, nowQueued.skip(queued.length).toList());
      await SettingsService.instance.write(syncedPref, true);
      _hiddenSyncedThisSession = true;
      _applyServerLists(
        notInterested: result.notInterested!.where((k) => _parseKey(k) != null).toSet(),
        markedWatched: result.markedWatched!.where((k) => _parseKey(k) != null).toSet(),
        stillQueued: nowQueued.skip(queued.length).map(ScrunchHiddenTitleChange.decode).nonNulls.toList(),
      );
      // The plugin's copy may hold marks this device didn't have.
      unawaited(migrateToDefaultTracker());
    } catch (e, st) {
      appLogger.w('DiscoverWatchedCache: hidden-titles sync failed', error: e, stackTrace: st);
    } finally {
      client.dispose();
    }
  }

  void _applyServerLists({
    required Set<String> notInterested,
    required Set<String> markedWatched,
    required List<ScrunchHiddenTitleChange> stillQueued,
  }) {
    // Changes made during the call win over the answer they missed.
    for (final change in stillQueued) {
      final target = change.list == ScrunchHiddenList.notInterested ? notInterested : markedWatched;
      change.remove ? target.remove(change.key) : target.add(change.key);
    }
    var changed = false;

    final unhidden = _notInterested.difference(notInterested);
    if (unhidden.isNotEmpty || notInterested.difference(_notInterested).isNotEmpty) {
      changed = true;
      _notInterested
        ..clear()
        ..addAll(notInterested);
      unawaited(
        SettingsService.instance.write(
          SettingsService.discoverNotInterestedForProfile(_profileId!),
          _notInterested.toList(),
        ),
      );
      // Removed elsewhere (another device, or the admin page): scrob's drop
      // would keep hiding it, so undo that too.
      if (unhidden.isNotEmpty) unawaited(_undropInScrob(unhidden));
    }

    final unmarked = _markedWatched.difference(markedWatched);
    final marked = markedWatched.difference(_markedWatched);
    if (unmarked.isNotEmpty || marked.isNotEmpty) {
      changed = true;
      _markedWatched
        ..clear()
        ..addAll(markedWatched);
      for (final key in marked) {
        final parsed = _parseKey(key)!;
        (parsed.isShow ? _showsWatched : _moviesWatched)[parsed.tmdbId] = true;
      }
      // Forget the cached answer so the library copy (if any) is asked again.
      for (final key in unmarked) {
        final parsed = _parseKey(key)!;
        (parsed.isShow ? _showsWatched : _moviesWatched).remove(parsed.tmdbId);
      }
      unawaited(
        SettingsService.instance.write(
          SettingsService.discoverMarkedWatchedForProfile(_profileId!),
          _markedWatched.toList(),
        ),
      );
    }
    if (changed) notifyListeners();
  }

  Future<void> _undropInScrob(Set<String> keys) async {
    final parsed = keys.map(_parseKey).nonNulls.toList();
    for (final p in parsed) {
      (p.isShow ? _scrob.droppedShows : _scrob.droppedMovies).remove(p.tmdbId);
    }
    final client = _buildScrobClient();
    if (client == null) return;
    try {
      for (final p in parsed) {
        await client.undropTitle(tmdbId: p.tmdbId, isShow: p.isShow);
      }
    } catch (e, st) {
      appLogger.w('DiscoverWatchedCache: scrob undrop after a remote un-hide failed', error: e, stackTrace: st);
    } finally {
      client.dispose();
    }
  }

  // ---------------------------------------------------------------------
  // scrob (Feature 46)
  // ---------------------------------------------------------------------

  final ScrobClient? Function()? _scrobClientOverride;

  /// Null when the profile has no scrob set up.
  ScrobClient? _buildScrobClient() {
    if (_scrobClientOverride != null) return _scrobClientOverride();
    final profileId = _profileId;
    if (profileId == null) return null;
    final baseUrl = SettingsService.instance.read(SettingsService.scrobBaseUrlForProfile(profileId));
    final apiKey = SettingsService.instance.read(SettingsService.scrobApiKeyForProfile(profileId));
    if (baseUrl.isEmpty || apiKey.isEmpty) return null;
    return ScrobClient(baseUrl: baseUrl, apiKey: apiKey);
  }

  // Mutable sets (not ScrobWatchedIds.empty's const ones): unwatch/Undo
  // remove from them.
  ScrobWatchedIds _scrob = ScrobWatchedIds(movies: {}, shows: {}, droppedMovies: {}, droppedShows: {});

  /// Re-reads scrob's watched/dropped ids. Runs once when the profile
  /// session starts; a failure keeps whatever was known (never hides more).
  Future<void> refreshScrob() async {
    final client = _buildScrobClient();
    if (client == null) return;
    try {
      final ids = await client.getWatchedIds();
      _scrob = ScrobWatchedIds(
        movies: {...ids.movies},
        shows: {...ids.shows},
        droppedMovies: {...ids.droppedMovies},
        droppedShows: {...ids.droppedShows},
      );
      if (!_disposed) notifyListeners();
    } catch (e, st) {
      appLogger.w('DiscoverWatchedCache: scrob watched-ids failed', error: e, stackTrace: st);
    } finally {
      client.dispose();
    }
  }

  bool _isScrobWatched(int tmdbId, bool isShow) => (isShow ? _scrob.shows : _scrob.movies).contains(tmdbId);

  // ---------------------------------------------------------------------
  // Default tracker (Feature 42 / BACKLOG-AA34)
  // ---------------------------------------------------------------------

  final Tracker? Function()? _defaultTrackerOverride;

  /// The profile's default tracker, when chosen and connected.
  Tracker? get _defaultTracker =>
      _defaultTrackerOverride != null ? _defaultTrackerOverride() : DefaultTracker.of(_profileId);

  bool get hasDefaultTracker => _defaultTracker != null;

  /// What the default tracker has as watched (read once per session, plus
  /// this session's marks).
  final Set<int> _defaultMovies = {};
  final Set<int> _defaultShows = {};

  /// Re-reads the default tracker's watched list (session start, or after
  /// picking a new default). A failure keeps what was known.
  Future<void> refreshDefaultTracker() async {
    final tracker = _defaultTracker;
    if (tracker == null || tracker is! WatchedListTracker) return;
    final reader = tracker as WatchedListTracker;
    try {
      final ids = await reader.fetchWatchedIds();
      _defaultMovies
        ..clear()
        ..addAll(ids.movies);
      _defaultShows
        ..clear()
        ..addAll(ids.shows);
      if (!_disposed) notifyListeners();
    } catch (e, st) {
      appLogger.w('DiscoverWatchedCache: ${tracker.name} watched list failed', error: e, stackTrace: st);
    }
  }

  /// Watched as the profile's tracker reports it: the default's list when
  /// there is one, else scrob's (today's behaviour).
  bool _isTrackerWatched(int tmdbId, bool isShow) =>
      hasDefaultTracker ? (isShow ? _defaultShows : _defaultMovies).contains(tmdbId) : _isScrobWatched(tmdbId, isShow);

  Future<int>? _migration;

  /// Moves the marked-watched list (this device's and the plugin's copy)
  /// into the default tracker as watch marks, clearing only what it took;
  /// the rest is retried at the next session start (or sync). Returns how
  /// many moved. Nothing to do without a default.
  Future<int> migrateToDefaultTracker() => _migration ??= _migrate().whenComplete(() => _migration = null);

  Future<int> _migrate() async {
    final tracker = _defaultTracker;
    if (tracker == null || _markedWatched.isEmpty) return 0;
    var moved = 0;
    for (final key in _markedWatched.toList()) {
      final parsed = _parseKey(key);
      if (parsed == null) continue;
      final ctx = TrackerContext.fromTmdb(parsed.tmdbId, isShow: parsed.isShow);
      if (!tracker.supports(ctx)) continue;
      try {
        await tracker.markWatched(ctx);
      } catch (e) {
        appLogger.d('DiscoverWatchedCache: moving $key to ${tracker.name} failed', error: e);
        continue;
      }
      if (_disposed) return moved;
      _markedWatched.remove(key);
      (parsed.isShow ? _defaultShows : _defaultMovies).add(parsed.tmdbId);
      _queueHiddenChange(ScrunchHiddenTitleChange(list: ScrunchHiddenList.markedWatched, key: key, remove: true));
      moved++;
    }
    if (moved > 0) {
      appLogger.i('DiscoverWatchedCache: moved $moved Discovery marks to ${tracker.name}');
      final profileId = _profileId;
      if (profileId != null) {
        await SettingsService.instance.write(
          SettingsService.discoverMarkedWatchedForProfile(profileId),
          _markedWatched.toList(),
        );
      }
      if (!_disposed) notifyListeners();
    }
    return moved;
  }

  /// A new default was picked (Settings → Trackers): read its list and move
  /// the old one into it. Returns how many titles moved.
  Future<int> useDefaultTracker() async {
    await refreshDefaultTracker();
    return migrateToDefaultTracker();
  }

  bool _isScrobDropped(int tmdbId, bool isShow) =>
      (isShow ? _scrob.droppedShows : _scrob.droppedMovies).contains(tmdbId);

  // ---------------------------------------------------------------------
  // Not interested (Feature 46)
  // ---------------------------------------------------------------------

  /// `m:<tmdbId>` / `s:<tmdbId>`, persisted per profile.
  final Set<String> _notInterested = {};

  bool isNotInterested(int tmdbId, {required bool isShow}) =>
      _notInterested.contains(_key(tmdbId, isShow)) || _isScrobDropped(tmdbId, isShow);

  /// "Not interested" (or Undo): hides the title from every Discovery row
  /// straight away through the local list, and drops/undrops it in scrob
  /// when the profile has scrob. Returns false only when the scrob call
  /// failed (the local list still applies).
  Future<bool> setNotInterested(int tmdbId, {required bool isShow, required bool notInterested, String? title}) async {
    final key = _key(tmdbId, isShow);
    final changed = notInterested ? _notInterested.add(key) : _notInterested.remove(key);
    if (changed) {
      _queueHiddenChange(
        ScrunchHiddenTitleChange(list: ScrunchHiddenList.notInterested, key: key, remove: !notInterested, title: title),
      );
    }
    if (!notInterested) {
      // Undo also clears scrob's own drop, which hides the title too.
      (isShow ? _scrob.droppedShows : _scrob.droppedMovies).remove(tmdbId);
    }
    final profileId = _profileId;
    if (changed && profileId != null) {
      unawaited(
        SettingsService.instance.write(
          SettingsService.discoverNotInterestedForProfile(profileId),
          _notInterested.toList(),
        ),
      );
    }
    notifyListeners();

    final client = _buildScrobClient();
    if (client == null) return true;
    try {
      if (notInterested) {
        await client.dropTitle(tmdbId: tmdbId, isShow: isShow);
      } else {
        await client.undropTitle(tmdbId: tmdbId, isShow: isShow);
      }
      return true;
    } catch (e, st) {
      appLogger.w('DiscoverWatchedCache: scrob drop/undrop failed', error: e, stackTrace: st);
      return false;
    } finally {
      client.dispose();
    }
  }

  /// Whether a Discovery row or grid should leave this title out, whatever
  /// "Hide Watched Content" says: marked watched here, watched in scrob
  /// (shows only once fully watched), "Not interested", or dropped in scrob.
  /// Library-only watched state still follows the setting
  /// ([filterWatchedDiscoverItems]). Search never filters.
  bool isHiddenFromDiscovery(int tmdbId, {required bool isShow}) =>
      isMarkedWatched(tmdbId, isShow: isShow) ||
      _isTrackerWatched(tmdbId, isShow) ||
      isNotInterested(tmdbId, isShow: isShow);

  late final StreamSubscription<WatchMark> _marks;
  final String? _profileId;

  /// The profile this cache belongs to (null outside a profile session).
  String? get profileId => _profileId;

  /// BACKLOG-AA28: with "Not interested" hidden everywhere, the way back is
  /// the admin's (plugin admin page) — no "Interested again", no Undo.
  bool get notInterestedLocked => hidesNotInterestedEverywhere(profileId: _profileId);

  /// Titles marked watched by hand (`m:<tmdbId>` / `s:<tmdbId>`), persisted
  /// per profile. These always drop out of Discovery's rows and grids,
  /// whatever "hide watched content" says — Discovery is for finding
  /// something new, and most of its titles have no library copy that would
  /// remember the mark across restarts. Search never filters them.
  final Set<String> _markedWatched = {};

  static String _key(int tmdbId, bool isShow) => '${isShow ? 's' : 'm'}:$tmdbId';

  static ({bool isShow, int tmdbId})? _parseKey(String key) {
    if (!key.startsWith('s:') && !key.startsWith('m:')) return null;
    final tmdbId = int.tryParse(key.substring(2));
    if (tmdbId == null) return null;
    return (isShow: key.startsWith('s:'), tmdbId: tmdbId);
  }

  bool isMarkedWatched(int tmdbId, {required bool isShow}) => _markedWatched.contains(_key(tmdbId, isShow));

  void applyMark(WatchMark mark) {
    final key = _key(mark.tmdbId, mark.isShow);
    // Only a Discovery mark joins the marked-watched list (and the plugin's
    // copy, AA27). A library mark lives on its server already, and in this
    // list it would hide the title from Discovery regardless of Hide
    // Watched Content (real-device report, 2026-10-15). An unwatch from
    // anywhere still takes a title off the list.
    // With a default tracker (AA34) a Discovery mark isn't kept here: the
    // mark went to the tracker, and its list (updated below) hides it.
    final markedChanged = mark.watched
        ? mark.origin == WatchOrigin.discovery && !hasDefaultTracker && _markedWatched.add(key)
        : _markedWatched.remove(key);
    final defaultSet = mark.isShow ? _defaultShows : _defaultMovies;
    final defaultChanged =
        hasDefaultTracker &&
        (mark.watched
            ? mark.origin == WatchOrigin.discovery && defaultSet.add(mark.tmdbId)
            : defaultSet.remove(mark.tmdbId));
    if (markedChanged) {
      _queueHiddenChange(
        ScrunchHiddenTitleChange(list: ScrunchHiddenList.markedWatched, key: key, remove: !mark.watched),
      );
    }
    if (markedChanged && _profileId != null) {
      unawaited(
        SettingsService.instance.write(
          SettingsService.discoverMarkedWatchedForProfile(_profileId),
          _markedWatched.toList(),
        ),
      );
    }
    // An unwatch also overrides what scrob reported at session start.
    final scrobChanged = !mark.watched && (mark.isShow ? _scrob.shows : _scrob.movies).remove(mark.tmdbId);
    final resolved = mark.isShow ? _showsWatched : _moviesWatched;
    if (resolved[mark.tmdbId] == mark.watched && !markedChanged && !scrobChanged && !defaultChanged) return;
    resolved[mark.tmdbId] = mark.watched;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _multiServer.removeOnlineServersListener(_onOnlineServersChanged);
    unawaited(_marks.cancel());
    super.dispose();
  }

  final MultiServerProvider _multiServer;

  final Map<int, bool> _moviesWatched = {};
  final Map<int, bool> _showsWatched = {};
  final Set<int> _pendingMovies = {};
  final Set<int> _pendingShows = {};

  /// Whether a media server has the title, from the same library lookup as [isWatched].
  final Map<int, bool> _moviesInLibrary = {};
  final Map<int, bool> _showsInLibrary = {};

  /// Whether a media server has this title (UI-04: Discovery shows it as available even when
  /// Seerr hasn't caught up). `null` until the lookup [isWatched] uses has answered; asking starts
  /// it, as [isWatched] does.
  bool? isInLibrary(int tmdbId, {required bool isShow}) {
    final known = isShow ? _showsInLibrary : _moviesInLibrary;
    if (known.containsKey(tmdbId)) return known[tmdbId];
    unawaited(_resolve(tmdbId, isShow));
    return null;
  }

  /// `null` means "not yet resolved" — a background resolve is kicked off
  /// as a side effect of calling this (safe to call repeatedly; in-flight
  /// lookups are de-duplicated via `_pendingMovies`/`_pendingShows`).
  bool? isWatched(int tmdbId, {required bool isShow}) {
    if (_isTrackerWatched(tmdbId, isShow)) return true;
    final resolved = isShow ? _showsWatched : _moviesWatched;
    if (resolved.containsKey(tmdbId)) return resolved[tmdbId];
    unawaited(_resolve(tmdbId, isShow));
    return null;
  }

  Future<void> _resolve(int tmdbId, bool isShow) async {
    final pending = isShow ? _pendingShows : _pendingMovies;
    if (!pending.add(tmdbId)) return;
    try {
      TmdbLookupClient? client;
      for (final serverId in _multiServer.onlineServerIds) {
        final candidate = _multiServer.getClientForServer(ServerId(serverId));
        if (candidate is TmdbLookupClient) {
          client = candidate as TmdbLookupClient;
          break;
        }
      }
      // No Jellyfin server online (Plex-only server, or offline) — never
      // resolves, which is fine: isWatched keeps returning null (never
      // hides), same as any other unresolved lookup.
      if (client == null) return;
      final match = await client.findByTmdbId(tmdbId, isShow: isShow);
      final resolved = isShow ? _showsWatched : _moviesWatched;
      // A mark made while the lookup ran (or before [isInLibrary] asked) wins over the library's answer.
      resolved.putIfAbsent(tmdbId, () => match?.isWatched ?? false);
      (isShow ? _showsInLibrary : _moviesInLibrary)[tmdbId] = match != null;
      if (!_disposed) notifyListeners();
    } catch (_) {
      // Leave unresolved — not added to the resolved map, so a future call
      // retries rather than permanently caching a failure as "not watched."
    } finally {
      pending.remove(tmdbId);
    }
  }
}

/// Drops everything [DiscoverWatchedCache.isHiddenFromDiscovery] covers
/// (always), plus — when the profile's hide-watched scope covers Discovery
/// (Feature 46; was the global "hide watched content" switch) — items this
/// cache already knows are watched through their library copy.
/// The `overlayRequestStatus`-style
/// shape every Discovery row-building call site already applies its other
/// filters/decorations through. An item with no answer yet (`isWatched`
/// returns `null`) is never hidden; the next rebuild (triggered by the
/// cache's own `notifyListeners` once resolved) will drop it then.
List<DiscoverMediaItem> filterWatchedDiscoverItems(List<DiscoverMediaItem> items, DiscoverWatchedCache cache) {
  final hideAllWatched = hidesWatchedIn(WatchOrigin.discovery, profileId: cache.profileId);
  return items
      .where((item) => !_hiddenInDiscovery(cache, item.tmdbId, item.mediaType == DiscoverMediaKind.tv, hideAllWatched))
      .toList();
}

/// [filterWatchedDiscoverItems] for one title by TMDB id — Feature 47's
/// library rows in a phrase search's "in your library" group.
bool isHiddenInDiscoveryRows(DiscoverWatchedCache cache, int tmdbId, {required bool isShow}) =>
    _hiddenInDiscovery(cache, tmdbId, isShow, hidesWatchedIn(WatchOrigin.discovery, profileId: cache.profileId));

bool _hiddenInDiscovery(DiscoverWatchedCache cache, int tmdbId, bool isShow, bool hideAllWatched) =>
    cache.isHiddenFromDiscovery(tmdbId, isShow: isShow) ||
    (hideAllWatched && cache.isWatched(tmdbId, isShow: isShow) == true);

/// BACKLOG-AA28: Search's Discover results and a cast member's View All keep
/// turned-down and watched titles (they're the way back) unless the profile
/// hides them everywhere — "Not interested" via [hidesNotInterestedEverywhere],
/// watched (library, marked or scrob) when the hide-watched scope covers
/// Discovery.
List<DiscoverMediaItem> filterDiscoverSearchResults(List<DiscoverMediaItem> items, DiscoverWatchedCache cache) {
  final hideNotInterested = hidesNotInterestedEverywhere(profileId: cache.profileId);
  final hideWatched = hidesWatchedIn(WatchOrigin.discovery, profileId: cache.profileId);
  if (!hideNotInterested && !hideWatched) return items;
  return items.where((item) {
    final isShow = item.mediaType == DiscoverMediaKind.tv;
    if (hideNotInterested && cache.isNotInterested(item.tmdbId, isShow: isShow)) return false;
    return !hideWatched || cache.isWatched(item.tmdbId, isShow: isShow) != true;
  }).toList();
}
