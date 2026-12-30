import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../media/discover_media_item.dart';
import '../../media/media_item.dart';
import '../../mixins/disposable_change_notifier_mixin.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../utils/app_logger.dart';
import '../search/library_theme_search.dart';
import '../search/theme_search.dart';
import 'seasons.dart';

/// One active season's titles: what the library holds, and what Discover
/// has to request. Movies and TV interleaved, most popular first.
class SeasonalTitles {
  final Season season;

  /// The library's own copies — Seerr's "in your library" titles first (TMDB
  /// popularity order), then anything only the server's tags or
  /// collections matched.
  final List<MediaItem> library;

  /// Discover titles not in the library, through Seerr's restrictions (X4
  /// rating cap + excluded genres). Watched / Not interested hiding is left
  /// to the rows, which watch the shared `DiscoverWatchedCache`.
  final List<DiscoverMediaItem> toRequest;

  const SeasonalTitles(this.season, {this.library = const [], this.toRequest = const []});
}

/// Feature 48 / BACKLOG-AA31: the active profile's seasonal titles, shared
/// by Home's two rows per season and Discover Movies/TV's seasonal rails —
/// one fetch per season per day serves all of them.
///
/// Refetches only when what it would fetch changes: the day (a season can
/// start or end), the active seasons, Seerr's signed-in client, or the
/// online servers (see [_fetchedServers]) — or, rate-limited, when Seerr
/// found nothing last time (see [_seerrMissed]). Callers poke [ensureFresh] when
/// they show (a settings change — Seasonal rows switched on, a new season
/// list synced — lives on no notifier this depends on).
class SeasonalContentProvider extends ChangeNotifier with DisposableChangeNotifierMixin {
  SeasonalContentProvider({String? profileId, DateTime Function()? clock})
    : _profileId = profileId,
      _clock = clock ?? DateTime.now;

  final String? _profileId;
  final DateTime Function() _clock;
  SeerrProvider? _seerr;
  MultiServerProvider? _multiServer;

  List<SeasonalTitles> _titles = const [];

  /// Every active season, most recently started first, with whatever was
  /// found for it (seasons with nothing found are left out).
  List<SeasonalTitles> get titles => _titles;

  Object? _fetchedFor;

  /// Every server the current titles have been fetched with. A server
  /// dropping out and reconnecting (or a timeout read as one) must not
  /// refetch or empty the rows — user report 2026-10-16, log #137: that
  /// looped every ~15s, each reconnect reloading Home. Only a server the
  /// titles haven't seen yet triggers a refetch.
  Set<String> _fetchedServers = const {};
  int _generation = 0;

  /// Seerr was signed in for the last fetch but a season's Discover search
  /// came back with nothing (a timeout, or Seerr still settling at startup).
  /// Before log #137's fix the reconnect loop refetched and hid this; with
  /// one fetch per day the "to request" rows stayed missing all day (user
  /// report 2026-10-16, Halloween and Christmas). Retried on the next
  /// [ensureFresh] after [_seerrRetryAfter], at most [_seerrMaxRetries] times
  /// a day, so a season with genuinely nothing can't loop.
  bool _seerrMissed = false;
  DateTime? _lastFetchAt;
  int _seerrRetries = 0;
  static const _seerrRetryAfter = Duration(minutes: 1);
  static const _seerrMaxRetries = 5;
  Timer? _seerrRetryTimer;
  static const _halfTimeout = Duration(seconds: 40);

  void onDependenciesChanged(SeerrProvider seerr, MultiServerProvider multiServer) {
    _seerr = seerr;
    _multiServer = multiServer;
    ensureFresh();
  }

  /// The season whose effect plays right now, or null when effects are off
  /// or no season is on. Read live — no fetch involved.
  Season? get effectSeason {
    if (!seasonalEffectsOn(profileId: _profileId)) return null;
    final active = activeSeasonWindows(now: _clock(), profileId: _profileId);
    return active.isEmpty ? null : active.first.season;
  }

