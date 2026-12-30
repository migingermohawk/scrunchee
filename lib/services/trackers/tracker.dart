import '../../media/media_item.dart';
import '../../models/comments/unified_comment.dart';
import '../../media/media_server_client.dart';
import '../../models/trackers/tracker_context.dart';
import '../../utils/external_ids.dart';
import '../settings_service.dart';
import 'tracker_constants.dart';
import 'tracker_id_resolver.dart';
import 'tracker_session.dart';
import 'tracker_settings.dart';

/// One external tracker (Feature 41 / BACKLOG-AA26). Implement this once,
/// register it in `TrackerRegistry`, and the whole app uses it: the settings
/// page shows a control per declared [capabilities], manual Mark as
/// Watched/Unwatched fans out through `WatchStateService`, playback reaches
/// it through `TrackerCoordinator`, rating through `RatingBottomSheet`.
///
/// Each capability only runs when the tracker [isConnected] *and* the
/// active profile's toggle for it is on (`TrackerSettings`).
abstract class Tracker {
  /// Log label.
  String get name;

  /// Stable identifier used to persist per-service settings (library filter,
  /// capability toggles, etc.).
  TrackerService get service;

  /// User-facing name ("Trakt", "Simkl", "scrob").
  String get displayName;

  /// What this tracker can do at all. A capability not listed here gets no
  /// settings control and is never called.
  Set<TrackerCapability> get capabilities;

  /// Signed in / configured for the active profile.
  bool get isConnected;

  /// Already gets every library watched change through its own
  /// `WatchStateNotifier` listener (Trakt's sync service), so non-manual
  /// fan-outs (playback, offline replay) skip it.
  bool get receivesLibraryWatchEvents => false;

  /// Whole-show/season marks are handled natively by this tracker (one call)
  /// instead of being expanded to every episode first.
  bool get prefersWholeShow => false;

  /// Whether this tracker can take a mark for [ctx] at all (e.g. a tracker
  /// that needs a TMDB id it doesn't have).
  bool supports(TrackerContext ctx) => true;

  Future<void> initialize();

  /// Whether an item in the given library should be sent. Applies the
  /// per-tracker whitelist/blacklist — callers pass the library globalKey.
  /// Null is allowed only when no filter is configured for this tracker.
  bool shouldScrobbleForLibrary(String? libraryGlobalKey);

  /// Scrobble capability on and connected — playback events reach it.
  bool get canScrobble;

  /// Watch-state capability on for [ctx]'s origin, connected, library
  /// filter allows it, and [supports] it.
  bool acceptsWatchMark(TrackerContext ctx);

  Future<void> markWatched(TrackerContext ctx);
  Future<void> markUnwatched(TrackerContext ctx);
}

/// A tracker whose "scrobble" is a single mark once progress crosses the
/// watched threshold (Simkl has no live endpoints).
abstract interface class ThresholdScrobbler {}

/// A tracker that follows playback live (start / progress / pause / stop).
/// `TrackerCoordinator` forwards the player's lifecycle to each one whose
/// [Tracker.canScrobble] is true; the scrobbler resolves its own ids.
abstract interface class LiveScrobbler {
  Future<void> startPlayback(MediaItem metadata, MediaServerClient client, {bool isLive = false});
  void updatePosition(Duration position);
  void updateDuration(Duration duration);
  Future<void> pausePlayback();
  Future<void> resumePlayback();
  Future<void> stopPlayback();
  void cancelInFlight();
}

/// What a new comment is about.
class CommentTarget {
  final ExternalIds ids;
  final bool isShow;
  final int? seasonNumber;
  final int? episodeNumber;

  const CommentTarget({required this.ids, required this.isShow, this.seasonNumber, this.episodeNumber});
}

/// A tracker that can post, edit and delete the user's own comments. Reading
/// stays in `CommentsProvider` (it's login-free and merges non-tracker
/// sources like TMDB) but is gated by the same Read comments toggle.
abstract interface class CommentingTracker {
  /// Connected in a way that allows writing (Trakt needs a sign-in even
  /// though its comments read without one).
  bool get canWriteCommentsNow;

