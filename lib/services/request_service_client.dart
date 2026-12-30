import '../media/discover_media_item.dart';
import '../media/seerr_request_options.dart';

/// Neutral interface for a request/discovery backend (Seerr today, Ombi
/// later — BACKLOG-D7). Deliberately **not** part of `MediaServerClient`:
/// Seerr/Ombi aren't a media server, they're a parallel discovery/request
/// seam layered on top of one — see Track D's architecture note in
/// `backlog.md`.
abstract interface class RequestServiceClient {
  /// Verifies the base URL is reachable and, if credentials are configured,
  /// that they're valid. Used by the Settings "Test Connection" action.
  Future<bool> checkHealth();

  Future<List<DiscoverMediaItem>> fetchDiscoverMovies({
    int page = 1,
    String? maxCertification,
    int? watchProvider,
    String? watchRegion,
  });

  Future<List<DiscoverMediaItem>> fetchDiscoverTv({
    int page = 1,
    String? maxCertification,
    int? watchProvider,
    String? watchRegion,
  });

  /// Searches movies and TV together, matching how Seerr's own search works.
  Future<List<DiscoverMediaItem>> search(String query);

  /// Submits a request for [item]. Throws on failure (e.g. already
  /// requested, permission denied) — callers surface the message directly
  /// rather than swallowing it, since Seerr's own error text is usually
  /// specific enough to show the user as-is.
  ///
  /// [seasons] (TV only) and [is4k] are both optional (BACKLOG-Y3 phase 3) —
  /// omitting both requests the whole title at standard quality, exactly as
  /// every call site did before this option existed.
  ///
  /// [choices] (BACKLOG-AA90) are the advanced request options a person
  /// changed (server, quality profile, folder, tags); only what they changed
  /// is sent, so Seerr's server defaults and the person's own override rule
  /// still decide everything else.
  Future<void> requestMedia(
    DiscoverMediaItem item, {
    List<int>? seasons,
    bool? is4k,
    SeerrRequestChoices choices = const SeerrRequestChoices(),
  });

  /// The signed-in user's own requests, most recent first.
  Future<List<SeerrRequest>> fetchMyRequests();

  /// Every person on the server's requests, most recent first — the same
  /// server-wide listing as [fetchMyRequests], just not scoped to one user.
  Future<List<SeerrRequest>> fetchServerRequests();
}