  /// Fetch if the inputs changed since the last fetch — a new day, other
  /// seasons, Seerr set up, or a server the titles haven't seen yet;
  /// otherwise nothing.
  void ensureFresh() {
    final key = _fetchKey();
    final online = {...?_multiServer?.onlineServerIds};
    final retrySeerr = seasonalSeerrRetryDue(
      missed: _seerrMissed && key == _fetchedFor,
      retries: _seerrRetries,
      maxRetries: _seerrMaxRetries,
      lastFetchAt: _lastFetchAt,
      now: _clock(),
      retryAfter: _seerrRetryAfter,
    );
    if (!retrySeerr &&
        !seasonalNeedsFetch(key: key, fetchedFor: _fetchedFor, online: online, fetchedServers: _fetchedServers)) {
      return;
    }
    if (key != _fetchedFor) {
      _seerrRetries = 0;
    } else if (retrySeerr) {
      _seerrRetries++;
      appLogger.i('SeasonalContentProvider: retrying Seerr (nothing to request last time, retry $_seerrRetries)');
    }
    _seerrMissed = false;
    _lastFetchAt = _clock();
    _fetchedServers = key == _fetchedFor ? {..._fetchedServers, ...online} : online;
    _fetchedFor = key;
    // Called from provider updates and initState, mid-build: notify later.
    scheduleMicrotask(() => unawaited(_fetch()));
  }

  /// Force a refetch (Home's pull-to-refresh).
  Future<void> refresh() {
    _fetchedFor = _fetchKey();
    _fetchedServers = {...?_multiServer?.onlineServerIds};
    _seerrMissed = false;
    _lastFetchAt = _clock();
    return _fetch();
  }

  Object _fetchKey() {
    final now = _clock();
    final seasons = seasonalRowsOn(profileId: _profileId)
        ? [for (final w in activeSeasonWindows(now: now, profileId: _profileId)) w.season]
        : const <Season>[];
    // The client itself, not just isConfigured: that stays true through a
    // failed sign-in (no client) and a later successful one, which must
    // refetch.
    return (now.year, now.month, now.day, seasons.join(','), _seerr?.client);
  }

  Future<void> _fetch() async {
    final generation = ++_generation;
    final seasons = seasonalRowsOn(profileId: _profileId)
        ? [for (final w in activeSeasonWindows(now: _clock(), profileId: _profileId)) w.season]
        : const <Season>[];
    if (seasons.isEmpty) {
      if (_titles.isNotEmpty) {
        _titles = const [];
        safeNotifyListeners();
      }
      return;
    }
    final results = await Future.wait(seasons.map(_fetchSeason));
    if (generation != _generation || isDisposed) return;
    final seerrSignedIn = _seerr?.client != null;
    if (seerrSignedIn && results.any((r) => r.toRequest.isEmpty)) {
      _seerrMissed = true;
      _seerrRetryTimer?.cancel();
      if (_seerrRetries < _seerrMaxRetries) _seerrRetryTimer = Timer(_seerrRetryAfter, ensureFresh);
    }
    final titles = keepSeasonalTitles(previous: _titles, fetched: results);
    // A retry that found the same titles: don't rebuild Home for nothing.
    if (_signature(titles) == _signature(_titles)) return;
    _titles = titles;
    safeNotifyListeners();
  }

  static String _signature(List<SeasonalTitles> titles) => [
    for (final t in titles) ...[
      t.season.key,
      for (final i in t.library) i.globalKey,
      '|',
      for (final i in t.toRequest) '${i.mediaType.name}:${i.tmdbId}',
    ],
  ].join(',');

  @override
  void dispose() {
    _seerrRetryTimer?.cancel();
    super.dispose();
  }

