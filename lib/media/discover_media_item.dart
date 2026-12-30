/// Neutral model for a title surfaced by a request/discovery service
/// (Seerr today, Ombi later — BACKLOG-D7). Deliberately **not** [MediaItem]:
/// this represents a title that may not exist in any owned library yet, so
/// reusing `MediaItem` would mean bolting optional-everything onto a model
/// built around an owned, playable item, and would drag this into the
/// exhaustive `MediaKind`/`MediaBackend` switches Track D's architecture
/// note explicitly avoids.
///
/// [toMediaItem] (BACKLOG-Y3) is the one deliberate exception — a
/// rendering-only synthetic stand-in, not a reuse of the model. It exists so
/// a row of Discovery items can be fed straight into `HubSection`/
/// `MediaCard`, the exact widgets native library rows use, instead of a
/// parallel Discovery-flavoured lookalike that can silently drift out of
/// sync (found via real device testing: card size, focus-highlight scope,
/// and caption font had all drifted between the two). The synthetic
/// `MediaItem` carries the original `DiscoverMediaItem` in its `raw` map
/// under [DiscoverMediaItemRef.rawKey] so navigation code
/// (`media_navigation_helper.dart`) can detect it and route back to
/// `RequestDetailScreen` instead of the server-backed native detail screen —
/// see `DiscoverMediaItemRef.isDiscoverItem`.
library;

import 'media_backend.dart';
import 'media_item.dart';
import 'media_kind.dart';

const _tmdbPosterBase = 'https://image.tmdb.org/t/p/w342';
const _tmdbBackdropBase = 'https://image.tmdb.org/t/p/w1280';

enum DiscoverMediaKind {
  movie,
  tv;

  String get id => switch (this) {
    DiscoverMediaKind.movie => 'movie',
    DiscoverMediaKind.tv => 'tv',
  };

  static DiscoverMediaKind fromId(String id) => switch (id) {
    'movie' => DiscoverMediaKind.movie,
    'tv' => DiscoverMediaKind.tv,
    _ => throw ArgumentError('Unknown DiscoverMediaKind id: $id'),
  };
}

/// Where a title stands in the request/download pipeline. `notRequested`
/// and `unknown` are client-side states (Seerr's own status codes only
/// cover requested media); everything else mirrors Seerr's real status
/// values — see `SeerrClient`'s mapping for the exact wire values, verified
/// against a real server in `test_live/seerr/`.
enum RequestStatus { notRequested, pending, approved, processing, partiallyAvailable, available, unknown }

/// Where a [DiscoverMediaItem] was surfaced from. `seerr` is the default —
/// every item `SeerrClient` parses straight from a Seerr response needs no
/// explicit tagging. `traktRecommendation`/`scrobRecommendation` are still
/// resolved *through* Seerr for real artwork/status (see
/// `TraktRecommendationsProvider`/`ScrobRecommendationsProvider`'s own doc
/// comments), so the source has to be applied after resolution, via
/// [DiscoverMediaItem.copyWith]. `scrobProfile` covers `ProfileScreen`'s own
/// rows (recently watched, top rated, an opened comment) — real Scrob
/// history, not an algorithmic suggestion, so it's kept distinct from
/// `scrobRecommendation` rather than folded into it.
///
/// BACKLOG-Y3 phase 2: this replaces the bolt-on `fromTraktRecommendations`
/// bool `RequestDetailScreen` used to take as a constructor param — a
/// per-call-site flag only one of several Trakt/Scrob call sites remembered
/// to pass, the same class of drift that caused this session's earlier
/// Discovery/Library parity bugs. The source is now a property of the item
/// itself, not something each caller has to separately remember.
enum DiscoverSource { seerr, traktRecommendation, scrobRecommendation, scrobProfile }

