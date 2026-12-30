import 'package:json_annotation/json_annotation.dart';

part 'trakt_comment.g.dart';

/// The commenter's public profile as attached to a [TraktComment] (BACKLOG-U2).
///
/// Matches Trakt's `profileResponseSchema` shape. [avatarUrl] is only
/// populated when the request used `?extended=images`. [traktId] is the
/// stable identifier to cross-reference against a friends/following list —
/// `slug` can change if the user renames themselves, `traktId` can't.
@JsonSerializable()
class TraktCommentUser {
  final String username;
  final String? name;
  final TraktCommentUserIds ids;
  final TraktCommentUserImages? images;

  const TraktCommentUser({required this.username, this.name, required this.ids, this.images});

  String? get avatarUrl => images?.avatar?.full;

  /// Display name, preferring the user's real name over their username.
  String get displayName => (name != null && name!.isNotEmpty) ? name! : username;

  factory TraktCommentUser.fromJson(Map<String, dynamic> json) => _$TraktCommentUserFromJson(json);

  Map<String, dynamic> toJson() => _$TraktCommentUserToJson(this);
}

@JsonSerializable()
class TraktCommentUserIds {
  // Nullable despite Trakt's own schema documenting this as always-present
  // (BACKLOG-U2 follow-up, 2026-09-02) — a real unauthenticated API call
  // for Se7en's comments returned at least one commenter with only `slug`
  // and no `trakt` id at all, which crashed parsing and got silently
  // swallowed by TraktCommentsProvider's error handling, showing "No
  // comments yet" for a title that actually has several. Treat the
  // documented shape as aspirational, not guaranteed.
  final int? trakt;
  final String? slug;

  const TraktCommentUserIds({this.trakt, this.slug});

  factory TraktCommentUserIds.fromJson(Map<String, dynamic> json) => _$TraktCommentUserIdsFromJson(json);

  Map<String, dynamic> toJson() => _$TraktCommentUserIdsToJson(this);
}

@JsonSerializable()
class TraktCommentUserImages {
  final TraktCommentUserAvatar? avatar;

  const TraktCommentUserImages({this.avatar});

  factory TraktCommentUserImages.fromJson(Map<String, dynamic> json) => _$TraktCommentUserImagesFromJson(json);

  Map<String, dynamic> toJson() => _$TraktCommentUserImagesToJson(this);
}

@JsonSerializable()
class TraktCommentUserAvatar {
  final String full;

  const TraktCommentUserAvatar({required this.full});

  factory TraktCommentUserAvatar.fromJson(Map<String, dynamic> json) => _$TraktCommentUserAvatarFromJson(json);

  Map<String, dynamic> toJson() => _$TraktCommentUserAvatarToJson(this);
}

/// One comment (or reply) from Trakt's `GET /movies/:id/comments/:sort`,
/// `/shows/:id/comments/:sort`, or `/comments/:id/replies` (BACKLOG-U2).
///
/// [userRating] is the commenter's own 1-10 rating of the title, attached
/// directly to their comment by Trakt — not this app's own rating.
@JsonSerializable()
class TraktComment {
  final int id;
  @JsonKey(name: 'parent_id')
  final int parentId;
  @JsonKey(name: 'created_at')
  final String createdAt;
  final String comment;
  final bool spoiler;
  final bool review;
  final int replies;
  final int likes;
  final String? language;
  @JsonKey(name: 'user_rating')
  final int? userRating;
  final TraktCommentUser user;

  const TraktComment({
    required this.id,
    required this.parentId,
    required this.createdAt,
    required this.comment,
    required this.spoiler,
    required this.review,
    required this.replies,
    required this.likes,
    this.language,
    this.userRating,
    required this.user,
  });

  bool get isReply => parentId != 0;

  factory TraktComment.fromJson(Map<String, dynamic> json) => _$TraktCommentFromJson(json);

  Map<String, dynamic> toJson() => _$TraktCommentToJson(this);
}

/// (BACKLOG-U4 follow-up, requested 2026-09-02: "can we prioratise englsh
/// comments") — puts English-language comments first, preserving Trakt's
/// own sort order within each group (a stable partition, not a re-sort).
/// Comments with no [TraktComment.language] tag (Trakt doesn't always
/// detect one) are treated as English rather than pushed to the back —
/// assuming "untagged" means "foreign" would bury comments for no reason.
extension TraktCommentListPrioritization on List<TraktComment> {
  List<TraktComment> prioritizingEnglish() {
    final english = where((c) => c.language == null || c.language == 'en').toList();
    final other = where((c) => c.language != null && c.language != 'en').toList();
    return [...english, ...other];
  }
}