  Future<UnifiedComment> postComment(CommentTarget target, {required String content, required bool spoiler});

  /// [comment] must be one of this tracker's own (its `source`).
  Future<void> updateComment(UnifiedComment comment, {required String content, required bool spoiler});

  Future<void> deleteComment(UnifiedComment comment);
}

abstract interface class TrackerRatingSource {
  Future<int?> getRating(TrackerRatingContext ctx);
  Future<void> rate(TrackerRatingContext ctx, int score);
  Future<void> clearRating(TrackerRatingContext ctx);
}

/// A tracker that offers a row in `RatingBottomSheet`.
abstract interface class RateableTracker implements TrackerRatingSource {
  /// Some services (scrob) have no "remove my rating" route.
  bool get canClearRating;

  /// Account label shown under the row title, if known.
  String? get accountLabel;

  String get logoAsset;
}

/// The user's watched titles as a tracker has them, by TMDB id: movies
/// watched, and shows fully watched (every aired, non-special episode).
class TrackerWatchedIds {
  final Set<int> movies;
  final Set<int> shows;

  const TrackerWatchedIds({this.movies = const {}, this.shows = const {}});
}

/// Feature 42 / BACKLOG-AA34: a tracker Discovery can read the watched list
/// back from, so it can be the profile's default tracker (see
/// `DefaultTracker`). Any tracker implementing this can be picked — a new
/// one only has to add this read.
abstract interface class WatchedListTracker {
  Future<TrackerWatchedIds> fetchWatchedIds();
}

abstract interface class DisposableTrackerClient {
  void dispose();
}

class TrackerRatingUnavailableException implements Exception {
  final String trackerName;

  const TrackerRatingUnavailableException(this.trackerName);

  @override
  String toString() => 'TrackerRatingUnavailableException($trackerName)';
}

/// Shared capability gating. Every toggle is read live for the active
/// profile, so a profile switch or plugin sync takes effect immediately.
abstract class TrackerBase implements Tracker {
  @override
  bool get receivesLibraryWatchEvents => false;

  @override
  bool get prefersWholeShow => false;

  @override
  bool supports(TrackerContext ctx) => true;

  @override
  Future<void> initialize() async {}

  bool _capabilityOn(TrackerCapability capability) =>
      capabilities.contains(capability) && TrackerSettings.isEnabled(service, capability);

  @override
  bool get canScrobble => isConnected && _capabilityOn(TrackerCapability.scrobble);

  @override
  bool acceptsWatchMark(TrackerContext ctx) {
    if (!isConnected || !capabilities.contains(TrackerCapability.watchState)) return false;
    if (!TrackerSettings.watchScope(service).covers(ctx.origin)) return false;
    if (ctx.origin == WatchOrigin.library && !shouldScrobbleForLibrary(ctx.libraryGlobalKey)) return false;
    return supports(ctx);
  }

  /// Rate toggle on and connected — offers a row in the rating sheet.
  bool get canRate => isConnected && _capabilityOn(TrackerCapability.rate);

  /// Post comments toggle on and connected for writing — new comments go
  /// here.
  bool get canPostComments =>
      this is CommentingTracker &&
      (this as CommentingTracker).canWriteCommentsNow &&
      _capabilityOn(TrackerCapability.writeComments);

  @override
  bool shouldScrobbleForLibrary(String? libraryGlobalKey) =>
      SettingsService.instanceOrNull?.isLibraryAllowedForTracker(service, libraryGlobalKey) ?? true;
}

mixin ClientBackedTracker<TClient extends DisposableTrackerClient> on TrackerBase {
  TClient? _client;

  TClient? get client => _client;

  @override
  bool get isConnected => _client != null;

  void rebindTrackerClient(
    TrackerSession? session, {
    required TClient Function(TrackerSession session) createClient,
    void Function()? onBeforeBind,
  }) {
    _client?.dispose();
    onBeforeBind?.call();
    _client = session == null ? null : createClient(session);
  }
}
