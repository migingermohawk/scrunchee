import 'scrob_avatar.dart';

/// A comment from a self-hosted scrob instance (BACKLOG-U5), read-only for
/// now — matches `routers/comments.py`'s `CommentResponse` shape exactly.
///
/// Unlike Trakt/TMDB, scrob comments carry no embedded rating — scrob keeps
/// ratings in a separate table with its own auth requirements (see
/// BACKLOG-U6), so [rating] doesn't exist here at all rather than being
/// nullable-and-always-null.
class ScrobComment {
  final int id;
  final int userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final bool userIsPublic;
  final String content;
  final bool isSpoiler;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const ScrobComment({
    required this.id,
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    required this.userIsPublic,
    required this.content,
    required this.isSpoiler,
    required this.createdAt,
    this.updatedAt,
  });

  /// [baseUrl] resolves scrob's relative `/profile/avatar/{id}` path into a
  /// real loadable URL (see `resolveScrobAvatarUrl`'s own doc for the real
  /// bug this fixes) — optional only so this stays constructible in tests
  /// without a base URL on hand; real callers always pass it.
  factory ScrobComment.fromJson(Map<String, dynamic> json, {String? baseUrl, String? apiKey}) => ScrobComment(
    id: json['id'] as int,
    userId: json['user_id'] as int,
    username: json['username'] as String,
    displayName: json['display_name'] as String,
    avatarUrl: baseUrl != null
        ? resolveScrobAvatarUrl(baseUrl, json['avatar_url'] as String?, apiKey: apiKey)
        : json['avatar_url'] as String?,
    userIsPublic: json['user_is_public'] as bool? ?? false,
    content: json['content'] as String,
    isSpoiler: json['is_spoiler'] as bool? ?? false,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: json['updated_at'] != null ? DateTime.parse(json['updated_at'] as String) : null,
  );
}