/// The approval state of an individual request — a **separate** field from
/// [RequestStatus] on the wire. Seerr's `mediaInfo.status` (what
/// [RequestStatus] maps) tracks overall *media* availability; a request's
/// own `status` field tracks whether an admin has approved/declined it.
/// Confirmed live: a real request had `status: 2` (approved) while its
/// media was still `status: 3` (processing) — these numbers come from two
/// different enums, not one shared scale. `declined` (`3`) follows
/// Overseerr's documented `MediaRequestStatus` numbering but hasn't been
/// seen on a real response yet (this instance had no declined requests to
/// inspect).
enum RequestApprovalStatus { pending, approved, declined, unknown }

class DiscoverMediaItem {
  final int tmdbId;
  final String title;

  /// Relative path (e.g. `/abc123.jpg`) — the caller prefixes a TMDB image
  /// base URL. Null when the service has no poster on file.
  final String? posterPath;

  final DiscoverMediaKind mediaType;
  final String? overview;

  /// Release year, if known.
  final int? year;

  /// TMDB's 0-10 average user score, straight from the same search/discover
  /// response every caller already fetches (BACKLOG-X1 follow-up, 2026-09-12
  /// — previously parsed but discarded, same shape as `following` was for
  /// BACKLOG-X2). Deliberately not certification or runtime alongside it —
  /// those genuinely don't exist on this lightweight response shape
  /// (confirmed against TMDB's own search/discover API docs, see
  /// BACKLOG-X4's certification research) — only the full per-title detail
  /// endpoint has them, which this list-of-many-results shape can't afford
  /// to N+1 fetch for every row.
  final double? voteAverage;

  /// Relative path to a wide backdrop image (e.g. `/abc123.jpg`) — the
  /// caller prefixes a TMDB image base URL. Null when the service has no
  /// backdrop on file. Confirmed present on both list/discover responses
  /// and the full detail response (BACKLOG-AA9) — not detail-only like
  /// [SeerrMediaDetail]'s other fields.
  final String? backdropPath;

  /// The real release/first-air date, when known — BACKLOG-AA9 needed this
  /// for the hero's "released on/releasing on" line; [year] alone can't
  /// distinguish "released earlier this year" from "releasing later this
  /// year". Confirmed present on list responses too, not detail-only.
  final DateTime? releaseDate;

  final RequestStatus requestStatus;

  /// Set when Seerr's `mediaInfo.serviceUrl` is present — a direct link into
  /// the backing Radarr/Sonarr instance, only populated once the title is
  /// actually tracked there. Confirmed live (BACKLOG-D21): present even when
  /// there's no Jellyseerr request record at all (title added straight to
  /// Radarr/Sonarr, bypassing Jellyseerr's request flow) — the reliable way
  /// to tell "tracked by Radarr/Sonarr" apart from "available for some other
  /// reason" (e.g. matched by a library scan with no *arr involved).
  final String? serviceUrl;

  final DiscoverSource source;

  /// TMDB genre ids, from the list/search response's `genreIds` (or the
  /// detail response's `genres`) — drives BACKLOG-X4's excluded-genre filter.
  final List<int> genreIds;

  /// Content rating (e.g. `PG-13`). Only populated from a detail fetch, so
  /// it's null on ordinary list/search items.
  final String? certification;

  const DiscoverMediaItem({
    required this.tmdbId,
    required this.title,
    this.posterPath,
    required this.mediaType,
    this.overview,
    this.year,
    this.backdropPath,
    this.releaseDate,
    this.voteAverage,
    this.requestStatus = RequestStatus.notRequested,
    this.serviceUrl,
    this.source = DiscoverSource.seerr,
    this.genreIds = const [],
    this.certification,
  });

  DiscoverMediaItem copyWith({RequestStatus? requestStatus, DiscoverSource? source}) => DiscoverMediaItem(
    tmdbId: tmdbId,
    title: title,
    posterPath: posterPath,
    mediaType: mediaType,
    overview: overview,
    year: year,
    backdropPath: backdropPath,
    releaseDate: releaseDate,
    voteAverage: voteAverage,
    requestStatus: requestStatus ?? this.requestStatus,
    serviceUrl: serviceUrl,
    source: source ?? this.source,
    genreIds: genreIds,
    certification: certification,
  );

