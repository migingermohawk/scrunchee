import '../../media/media_item.dart';
import '../../models/comments/unified_comment.dart';
import '../../media/media_server_client.dart';
import '../../models/trackers/tracker_context.dart';
import '../../models/trakt/trakt_ids.dart';
import '../trackers/tracker.dart';
import '../../providers/trakt_comments_provider.dart'
    show TraktCommentActionException, traktValidationMessageForTesting;
import '../trackers/tracker_constants.dart';
import '../trackers/tracker_exceptions.dart';
import '../trackers/tracker_id_resolver.dart';
import '../trackers/tracker_settings.dart';
import 'trakt_constants.dart';
import 'trakt_scrobble_service.dart';
import 'trakt_sync_service.dart';

/// Trakt as a [Tracker] (Feature 41). A thin front over the existing Trakt
/// services, which keep their own sessions (rebound by
/// `TraktAccountProvider`):
/// - watch state → [TraktSyncService.pushResolved] (keeps its retry queue)
/// - live scrobble → [TraktScrobbleService]
/// - rating → [TraktScrobbleService]'s [TrackerRatingSource]
/// Comments read through `CommentsProvider` (login-free) and post through
/// `TraktCommentsProvider`.
class TraktTracker extends TrackerBase
    implements RateableTracker, LiveScrobbler, CommentingTracker, WatchedListTracker {
  static TraktTracker? _instance;
  static TraktTracker get instance => _instance ??= TraktTracker._();
  TraktTracker._();

  TraktSyncService get _sync => TraktSyncService.instance;
  TraktScrobbleService get _scrobble => TraktScrobbleService.instance;

  @override
  String get name => 'trakt';

  @override
  String get displayName => 'Trakt';

  @override
  String get logoAsset => 'assets/trakt_circlemark.svg';

  /// Set by `TraktAccountProvider` when the session's username is known.
  @override
  String? accountLabel;

  @override
  TrackerService get service => TrackerService.trakt;

  @override
  Set<TrackerCapability> get capabilities => TrackerCapability.values.toSet();

  @override
  bool get isConnected => _sync.hasClient;

  /// Trakt takes a bare show id (every aired episode) or a season entry, so
  /// a whole show/season is one call.
  @override
  bool get prefersWholeShow => true;

  @override
  bool get canClearRating => true;

  @override
  bool get receivesLibraryWatchEvents => true;

  @override
  bool supports(TrackerContext ctx) => ctx.external.hasAny;

  /// Feature 42 / BACKLOG-AA34.
  @override
  Future<TrackerWatchedIds> fetchWatchedIds() async {
    final client = _sync.client;
    if (client == null) throw StateError('Trakt is not signed in');
    return client.getWatchedTmdbIds();
  }

  TraktMediaKind _kind(TrackerContext ctx) => switch (ctx.kind) {
    TrackerMediaKind.movie => TraktMediaKind.movie,
    TrackerMediaKind.episode => TraktMediaKind.episode,
    TrackerMediaKind.season => TraktMediaKind.season,
    TrackerMediaKind.show => TraktMediaKind.show,
  };

  Future<void> _push(TraktSyncOp op, TrackerContext ctx) async {
    final sent = await _sync.pushResolved(
      op: op,
      kind: _kind(ctx),
      ids: TraktIds.fromExternal(ctx.external),
      season: ctx.season,
      number: ctx.episodeNumber,
      ratingKey: ctx.ratingKey,
      libraryGlobalKey: ctx.libraryGlobalKey,
    );
    if (!sent) throw TraktQueuedException();
  }

  @override
  Future<void> markWatched(TrackerContext ctx) => _push(TraktSyncOp.add, ctx);

  @override
  Future<void> markUnwatched(TrackerContext ctx) => _push(TraktSyncOp.remove, ctx);

  // Rating
  @override
  Future<int?> getRating(TrackerRatingContext ctx) => _scrobble.getRating(ctx);

  @override
  Future<void> rate(TrackerRatingContext ctx, int score) => _scrobble.rate(ctx, score);

  @override
  Future<void> clearRating(TrackerRatingContext ctx) => _scrobble.clearRating(ctx);

  // Comments — writing needs the signed-in client (reading doesn't).
  @override
  bool get canWriteCommentsNow => _sync.client != null;

  Future<T> _commentCall<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on TrackerApiException catch (e) {
      throw TraktCommentActionException(traktValidationMessageForTesting(e));
    }
  }

  @override
  Future<UnifiedComment> postComment(CommentTarget target, {required String content, required bool spoiler}) {
    final client = _sync.client;
    if (client == null) throw const TraktCommentActionException();
    return _commentCall(() async {
      final traktId = await client.resolveTraktId(TraktIds.fromExternal(target.ids), isShow: target.isShow);
      if (traktId == null) throw const TraktCommentActionException();
      final created = await client.postComment(
        traktId: traktId,
        isShow: target.isShow,
        comment: content,
        spoiler: spoiler,
      );
      return UnifiedComment.fromTrakt(created);
    });
  }

  @override
  Future<void> updateComment(UnifiedComment comment, {required String content, required bool spoiler}) {
    final client = _sync.client;
    if (client == null) throw const TraktCommentActionException();
    return _commentCall(() => client.updateComment(int.parse(comment.id), comment: content, spoiler: spoiler));
  }

  @override
  Future<void> deleteComment(UnifiedComment comment) {
    final client = _sync.client;
    if (client == null) throw const TraktCommentActionException();
    return _commentCall(() => client.deleteComment(int.parse(comment.id)));
  }

  // Live scrobble — TraktScrobbleService checks the Scrobble toggle itself.
  @override
  Future<void> startPlayback(MediaItem metadata, MediaServerClient client, {bool isLive = false}) =>
      _scrobble.startPlayback(metadata, client, isLive: isLive);

  @override
  void updatePosition(Duration position) => _scrobble.updatePosition(position);

  @override
  void updateDuration(Duration duration) => _scrobble.updateDuration(duration);

  @override
  Future<void> pausePlayback() => _scrobble.pausePlayback();

  @override
  Future<void> resumePlayback() => _scrobble.resumePlayback();

  @override
  Future<void> stopPlayback() => _scrobble.stopPlayback();

  @override
  void cancelInFlight() => _scrobble.cancelInFlight();
}

/// The mark couldn't reach Trakt now and is queued for retry — reported as
/// "queued", not failed.
class TraktQueuedException implements Exception {
  @override
  String toString() => 'TraktQueuedException';
}
