/// One review from TMDB's `GET /movie|tv/{id}/reviews` (BACKLOG-U5) — a
/// plain `api_key` GET, no OAuth, confirmed against TMDB's own docs and
/// already proven out by this app's existing trailer-lookup call
/// (tmdb_client.dart).
///
/// [rating] is the reviewer's own 0-10 score from `author_details.rating`,
/// same scale as Trakt's `user_rating` — nullable, since a reviewer can
/// leave text with no score attached.
class TmdbReview {
  final String id;
  final String authorDisplayName;
  final String? authorUsername;

  /// A fully-resolved, ready-to-load image URL — never the raw
  /// `author_details.avatar_path` TMDB returns. Real bug found and fixed
  /// (2026-09-08, direct on-device testing — the avatar circle rendered
  /// empty, "space reserved but no image"): TMDB's own `avatar_path` field
  /// is one of two shapes depending on how the reviewer set their avatar,
  /// confirmed against TMDB's real API — a plain TMDB-relative path
  /// (`/abc123.jpg`, needs `image.tmdb.org` prefixed) for a TMDB-native
  /// avatar, or a full external Gravatar URL with a stray leading slash
  /// TMDB itself prepends (`/https://secure.gravatar.com/avatar/...`,
  /// needs that one leading slash stripped and used as-is) for a
  /// Gravatar-backed one. The raw path was previously passed straight
  /// through as if already a usable URL — neither shape is a loadable URL
  /// on its own, so every TMDB avatar silently failed to load.
  final String? authorAvatarUrl;
  final double? rating;
  final String content;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const TmdbReview({
    required this.id,
    required this.authorDisplayName,
    this.authorUsername,
    this.authorAvatarUrl,
    this.rating,
    required this.content,
    required this.createdAt,
    this.updatedAt,
  });

  /// TMDB's image CDN base for a small avatar-sized crop — same
  /// `image.tmdb.org/t/p/w<n>` convention already used elsewhere in this
  /// app (discovery_media_card.dart, person_detail_screen.dart, etc.), just
  /// a smaller width appropriate for a comment-card-sized avatar circle.
  static const _avatarImageBase = 'https://image.tmdb.org/t/p/w80';

  static String? _resolveAvatarUrl(String? rawPath) {
    if (rawPath == null || rawPath.isEmpty) return null;
    if (rawPath.startsWith('/http')) return rawPath.substring(1);
    return '$_avatarImageBase$rawPath';
  }

  factory TmdbReview.fromJson(Map<String, dynamic> json) {
    final authorDetails = json['author_details'] as Map<String, dynamic>? ?? const {};
    final username = authorDetails['username'] as String?;
    final author = json['author'] as String?;
    return TmdbReview(
      id: json['id'] as String,
      authorDisplayName: (author != null && author.isNotEmpty) ? author : (username ?? 'Anonymous'),
      authorUsername: username,
      authorAvatarUrl: _resolveAvatarUrl(authorDetails['avatar_path'] as String?),
      rating: (authorDetails['rating'] as num?)?.toDouble(),
      content: json['content'] as String? ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null && (json['updated_at'] as String).isNotEmpty
          ? DateTime.parse(json['updated_at'] as String)
          : null,
    );
  }
}