  /// Rendering-only synthetic [MediaItem] — see this file's own doc comment
  /// for why this exists despite the "deliberately not MediaItem" framing
  /// above. `backend: MediaBackend.plex` is an arbitrary placeholder (no
  /// real backend applies to a not-yet-owned title); nothing should read it
  /// for a `raw[DiscoverMediaItemRef.rawKey]`-tagged item, since
  /// `MediaNavigationHelper` routes those back to `RequestDetailScreen`
  /// before any backend-specific code runs.
  MediaItem toMediaItem() => MediaItem(
    id: 'discover:${mediaType.id}:$tmdbId',
    backend: MediaBackend.plex,
    kind: mediaType == DiscoverMediaKind.movie ? MediaKind.movie : MediaKind.show,
    title: title,
    summary: overview,
    year: year,
    rating: voteAverage,
    thumbPath: posterPath == null ? null : '$_tmdbPosterBase$posterPath',
    artPath: backdropPath == null ? null : '$_tmdbBackdropBase$backdropPath',
    raw: {DiscoverMediaItemRef.rawKey: toJson()},
  );

  Map<String, Object?> toJson() => {
    'tmdbId': tmdbId,
    'title': title,
    'posterPath': posterPath,
    'mediaType': mediaType.id,
    'overview': overview,
    'year': year,
    'backdropPath': backdropPath,
    'releaseDate': releaseDate?.toIso8601String(),
    'voteAverage': voteAverage,
    'requestStatus': requestStatus.name,
    'serviceUrl': serviceUrl,
    'source': source.name,
    'genreIds': genreIds,
    'certification': certification,
  };

  static DiscoverMediaItem fromJson(Map<String, Object?> json) => DiscoverMediaItem(
    tmdbId: json['tmdbId'] as int,
    title: json['title'] as String,
    posterPath: json['posterPath'] as String?,
    mediaType: DiscoverMediaKind.fromId(json['mediaType'] as String),
    overview: json['overview'] as String?,
    year: json['year'] as int?,
    backdropPath: json['backdropPath'] as String?,
    releaseDate: json['releaseDate'] is String ? DateTime.tryParse(json['releaseDate'] as String) : null,
    voteAverage: (json['voteAverage'] as num?)?.toDouble(),
    requestStatus: json['requestStatus'] is String
        ? RequestStatus.values.byName(json['requestStatus'] as String)
        : RequestStatus.notRequested,
    serviceUrl: json['serviceUrl'] as String?,
    source: json['source'] is String ? DiscoverSource.values.byName(json['source'] as String) : DiscoverSource.seerr,
    genreIds: (json['genreIds'] as List?)?.whereType<int>().toList() ?? const [],
    certification: json['certification'] as String?,
  );
}

/// Recognizes [MediaItem]s synthesized from a [DiscoverMediaItem] via
/// [DiscoverMediaItem.toMediaItem] — rendering-only stand-ins with no server
/// id. Taps and menus must route through `RequestDetailScreen`/Discovery
/// paths instead of server-backed ones; see `media_navigation_helper.dart`.
extension DiscoverMediaItemRef on MediaItem {
  static const String rawKey = 'scrunchDiscover';

  bool get isDiscoverItem => raw?[DiscoverMediaItemRef.rawKey] != null;

  DiscoverMediaItem? get discoverItem {
    final data = raw?[DiscoverMediaItemRef.rawKey];
    if (data is! Map) return null;
    return DiscoverMediaItem.fromJson(data.cast<String, Object?>());
  }

  static const String requestCaptionKey = 'scrunchRequestCaption';

  /// The one line a request list shows under the poster instead of the year
  /// (UI-15): "Waiting for approval", "Downloading, 40%", "Requested by …".
  String? get requestCaption => raw?[DiscoverMediaItemRef.requestCaptionKey] as String?;

