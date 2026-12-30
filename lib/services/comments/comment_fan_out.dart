import '../../media/media_kind.dart';
import '../../models/comments/unified_comment.dart';
import '../../utils/app_logger.dart';
import '../trackers/tracker.dart';
import '../trackers/tracker_constants.dart';
import '../trackers/tracker_id_resolver.dart';
import '../trackers/tracker_registry.dart';

/// One tracker's part of posting a comment.
class CommentPostOutcome {
  final String displayName;
  final UnifiedComment? created;
  final Object? error;

  const CommentPostOutcome(this.displayName, {this.created, this.error});

  bool get ok => created != null;
}

/// Comment writes for the tracker framework (Feature 41): a new comment goes
/// to every tracker with Post comments on; edits and deletes go to the
/// tracker the comment lives on.
class CommentFanOut {
  CommentFanOut._();

  static List<Tracker> Function()? debugTrackers;

  static List<Tracker> get _all => debugTrackers?.call() ?? TrackerRegistry.all;

  /// Trackers a new comment would be posted to right now.
  static List<Tracker> writers() =>
      _all.where((t) => t is TrackerBase && t.canPostComments && t is CommentingTracker).toList();

  /// Trackers a rating picked in the composer would go to.
  static List<RateableTracker> raters() => [
    for (final t in _all)
      if (t is TrackerBase && t.canRate && t is RateableTracker) t as RateableTracker,
  ];

  static TrackerService? serviceFor(CommentSource source) => switch (source) {
    CommentSource.trakt => TrackerService.trakt,
    CommentSource.scrob => TrackerService.scrob,
    CommentSource.tmdb => null,
  };

  /// The tracker that owns [comment], when it can still be written to.
  static CommentingTracker? ownerOf(UnifiedComment comment) {
    final service = serviceFor(comment.source);
    if (service == null) return null;
    final tracker = _all.where((t) => t.service == service).firstOrNull;
    if (tracker is! CommentingTracker) return null;
    final commenting = tracker as CommentingTracker;
    return commenting.canWriteCommentsNow ? commenting : null;
  }

  static Future<List<CommentPostOutcome>> post(CommentTarget target, {required String content, required bool spoiler}) {
    return Future.wait(
      writers().map((tracker) async {
        try {
          final created = await (tracker as CommentingTracker).postComment(target, content: content, spoiler: spoiler);
          return CommentPostOutcome(tracker.displayName, created: created);
        } catch (e) {
          appLogger.d('${tracker.name}: postComment failed', error: e);
          return CommentPostOutcome(tracker.displayName, error: e);
        }
      }),
    );
  }

  /// Rates [target] on every tracker with Ratings on, best-effort. Returns
  /// the names of the ones that failed.
  static Future<List<String>> rate(CommentTarget target, int score) async {
    final ctx = TrackerRatingContext(
      ids: TrackerIds(external: target.ids),
      kind: target.seasonNumber != null
          ? MediaKind.season
          : target.isShow
          ? MediaKind.show
          : MediaKind.movie,
      season: target.seasonNumber,
    );
    final failed = <String>[];
    await Future.wait(
      raters().map((r) async {
        try {
          await r.rate(ctx, score);
        } catch (e) {
          failed.add((r as Tracker).displayName);
          appLogger.d('${(r as Tracker).name}: rate failed', error: e);
        }
      }),
    );
    return failed;
  }
}