  Future<SeasonalTitles> _fetchSeason(Season season) async {
    final query = season.query();
    final seerr = _seerr;
    final multiServer = _multiServer;
    try {
      // Each half has its own time limit: one stuck request must not hold
      // every season's rows (and the retry) back indefinitely.
      final (theme, library) = await (
        seerr != null && seerr.client != null
            ? seerr
                  .searchTheme(query)
                  .timeout(
                    _halfTimeout,
                    onTimeout: () {
                      appLogger.w('SeasonalContentProvider: ${season.key} Seerr search timed out');
                      return ThemeSearchResult.empty(query);
                    },
                  )
            : Future.value(null),
        multiServer == null
            ? Future.value(LibraryThemeResult.empty)
            : searchLibraryTheme(multiServer, query, includeCollections: false).timeout(
                _halfTimeout,
                onTimeout: () {
                  appLogger.w('SeasonalContentProvider: ${season.key} library search timed out');
                  return LibraryThemeResult.empty;
                },
              ),
      ).wait;
      final copies = theme == null || multiServer == null
          ? const <MediaItem>[]
          : (await resolveLibraryCopies(multiServer, theme.inLibrary).timeout(
              _halfTimeout,
              onTimeout: () {
                appLogger.w('SeasonalContentProvider: ${season.key} library copies timed out');
                return (const <MediaItem>[], theme.inLibrary);
              },
            )).$1;
      appLogger.i(
        'SeasonalContentProvider: ${season.key} — Seerr in library ${theme?.inLibrary.length ?? '-'} '
        '(copies found ${copies.length}), to request ${theme?.toRequest.length ?? '-'}, '
        'library tagged ${library.tagged.length}, collections ${library.collections.length}, '
        'servers ${multiServer?.onlineServerIds.length ?? 0}',
      );
      return SeasonalTitles(
        season,
        library: mergeSeasonalLibrary(copies, library),
        toRequest: theme?.toRequest ?? const [],
      );
    } catch (e, st) {
      appLogger.w('SeasonalContentProvider: ${season.key} fetch failed', error: e, stackTrace: st);
      return SeasonalTitles(season);
    }
  }
}

/// Whether [SeasonalContentProvider] should fetch: its inputs ([key]) changed
/// since the last fetch, or a server is online that the titles weren't
/// fetched with. A server going offline never counts.
@visibleForTesting
bool seasonalNeedsFetch({
  required Object key,
  required Object? fetchedFor,
  required Set<String> online,
  required Set<String> fetchedServers,
}) => key != fetchedFor || online.difference(fetchedServers).isNotEmpty;

/// Whether a Seerr search that found nothing last time is due another try:
/// [missed], under [maxRetries], and [retryAfter] since the last fetch.
@visibleForTesting
bool seasonalSeerrRetryDue({
  required bool missed,
  required int retries,
  required int maxRetries,
  required DateTime? lastFetchAt,
  required DateTime now,
  required Duration retryAfter,
}) => missed && retries < maxRetries && (lastFetchAt == null || now.difference(lastFetchAt) >= retryAfter);

/// The fetched seasons (those with anything found), each half kept from
/// [previous] when this fetch came back empty for it — a timeout or a
/// server/Seerr hiccup mid-day must not take a row away that was showing.
/// A season no longer fetched (it ended) is dropped.
@visibleForTesting
List<SeasonalTitles> keepSeasonalTitles({
  required List<SeasonalTitles> previous,
  required List<SeasonalTitles> fetched,
}) {
  final before = {for (final p in previous) p.season: p};
  return [
    for (final r in fetched)
      if (SeasonalTitles(
            r.season,
            library: r.library.isEmpty ? before[r.season]?.library ?? const [] : r.library,
            toRequest: r.toRequest.isEmpty ? before[r.season]?.toRequest ?? const [] : r.toRequest,
          )
          case final kept when kept.library.isNotEmpty || kept.toRequest.isNotEmpty)
        kept,
  ];
}

/// Seerr's library copies first (popularity order), then tagged titles,
/// then collection titles — each title once: by TMDB id where it has one, so
/// the same film in two libraries (Kids Movies and Movies) or as two
/// versions shows once, otherwise by server item.
@visibleForTesting
List<MediaItem> mergeSeasonalLibrary(List<MediaItem> copies, LibraryThemeResult library) {
  final seen = <Object>{};
  return [
    for (final item in [...copies, ...library.tagged, for (final c in library.collections) ...c.items])
      if (seen.add(switch (libraryItemTmdbId(item)) {
        final tmdb? => (item.kind, tmdb),
        null => item.globalKey,
      }))
        item,
  ];
}