  MediaItem withRequestCaption(String caption) =>
      copyWith(raw: {...?raw, DiscoverMediaItemRef.requestCaptionKey: caption});
}

/// Overlays each item's `requestStatus` with the matching entry from
/// [myRequests] (by tmdbId+mediaType) when one exists, leaving items with
/// no matching request untouched.
///
/// [myRequests] is refreshed by `SeerrProvider` immediately after every
/// successful request — this is the authoritative, up-to-date source.
/// Cached title lists that *aren't* re-fetched on their own (e.g. a search
/// results list, unlike Discover's own auto-refreshed rows) would otherwise
/// keep showing a stale `notRequested` status for a title just requested
/// from its own detail screen, however the user navigates back.
List<DiscoverMediaItem> overlayRequestStatus(List<DiscoverMediaItem> items, List<SeerrRequest> myRequests) {
  if (myRequests.isEmpty) return items;
  final statusByKey = {for (final r in myRequests) (r.media.tmdbId, r.media.mediaType): r.status};
  return items.map((item) {
    final overrideStatus = statusByKey[(item.tmdbId, item.mediaType)];
    return overrideStatus == null ? item : item.copyWith(requestStatus: overrideStatus);
  }).toList();
}

/// Drops titles Discovery shouldn't suggest (BACKLOG-AA1): anything already
/// fully/partially in the library, or with an active (not declined) request
/// from *any* person on the server. Expects [items] to already be run through
/// [overlayRequestStatus], so the signed-in profile's own just-submitted
/// request is reflected even before the server list refreshes.
List<DiscoverMediaItem> hideOwnedOrRequested(List<DiscoverMediaItem> items, List<SeerrRequest> serverRequests) {
  const hidden = {
    RequestStatus.pending,
    RequestStatus.approved,
    RequestStatus.processing,
    RequestStatus.partiallyAvailable,
    RequestStatus.available,
  };
  final requestedKeys = {
    for (final r in serverRequests)
      if (hidden.contains(r.status) && r.approvalStatus != RequestApprovalStatus.declined)
        (r.media.tmdbId, r.media.mediaType),
  };
  return items
      .where((i) => !hidden.contains(i.requestStatus) && !requestedKeys.contains((i.tmdbId, i.mediaType)))
      .toList();
}

/// A profile's Scrunchee-managed content restrictions (BACKLOG-X4) — synced
/// from the Scrunchee Sync plugin, independent of Jellyfin's own parental
/// rating. Empty/blank means unrestricted.
class DiscoveryRestrictions {
  final Set<int> excludedGenreIds;

  /// Highest allowed UK certification (`U`/`PG`/`12A`/`15`/`18`), or empty
  /// for no cap. Applies to movies and TV (BACKLOG-X4 follow-up, 2026-10-12:
  /// the user chose UK ratings, strict - they're what the app's badges show).
  /// The field name predates TV support; older plugin values in US terms
  /// (`G`/`PG-13`/`R`/`NC-17`) still resolve, see [rankOf].
  final String maxMovieCertification;

  const DiscoveryRestrictions({this.excludedGenreIds = const {}, this.maxMovieCertification = ''});

  static const none = DiscoveryRestrictions();

  bool get isEmpty => excludedGenreIds.isEmpty && capRank == null;

  /// UK BBFC order (movies and TV share it - TV has `12` where film has
  /// `12A`), plus the US movie values a pre-v1.36 plugin config may still
  /// hold, each mapped to its nearest UK step.
  static const _ukRank = {
    'U': 0,
    'G': 0,
    'PG': 1,
    '12A': 2,
    '12': 2,
    'PG-13': 2,
    '15': 3,
    'R': 3,
    '18': 4,
    'NC-17': 4,
    'R18': 5,
  };

  static int? rankOf(String? certification) => _ukRank[(certification ?? '').trim().toUpperCase()];

