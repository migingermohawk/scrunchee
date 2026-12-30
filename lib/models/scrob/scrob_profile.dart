import 'scrob_avatar.dart';
import 'scrob_friend_profile.dart';

/// One entry in a profile's recently-watched/top-rated rails
/// (`GET /profile/{id}`'s `recently_watched_movies`/`recently_watched_shows`/
/// `top_rated_movies`/`top_rated_shows` — BACKLOG-X2). One flexible shape
/// covers all four lists rather than four near-identical models: movies and
/// top-rated entries just leave the show-only fields (`showTitle`/
/// `showTmdbId`/`seasonNumber`/`episodeNumber`) null, and non-rated entries
/// leave [userRating] null.
class ScrobProfileMediaEntry {
  final int tmdbId;
  final String mediaType;
  final String? title;
  final String? posterPath;
  final String? backdropPath;
  final DateTime? watchedAt;
  final double? userRating;
  final String? showTitle;
  final int? showTmdbId;
  final int? seasonNumber;
  final int? episodeNumber;

  const ScrobProfileMediaEntry({
    required this.tmdbId,
    required this.mediaType,
    this.title,
    this.posterPath,
    this.backdropPath,
    this.watchedAt,
    this.userRating,
    this.showTitle,
    this.showTmdbId,
    this.seasonNumber,
    this.episodeNumber,
  });

  /// Whichever tmdb id a tap-through should actually open — the parent show
  /// for a recently-watched episode entry, this entry's own id otherwise.
  int get openTmdbId => showTmdbId ?? tmdbId;
  bool get isShowEntry => showTmdbId != null || mediaType == 'series' || mediaType == 'episode';
  String get displayTitle => showTitle ?? title ?? '';

  /// False for an entry with no usable id at all — skipped rather than
  /// failing the whole profile.
  static bool isParseable(Map<String, dynamic> json) => json['tmdb_id'] is int || json['show_tmdb_id'] is int;

  // scrob sends `tmdb_id: null` for an episode with no TMDB id of its own
  // (2026-10-15 real-device report — one such episode blanked the whole
  // profile, and Friends with it); the show's id stands in, since a show
  // entry opens the show anyway.
  factory ScrobProfileMediaEntry.fromJson(Map<String, dynamic> json) => ScrobProfileMediaEntry(
    tmdbId: json['tmdb_id'] as int? ?? json['show_tmdb_id'] as int,
    mediaType: json['media_type'] as String? ?? 'movie',
    title: json['title'] as String?,
    posterPath: json['poster_path'] as String?,
    backdropPath: json['backdrop_path'] as String?,
    watchedAt: json['watched_at'] != null ? DateTime.tryParse(json['watched_at'] as String) : null,
    userRating: (json['user_rating'] as num?)?.toDouble(),
    showTitle: json['show_title'] as String?,
    showTmdbId: json['show_tmdb_id'] as int?,
    seasonNumber: json['season_number'] as int?,
    episodeNumber: json['episode_number'] as int?,
  );
}

/// One of a profile's own comments (`recent_comments` on `GET /profile/{id}`
/// — BACKLOG-X2). Deliberately not [ScrobComment]: that model matches
/// `routers/comments.py`'s `CommentResponse` (author identity attached, no
/// title), this matches the profile route's own lighter per-comment shape
/// (title/poster attached, no author identity — it's already this profile's
/// own comments).
class ScrobProfileComment {
  final int id;
  final String content;
  final String mediaType;
  final int tmdbId;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? title;
  final String? posterPath;
  final DateTime createdAt;

  /// This user's own rating for the commented title, when one exists
  /// (2026-09-12 follow-up). Only resolved server-side for movie/series/
  /// season comments — episode comments always come back null, since
  /// `Comment` stores the show's tmdb_id for those rather than the
  /// episode's own distinct TMDB id ratings are keyed against.
  final double? userRating;

  const ScrobProfileComment({
    required this.id,
    required this.content,
    required this.mediaType,
    required this.tmdbId,
    this.seasonNumber,
    this.episodeNumber,
    this.title,
    this.posterPath,
    required this.createdAt,
    this.userRating,
  });

  factory ScrobProfileComment.fromJson(Map<String, dynamic> json) => ScrobProfileComment(
    id: json['id'] as int,
    content: json['content'] as String? ?? '',
    mediaType: json['media_type'] as String? ?? 'movie',
    tmdbId: json['tmdb_id'] as int,
    seasonNumber: json['season_number'] as int?,
    episodeNumber: json['episode_number'] as int?,
    title: json['title'] as String?,
    posterPath: json['poster_path'] as String?,
    createdAt: DateTime.parse(json['created_at'] as String),
    userRating: (json['user_rating'] as num?)?.toDouble(),
  );
}

