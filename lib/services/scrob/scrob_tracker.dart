import 'dart:async';

import 'package:http/http.dart' as http;

import '../../media/media_item.dart';
import '../../models/comments/unified_comment.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../models/trackers/tracker_context.dart';
import '../../utils/app_logger.dart';
import '../settings_service.dart';
import '../trackers/tracker.dart';
import '../trackers/tracker_constants.dart';
import '../trackers/tracker_exceptions.dart';
import '../trackers/tracker_id_resolver.dart';
import '../trackers/tracker_settings.dart';
import 'scrob_capabilities.dart';
import 'scrob_client.dart';

/// scrob as a [Tracker] (Feature 41). Configured, not signed in: each
/// profile has its own base URL + static API key (plugin-synced, BACKLOG-Z2),
/// so a fresh [ScrobClient] is built per call from the active profile's
/// settings — a profile switch needs no rebind.
///
/// Everything is keyed by TMDB id (show-level for episodes/seasons), which is
/// what scrob's own routes take.
class ScrobTracker extends TrackerBase
    implements RateableTracker, LiveScrobbler, CommentingTracker, WatchedListTracker {
  static ScrobTracker? _instance;
  static ScrobTracker get instance => _instance ??= ScrobTracker._();
  ScrobTracker._();

  /// Test seam — replaces the per-call client factory.
  ScrobClient Function()? debugClientFactory;
  http.Client? debugHttpClient;

  /// Heartbeat cadence for live sessions. scrob auto-completes a "playing"
  /// session from wall-clock time since the last heartbeat, so this mostly
  /// keeps its progress bar honest.
  static const Duration heartbeatInterval = Duration(seconds: 30);

  @override
  String get name => 'scrob';

  @override
  String get displayName => 'scrob';

  @override
  String get logoAsset => 'assets/scrob_mark.png';

  @override
  TrackerService get service => TrackerService.scrob;

  @override
  Set<TrackerCapability> get capabilities => TrackerCapability.values.toSet();

  @override
  bool get prefersWholeShow => true;

  @override
  bool get canClearRating => false;

  @override
  String? get accountLabel {
    final username = _read(SettingsService.scrobUsername, SettingsService.scrobUsernameForProfile);
    return username.isEmpty ? null : username;
  }

  String _read(StringPref global, StringPref Function(String) forProfile) {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return '';
    final profileId = TrackerSettings.activeProfileId;
    return settings.read(profileId == null ? global : forProfile(profileId));
  }

  String get _baseUrl => _read(SettingsService.scrobBaseUrl, SettingsService.scrobBaseUrlForProfile);
  String get _apiKey => _read(SettingsService.scrobApiKey, SettingsService.scrobApiKeyForProfile);

  @override
  bool get isConnected => _baseUrl.isNotEmpty && _apiKey.isNotEmpty;

  ScrobClient _newClient() =>
      debugClientFactory?.call() ??
      ScrobClient(baseUrl: _baseUrl, apiKey: _apiKey, username: accountLabel, httpClient: debugHttpClient);

  Future<T> _withClient<T>(Future<T> Function(ScrobClient client) body) async {
    final client = _newClient();
    try {
      return await body(client);
    } finally {
      if (debugClientFactory == null) client.dispose();
    }
  }

  @override
  bool supports(TrackerContext ctx) => ctx.external.tmdb != null;

  /// Feature 42 / BACKLOG-AA34: scrob's own watched list (shows count once
  /// every aired non-special episode is watched).
  @override
  Future<TrackerWatchedIds> fetchWatchedIds() => _withClient((client) async {
    final ids = await client.getWatchedIds();
    return TrackerWatchedIds(movies: {...ids.movies}, shows: {...ids.shows});
  });

  // ---------------------------------------------------------------------
  // Watch state
  // ---------------------------------------------------------------------

  @override
  Future<void> markWatched(TrackerContext ctx) {
    final tmdb = ctx.external.tmdb!;
    final tvdb = ctx.external.tvdb;
    return _withClient(
      (client) => switch (ctx.kind) {
        TrackerMediaKind.movie => client.addToHistory(tmdbId: tmdb, isShow: false),
        TrackerMediaKind.show => client.addToHistory(tmdbId: tmdb, isShow: true, tvdbId: tvdb),
        TrackerMediaKind.season => client.addSeasonToHistory(
          seriesTmdbId: tmdb,
          season: ctx.season!,
          seriesTvdbId: tvdb,
        ),
        TrackerMediaKind.episode => client.addEpisodeToHistory(
          seriesTmdbId: tmdb,
          season: ctx.season!,
          episode: ctx.episodeNumber!,
          seriesTvdbId: tvdb,
        ),
      },
    );
  }

  @override
  Future<void> markUnwatched(TrackerContext ctx) {
    final tmdb = ctx.external.tmdb!;
    return switch (ctx.kind) {
      TrackerMediaKind.movie => _withClient((c) => c.removeFromHistory(tmdbId: tmdb, isShow: false)),
      TrackerMediaKind.show => _withClient((c) => c.removeFromHistory(tmdbId: tmdb, isShow: true)),
      TrackerMediaKind.season => _withClient((c) => c.removeSeasonFromHistory(seriesTmdbId: tmdb, season: ctx.season!)),
      // scrob only removes a single episode by its own TMDB/local id, which a
      // media server doesn't carry.
      TrackerMediaKind.episode => Future.error(
        const TrackerOperationUnsupported(service: TrackerService.scrob, operation: 'unwatch episode'),
      ),
    };
  }

  // ---------------------------------------------------------------------
  // Rating (1-10, same scale as the rating sheet)
  // ---------------------------------------------------------------------

  final Map<String, int?> _ownIdByAccount = {};

  Future<int?> _ownUserId(ScrobClient client) async {
    final key = '$_baseUrl|$_apiKey';
    if (_ownIdByAccount.containsKey(key)) return _ownIdByAccount[key];
    final id = await client.resolveOwnUserId();
    if (id != null) _ownIdByAccount[key] = id;
    return id;
  }

  (int, String, int?) _ratingTarget(TrackerRatingContext ctx) {
    final tmdb = ctx.ids.external.tmdb;
    if (!isConnected || tmdb == null) throw const TrackerRatingUnavailableException('scrob');
    return switch (ctx.kind) {
      MediaKind.movie => (tmdb, 'movie', null),
      MediaKind.show => (tmdb, 'series', null),
      MediaKind.season => (tmdb, 'series', ctx.season),
      _ => throw const TrackerRatingUnavailableException('scrob'),
    };
  }

  @override
  Future<int?> getRating(TrackerRatingContext ctx) {
    final (tmdb, mediaType, season) = _ratingTarget(ctx);
    return _withClient((client) async {
      final ownId = await _ownUserId(client);
      if (ownId == null) throw const TrackerRatingUnavailableException('scrob');
      final rating = await client.getUserRating(
        userId: ownId,
        tmdbId: tmdb,
        mediaType: mediaType,
        seasonNumber: season,
      );
      final score = rating?.rating.round();
      return score != null && score > 0 ? score.clamp(1, 10).toInt() : null;
    });
  }

  @override
  Future<void> rate(TrackerRatingContext ctx, int score) {
    final (tmdb, mediaType, season) = _ratingTarget(ctx);
    return _withClient(
      (client) => client.submitRating(
        tmdbId: tmdb,
        mediaType: mediaType,
        rating: score.clamp(1, 10).toDouble(),
        seasonNumber: season,
      ),
    );
  }

  @override
  Future<void> clearRating(TrackerRatingContext ctx) =>
      Future.error(const TrackerOperationUnsupported(service: TrackerService.scrob, operation: 'clear rating'));

  // ---------------------------------------------------------------------
  // Comments (API key covers writing too)
  // ---------------------------------------------------------------------

  @override
  bool get canWriteCommentsNow =>
      isConnected && ScrobCapabilities.instance.isSupported(_baseUrl, ScrobFeature.commentWrite);

  @override
  Future<UnifiedComment> postComment(CommentTarget target, {required String content, required bool spoiler}) {
    final tmdb = target.ids.tmdb;
    if (tmdb == null) {
      return Future.error(
        const TrackerOperationUnsupported(service: TrackerService.scrob, operation: 'comment without TMDB id'),
      );
    }
    return _withClient((client) async {
      final created = await client.postComment(
        mediaType: target.isShow ? 'series' : 'movie',
        tmdbId: tmdb,
        seasonNumber: target.seasonNumber,
        episodeNumber: target.episodeNumber,
        content: content,
        isSpoiler: spoiler,
      );
      return UnifiedComment.fromScrob(created);
    });
  }

  @override
  Future<void> updateComment(UnifiedComment comment, {required String content, required bool spoiler}) =>
      _withClient((c) => c.updateComment(commentId: int.parse(comment.id), content: content, isSpoiler: spoiler));

  @override
  Future<void> deleteComment(UnifiedComment comment) => _withClient((c) => c.deleteComment(int.parse(comment.id)));

  // ---------------------------------------------------------------------
  // Live scrobble (scrob's manual-session routes)
  // ---------------------------------------------------------------------

  String? _sessionKey;
  ScrobClient? _sessionClient;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _threshold = TrackerConstants.watchedThresholdPercent / 100;
  bool _playing = false;
  DateTime? _lastHeartbeat;
  int _generation = 0;

  @override
  Future<void> startPlayback(MediaItem metadata, MediaServerClient client, {bool isLive = false}) async {
    cancelInFlight();
    if (isLive || !canScrobble || !shouldScrobbleForLibrary(metadata.libraryGlobalKey)) return;
    final kind = metadata.kind;
    if (kind != MediaKind.movie && kind != MediaKind.episode) return;
    final generation = ++_generation;
    try {
      final resolver = TrackerIdResolver(client);
      final ids = kind == MediaKind.movie
          ? await resolver.resolveForMovie(metadata.id)
          : await resolver.resolveShowForEpisode(metadata);
      final tmdb = ids?.external.tmdb;
      if (tmdb == null || generation != _generation) return;
      final scrob = _newClient();
      final key = kind == MediaKind.movie
          ? await scrob.startSession(mediaType: 'movie', tmdbId: tmdb, title: metadata.title)
          : await scrob.startSession(
              mediaType: 'episode',
              showTmdbId: tmdb,
              season: metadata.parentIndex,
              episode: metadata.index,
              title: metadata.title,
            );
      if (generation != _generation || key == null) {
        if (debugClientFactory == null) scrob.dispose();
        return;
      }
      _sessionClient = scrob;
      _sessionKey = key;
      _threshold = client.watchedThreshold;
      _playing = true;
      _lastHeartbeat = DateTime.now();
      appLogger.d('scrob: session started ($key)');
    } catch (e) {
      appLogger.d('scrob: session start failed for ${metadata.id}', error: e);
    }
  }

  @override
  void updatePosition(Duration position) {
    _position = position;
    final last = _lastHeartbeat;
    if (_sessionKey == null || !_playing || last == null) return;
    if (DateTime.now().difference(last) < heartbeatInterval) return;
    unawaited(_heartbeat());
  }

  @override
  void updateDuration(Duration duration) => _duration = duration;

  Future<void> _heartbeat() async {
    final key = _sessionKey;
    final scrob = _sessionClient;
    if (key == null || scrob == null) return;
    _lastHeartbeat = DateTime.now();
    try {
      await scrob.updateSession(key, progressSeconds: _position.inSeconds, playing: _playing);
    } catch (e) {
      appLogger.d('scrob: heartbeat failed', error: e);
    }
  }

  @override
  Future<void> pausePlayback() async {
    if (_sessionKey == null || !_playing) return;
    _playing = false;
    await _heartbeat();
  }

  @override
  Future<void> resumePlayback() async {
    if (_sessionKey == null || _playing) return;
    _playing = true;
    await _heartbeat();
  }

  @override
  Future<void> stopPlayback() async {
    final key = _sessionKey;
    final scrob = _sessionClient;
    final crossed = _duration.inMilliseconds > 0 && _position.inMilliseconds / _duration.inMilliseconds >= _threshold;
    _clearSession(dispose: false);
    if (key == null || scrob == null) return;
    try {
      if (crossed) {
        await scrob.completeSession(key);
      } else {
        await scrob.discardSession(key);
      }
      appLogger.d('scrob: session ${crossed ? 'completed' : 'discarded'} ($key)');
    } catch (e) {
      appLogger.d('scrob: session stop failed', error: e);
    } finally {
      if (debugClientFactory == null) scrob.dispose();
    }
  }

  /// Abandons the in-flight session (profile switch). It's discarded on
  /// scrob too: a "playing" session scrob stops hearing from is otherwise
  /// auto-completed as watched once its runtime elapses
  /// (`auto_complete_manual_sessions`).
  @override
  void cancelInFlight() {
    _generation++;
    final key = _sessionKey;
    final scrob = _sessionClient;
    _clearSession(dispose: false);
    if (key == null || scrob == null) return;
    unawaited(
      scrob
          .discardSession(key)
          .catchError((Object e) => appLogger.d('scrob: session discard failed', error: e))
          .whenComplete(() {
            if (debugClientFactory == null) scrob.dispose();
          }),
    );
  }

  void _clearSession({required bool dispose}) {
    if (dispose && debugClientFactory == null) _sessionClient?.dispose();
    _sessionKey = null;
    _sessionClient = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _playing = false;
    _lastHeartbeat = null;
  }
}