  int? get capRank => rankOf(maxMovieCertification);

  /// The UK certification to send as Seerr's `certificationLte` (with
  /// `certificationCountry=GB`) for [kind], or null when uncapped. TMDB's GB
  /// TV list has `12` where its film list has `12A`.
  String? ukCapFor(DiscoverMediaKind kind) {
    final rank = capRank;
    if (rank == null) return null;
    const movie = ['U', 'PG', '12A', '15', '18', 'R18'];
    const tv = ['U', 'PG', '12', '15', '18', '18'];
    return (kind == DiscoverMediaKind.movie ? movie : tv)[rank];
  }

  /// Whether a title with this UK certification is allowed - strict: an
  /// unknown/absent UK rating is not.
  bool allowsUkCertification(String? ukCertification) {
    final cap = capRank;
    if (cap == null) return true;
    final rank = rankOf(ukCertification);
    return rank != null && rank <= cap;
  }

  static Set<int> parseGenreIds(String csv) =>
      csv.split(',').map((s) => int.tryParse(s.trim())).whereType<int>().toSet();

  /// The synchronous part of the check: excluded genres only. The rating cap
  /// needs each title's UK certification, which list items don't carry -
  /// `SeerrProvider` applies it when fetching (server-side where Seerr can,
  /// per-title lookups elsewhere), see `restrictByUkRating`.
  bool allows(DiscoverMediaItem item) => excludedGenreIds.isEmpty || !item.genreIds.any(excludedGenreIds.contains);
}

/// A request already submitted, with its current pipeline status —
/// surfaced in the app's "My Requests" section.
class SeerrRequest {
  final int id;
  final DiscoverMediaItem media;
  final RequestStatus status;
  final RequestApprovalStatus approvalStatus;
  final DateTime requestedAt;

  /// The requesting user's display name, for servers where a shared
  /// Seerr connection sees requests from more than one person. Null when
  /// Seerr's `requestedBy` object is absent or has no usable name field.
  final String? requestedByName;

  /// How far the download has got, 0 to 1, when Seerr says (it only does while Radarr/Sonarr
  /// are downloading it). Null otherwise.
  final double? progress;

  /// When Seerr expects the download to finish, if it says.
  final DateTime? estimatedCompletion;

  const SeerrRequest({
    required this.id,
    required this.media,
    required this.status,
    required this.approvalStatus,
    required this.requestedAt,
    this.requestedByName,
    this.progress,
    this.estimatedCompletion,
  });

  /// The same request with fuller [media] (the list call only carries ids).
  SeerrRequest withMedia(DiscoverMediaItem media) => SeerrRequest(
    id: id,
    media: media,
    status: status,
    approvalStatus: approvalStatus,
    requestedAt: requestedAt,
    requestedByName: requestedByName,
    progress: progress,
    estimatedCompletion: estimatedCompletion,
  );

  /// The same request with another title status (used once the library shows it is there).
  SeerrRequest withStatus(RequestStatus status) => SeerrRequest(
    id: id,
    media: media.copyWith(requestStatus: status),
    status: status,
    approvalStatus: approvalStatus,
    requestedAt: requestedAt,
    requestedByName: requestedByName,
    progress: progress,
    estimatedCompletion: estimatedCompletion,
  );

  /// Still waiting to be approved or fetched: what My Requests lists. A declined request and one
  /// that is (partly) in the library are not active. A title Seerr does not track yet (status "not
  /// requested") counts while its request is pending or approved; one Seerr marks deleted or
  /// blacklisted (status "unknown") does not.
  bool get isActive =>
      approvalStatus != RequestApprovalStatus.declined &&
      (status == RequestStatus.pending ||
          status == RequestStatus.approved ||
          status == RequestStatus.processing ||
          (status == RequestStatus.notRequested &&
              (approvalStatus == RequestApprovalStatus.pending || approvalStatus == RequestApprovalStatus.approved)));
}