/// Full profile detail from scrob's `GET /profile/{user_id}` (BACKLOG-X2) —
/// works for both the signed-in account's own id and any followed account's,
/// same endpoint, same privacy gate scrob already enforces server-side
/// (`_check_profile_access`). Bio/stats/recently-watched/top-rated/comments/
/// followers all come from this one call.
///
/// Deliberately doesn't carry `lists` — `PublicProfileResponse` has it, but
/// nothing in this app surfaces scrob's own custom lists yet, so it's left
/// unparsed rather than modeled speculatively.
class ScrobProfile {
  final int id;
  final String username;
  final String displayName;
  final String? bio;
  final String? country;
  final String? avatarUrl;
  final DateTime createdAt;
  final List<String> movieGenres;
  final List<String> showGenres;
  final int totalWatched;
  final int totalCollected;
  final int moviesWatched;
  final int showsWatched;
  final int totalRated;
  final List<ScrobProfileMediaEntry> recentlyWatchedMovies;
  final List<ScrobProfileMediaEntry> recentlyWatchedShows;
  final List<ScrobProfileMediaEntry> topRatedMovies;
  final List<ScrobProfileMediaEntry> topRatedShows;
  final List<ScrobProfileComment> recentComments;
  final int followerCount;
  final int followingCount;
  final List<ScrobFriendProfile> followers;
  final List<ScrobFriendProfile> following;
  final bool isFollowing;

  const ScrobProfile({
    required this.id,
    required this.username,
    required this.displayName,
    this.bio,
    this.country,
    this.avatarUrl,
    required this.createdAt,
    this.movieGenres = const [],
    this.showGenres = const [],
    this.totalWatched = 0,
    this.totalCollected = 0,
    this.moviesWatched = 0,
    this.showsWatched = 0,
    this.totalRated = 0,
    this.recentlyWatchedMovies = const [],
    this.recentlyWatchedShows = const [],
    this.topRatedMovies = const [],
    this.topRatedShows = const [],
    this.recentComments = const [],
    this.followerCount = 0,
    this.followingCount = 0,
    this.followers = const [],
    this.following = const [],
    this.isFollowing = false,
  });

  factory ScrobProfile.fromJson(Map<String, dynamic> json, {required String baseUrl, String? apiKey}) {
    List<ScrobProfileMediaEntry> mediaList(String key) => (json[key] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where(ScrobProfileMediaEntry.isParseable)
        .map(ScrobProfileMediaEntry.fromJson)
        .toList();

    return ScrobProfile(
      id: json['id'] as int,
      username: json['username'] as String? ?? '',
      displayName: json['display_name'] as String? ?? json['username'] as String? ?? '',
      bio: json['bio'] as String?,
      country: json['country'] as String?,
      avatarUrl: resolveScrobAvatarUrl(baseUrl, json['avatar_url'] as String?, apiKey: apiKey),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
      movieGenres: (json['movie_genres'] as List? ?? const []).whereType<String>().toList(),
      showGenres: (json['show_genres'] as List? ?? const []).whereType<String>().toList(),
      totalWatched: json['total_watched'] as int? ?? 0,
      totalCollected: json['total_collected'] as int? ?? 0,
      moviesWatched: json['movies_watched'] as int? ?? 0,
      showsWatched: json['shows_watched'] as int? ?? 0,
      totalRated: json['total_rated'] as int? ?? 0,
      recentlyWatchedMovies: mediaList('recently_watched_movies'),
      recentlyWatchedShows: mediaList('recently_watched_shows'),
      topRatedMovies: mediaList('top_rated_movies'),
      topRatedShows: mediaList('top_rated_shows'),
      recentComments: (json['recent_comments'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .where((c) => c['id'] is int && c['tmdb_id'] is int && c['created_at'] is String)
          .map(ScrobProfileComment.fromJson)
          .toList(),
      followerCount: json['follower_count'] as int? ?? 0,
      followingCount: json['following_count'] as int? ?? 0,
      followers: (json['followers'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((u) => ScrobFriendProfile.fromJson(u, baseUrl: baseUrl, apiKey: apiKey))
          .toList(),
      following: (json['following'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((u) => ScrobFriendProfile.fromJson(u, baseUrl: baseUrl, apiKey: apiKey))
          .toList(),
      isFollowing: json['is_following'] as bool? ?? false,
    );
  }
}
