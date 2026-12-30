import 'dart:async';

import 'package:flutter/foundation.dart';

import '../media/discover_media_item.dart';
import '../mixins/disposable_change_notifier_mixin.dart';
import '../services/settings_service.dart';
import '../services/watch_state/watch_state_service.dart';
import '../services/trakt/trakt_client.dart';
import '../utils/future_extensions.dart';
import '../utils/app_logger.dart';
import 'seerr_provider.dart';
import 'trakt_account_provider.dart';

/// Owns the active profile's Trakt-powered "{Name} Recommendations" data
/// (BACKLOG-U1) — resolved through Seerr so each recommendation gets a real
/// poster, overview, and request/availability status, since Trakt's own API
/// carries no artwork.
///
/// Depends on both [TraktAccountProvider] and [SeerrProvider] via
/// [onDependenciesChanged], wired from a `ChangeNotifierProxyProvider2` in
/// `profile_session_screen.dart`. Both must be connected/configured, and
/// the [SettingsService.showTraktRecommendations] toggle must be on, for
/// [isAvailable] to be true — see [BACKLOG-U1]'s note on why Seerr is
/// load-bearing for rendering, not just the request bridge.
class TraktRecommendationsProvider extends ChangeNotifier with DisposableChangeNotifierMixin {
  /// Each item is its own HTTP round-trip through Seerr — capped well below
  /// Trakt's own list size so a profile with a long recommendation list
  /// doesn't resolve dozens of detail calls just to show one row.
  static const _maxItemsPerType = 15;

  TraktAccountProvider? _traktAccount;
  SeerrProvider? _seerr;

