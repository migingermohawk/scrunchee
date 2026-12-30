import 'dart:async';

import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../models/trackers/tracker_context.dart';
import '../../utils/app_logger.dart';
import 'tracker.dart';
import 'tracker_constants.dart';
import 'tracker_id_resolver.dart';
import 'tracker_registry.dart';

/// The player's single entry point to every tracker (Feature 41).
///
/// - [LiveScrobbler] trackers (Trakt, scrob) get the player's lifecycle
///   forwarded as-is and resolve their own ids.
/// - [ThresholdScrobbler] trackers (Simkl) are marked watched exactly once
///   when progress crosses the watched threshold, with a safety-net fire on
///   stop if the crossing was missed (e.g. user stopped between ticks).
///
/// Each only runs while its Scrobble toggle is on (`Tracker.canScrobble`).
/// Also builds [TrackerContext]s from server items for `WatchStateService`.
class TrackerCoordinator {
  static TrackerCoordinator? _instance;
  static TrackerCoordinator get instance => _instance ??= TrackerCoordinator._();

  TrackerCoordinator._();

  List<Tracker> get _trackers => TrackerRegistry.all;

  Iterable<LiveScrobbler> get _liveScrobblers =>
      _trackers.where((t) => t is LiveScrobbler && t.canScrobble).cast<LiveScrobbler>();

  Iterable<Tracker> get _thresholdTrackers => _trackers.where((t) => t is ThresholdScrobbler);

  /// Live scrobblers that got this playback's start — the rest of the
  /// lifecycle only goes to them, so a toggle flipped mid-playback can't
  /// send a stop without a start.
  final List<LiveScrobbler> _startedLive = [];

  /// Resolver persists across episode swaps so back-to-back episodes of the
  /// same show reuse the cached IDs. Cleared only on profile switch.
  TrackerIdResolver? _resolver;
  String? _resolverClientKey;
  String? _activeLibraryGlobalKey;

  TrackerContext? _ctx;
  Duration _duration = Duration.zero;
  Duration _lastPosition = Duration.zero;
  bool _thresholdCrossed = false;

  /// Seed used before [startPlayback] captures the server's threshold; never
  /// actually consulted (a crossing is only evaluated once `_ctx` is set,
  /// after the client value is assigned).
  static const double _fallbackWatchedThreshold = TrackerConstants.watchedThresholdPercent / 100.0;

  /// Captured from the active server client in [startPlayback]; trackers mark
  /// watched once progress crosses it (Plex's `LibraryVideoPlayedThreshold`,
  /// Jellyfin's fixed 0.9). Mirrors [PlaybackProgressTracker]'s local-marking
  /// path so trackers and the server stay in lock-step.
  double _watchedThreshold = _fallbackWatchedThreshold;

  Future<void> initialize() async {
    await Future.wait(_trackers.map((t) => t.initialize()));
  }

  Future<void> startPlayback(MediaItem metadata, MediaServerClient client, {bool isLive = false}) async {
    _startedLive.clear();
    if (!isLive) {
      for (final live in _liveScrobblers) {
        _startedLive.add(live);
        unawaited(_guard('startPlayback', () => live.startPlayback(metadata, client, isLive: isLive)));
      }
    }

    if (isLive) return;
    final mediaType = metadata.kind;
    if (mediaType != MediaKind.movie && mediaType != MediaKind.episode) return;
    final libraryGlobalKey = metadata.libraryGlobalKey;
    if (!_hasActiveThresholdTrackerForLibrary(libraryGlobalKey)) {
      _reset();
      return;
    }

    _activeLibraryGlobalKey = libraryGlobalKey;
    final clientKey = client.cacheServerId;
    if (_resolver == null || _resolverClientKey != clientKey) {
      _resolver?.clearCache();
      _resolver = newResolver(client);
      _resolverClientKey = clientKey;
    }
    final ctx = await buildContext(metadata, _resolver!);
    if (ctx == null) {
      appLogger.d('Trackers: no external IDs for ${metadata.id}');
      _reset();
      return;
    }
    _reset();
    _ctx = ctx;
    _watchedThreshold = client.watchedThreshold;
  }

  Future<void> _guard(String op, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      appLogger.d('Trackers: live $op failed', error: e);
    }
  }

  bool _hasActiveThresholdTrackerForLibrary(String? libraryGlobalKey) =>
      _thresholdTrackers.any((t) => t.canScrobble && t.shouldScrobbleForLibrary(libraryGlobalKey));

  TrackerIdResolver newResolver(MediaServerClient client) => TrackerIdResolver(client);

  Future<void> pausePlayback() async {
    for (final live in _startedLive) {
      await _guard('pausePlayback', live.pausePlayback);
    }
  }

  Future<void> resumePlayback() async {
    for (final live in _startedLive) {
      await _guard('resumePlayback', live.resumePlayback);
    }
  }

  Future<void> stopPlayback() async {
    final started = List.of(_startedLive);
    _startedLive.clear();
    await Future.wait(started.map((live) => _guard('stopPlayback', live.stopPlayback)));

    final ctx = _ctx;
    if (ctx == null) {
      _reset();
      return;
    }
    // Safety net: fire if we passed the threshold but missed the tick.
    if (!_thresholdCrossed && _crossed(_duration, _lastPosition)) {
      await _dispatchThresholdMark(ctx);
    }
    _reset();
  }

  void updatePosition(Duration position) {
    for (final live in _startedLive) {
      live.updatePosition(position);
    }
    _lastPosition = position;
    final ctx = _ctx;
    if (ctx == null || _thresholdCrossed) return;
    if (!_crossed(_duration, position)) return;
    _thresholdCrossed = true;
    unawaited(_dispatchThresholdMark(ctx));
  }

  void updateDuration(Duration duration) {
    for (final live in _startedLive) {
      live.updateDuration(duration);
    }
    if (duration == _duration) return;
    _duration = duration;
  }

  /// Called on profile switch — drops in-flight state across all trackers
  /// and invalidates the resolver so a fresh server client is used.
  void cancelInFlight() {
    for (final t in _trackers) {
      if (t is LiveScrobbler) (t as LiveScrobbler).cancelInFlight();
    }
    _startedLive.clear();
    _reset();
    _resolver?.clearCache();
    _resolver = null;
    _resolverClientKey = null;
  }

  /// Drop the resolver's ID cache without touching in-flight playback state.
  /// Called after a tracker is connected/disconnected.
  void invalidateResolverCache() => _resolver?.clearCache();

  void _reset() {
    _ctx = null;
    _activeLibraryGlobalKey = null;
    _duration = Duration.zero;
    _lastPosition = Duration.zero;
    _thresholdCrossed = false;
    _watchedThreshold = _fallbackWatchedThreshold;
  }

  bool _crossed(Duration duration, Duration position) {
    final dMs = duration.inMilliseconds;
    if (dMs == 0) return false;
    return position.inMilliseconds / dMs >= _watchedThreshold;
  }

  Future<void> _dispatchThresholdMark(TrackerContext ctx) async {
    final active = _thresholdTrackers.where((t) => t.canScrobble && t.shouldScrobbleForLibrary(ctx.libraryGlobalKey));
    await Future.wait(
      active.map((t) async {
        try {
          await t.markWatched(ctx);
        } catch (e) {
          appLogger.d('${t.name}: markWatched failed', error: e);
        }
      }),
    );
  }

  /// Ids for a server item: movies by their own ids; episodes, seasons and
  /// shows by the show's ids (plus season/episode numbers).
  Future<TrackerContext?> buildContext(MediaItem metadata, TrackerIdResolver resolver) async {
    final libraryKey = metadata.libraryGlobalKey;

    switch (metadata.kind) {
      case MediaKind.movie:
        final ids = await resolver.resolveForMovie(metadata.id);
        if (ids == null) return null;
        return TrackerContext.movie(external: ids.external, ratingKey: metadata.id, libraryGlobalKey: libraryKey);
      case MediaKind.show:
      case MediaKind.season:
        // Same show-level id lookup the rating sheet uses.
        final rating = await resolver.resolveForRating(metadata);
        if (rating == null || !rating.ids.external.hasAny) return null;
        final season = rating.season;
        return season == null
            ? TrackerContext.show(external: rating.ids.external, ratingKey: metadata.id, libraryGlobalKey: libraryKey)
            : TrackerContext.season(
                external: rating.ids.external,
                ratingKey: metadata.id,
                libraryGlobalKey: libraryKey,
                season: season,
              );
      default:
        break;
    }

    final season = metadata.parentIndex;
    final number = metadata.index;
    if (season == null || number == null) return null;

    final ids = await resolver.resolveShowForEpisode(metadata);
    if (ids == null) return null;
    return TrackerContext.episode(
      external: ids.external,
      ratingKey: metadata.id,
      libraryGlobalKey: libraryKey,
      season: season,
      episodeNumber: number,
    );
  }
}