  TraktRecommendationsProvider() {
    _marksSubscription;
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  List<DiscoverMediaItem> _movies = const [];
  List<DiscoverMediaItem> get movies => _movies;

  List<DiscoverMediaItem> _tv = const [];
  List<DiscoverMediaItem> get tv => _tv;

  bool get isAvailable =>
      (_traktAccount?.isConnected ?? false) &&
      (_seerr?.isConfigured ?? false) &&
      SettingsService.instance.read(SettingsService.showTraktRecommendations);

  int _fetchGeneration = 0;

  /// Tracks `isAvailable` as of the *last* time we checked — deliberately a
  /// separate field, not re-derived from `_traktAccount`/`_seerr` at call
  /// time. Those are shared, long-lived `ChangeNotifier`s: by the time
  /// either fires `notifyListeners()`, its own state has *already* mutated,
  /// so re-reading `isAvailable` "before" the assignment below is not
  /// actually a before/after comparison — it's the same live getter read
  /// twice, both times seeing the post-mutation value. That silently broke
  /// cold-start refetching (BACKLOG-U1 follow-up, 2026-09-01): a fresh app
  /// launch with Trakt/Seerr both already connected and the toggle already
  /// on never populated the row until the user manually flipped the toggle
  /// off and on again (which works because [onToggleChanged] checks
  /// `isAvailable` directly, with no before/after comparison to get wrong).
  bool _lastKnownAvailable = false;

  /// Called from the `ChangeNotifierProxyProvider2.update` callback whenever
  /// either dependency notifies. Only triggers a refetch when the combined
  /// "should be showing something" state flips false→true — an unrelated
  /// notifyListeners from either sibling (e.g. Seerr's own trending-row
  /// refresh) must not retrigger this.
  void onDependenciesChanged(TraktAccountProvider traktAccount, SeerrProvider seerr) {
    _traktAccount = traktAccount;
    _seerr = seerr;
    _applyAvailability();
  }

  /// Call after the toggle itself changes — `onDependenciesChanged` alone
  /// won't fire, since flipping a settings pref doesn't notify either
  /// dependency's ChangeNotifier.
  void onToggleChanged() => _applyAvailability();

  void _applyAvailability() {
    final nowAvailable = isAvailable;
    if (nowAvailable && !_lastKnownAvailable) {
      unawaited(refresh());
    } else if (!nowAvailable && (_movies.isNotEmpty || _tv.isNotEmpty)) {
      _movies = const [];
      _tv = const [];
      safeNotifyListeners();
    }
    _lastKnownAvailable = nowAvailable;
  }

  Future<void> refresh() async {
    if (!isAvailable) return;
    final client = _traktAccount!.buildReadOnlyClient();
    final seerr = _seerr;
    if (client == null || seerr == null) return;
    final generation = ++_fetchGeneration;
    _isLoading = true;
    safeNotifyListeners();
    try {
      final results = await Future.wait([
        _resolve(client, seerr, isMovie: true, generation: generation),
        _resolve(client, seerr, isMovie: false, generation: generation),
      ]);
      if (generation != _fetchGeneration) return;
      _movies = results[0];
      _tv = results[1];
    } catch (e, st) {
      appLogger.w('TraktRecommendationsProvider: refresh failed', error: e, stackTrace: st);
    } finally {
      client.dispose();
      if (generation == _fetchGeneration) {
        _isLoading = false;
        safeNotifyListeners();
      }
    }
  }

  /// Feature 41: marks go through `WatchStateService` now (every tracker,
  /// not Trakt only); this just drops a title from the row once it's been
  /// marked watched anywhere in the app — it's neither unowned nor unseen any
  /// more. Unmarking doesn't re-insert it: Trakt's own engine decides what to
  /// suggest, and the next [refresh] reflects that.
  late final StreamSubscription<WatchMark> _marksSubscription = WatchStateService.instance.marks.listen(_onMark);

  void _onMark(WatchMark mark) {
    if (!mark.watched) return;
    final kind = mark.isShow ? DiscoverMediaKind.tv : DiscoverMediaKind.movie;
    bool keep(DiscoverMediaItem i) => i.tmdbId != mark.tmdbId || i.mediaType != kind;
    final movies = _movies.where(keep).toList();
    final tv = _tv.where(keep).toList();
    if (movies.length == _movies.length && tv.length == _tv.length) return;
    _movies = movies;
    _tv = tv;
    safeNotifyListeners();
  }

  @override
  void dispose() {
    unawaited(_marksSubscription.cancel());
    super.dispose();
  }

  Future<List<DiscoverMediaItem>> _resolve(
    TraktClient client,
    SeerrProvider seerr, {
    required bool isMovie,
    required int generation,
  }) async {
    final recommendations = isMovie ? await client.getMovieRecommendations() : await client.getShowRecommendations();
    final tmdbIds = [
      for (final rec in recommendations)
        if (rec.ids.tmdb case final tmdbId?) tmdbId,
    ];
    // Look titles up a few at a time rather than one after another: the row
    // waited for every round trip in turn (E7 review). Order is kept.
    return collectInBatches(
      tmdbIds,
      concurrency: _lookupConcurrency,
      lookup: (tmdbId) => _requestable(seerr, tmdbId, isMovie: isMovie),
      limit: _maxItemsPerType,
      isCancelled: () => generation != _fetchGeneration,
    );
  }

  static const _lookupConcurrency = 4;

  /// The title from Seerr, or null when it is already on the server (watched
  /// or not: recommending it defeats the point; `available` and
  /// `partiallyAvailable` both mean a real library match) or the lookup fails.
  Future<DiscoverMediaItem?> _requestable(SeerrProvider seerr, int tmdbId, {required bool isMovie}) async {
    try {
      final detail = isMovie ? await seerr.getMovieDetail(tmdbId) : await seerr.getTvDetail(tmdbId);
      if (detail == null) return null;
      final status = detail.item.requestStatus;
      if (status == RequestStatus.available || status == RequestStatus.partiallyAvailable) return null;
      return detail.item.copyWith(source: DiscoverSource.traktRecommendation);
    } catch (e) {
      appLogger.d('TraktRecommendationsProvider: failed to resolve tmdb=$tmdbId', error: e);
      return null;
    }
  }
}
