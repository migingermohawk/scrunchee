// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trakt_comment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TraktCommentUser _$TraktCommentUserFromJson(Map<String, dynamic> json) => TraktCommentUser(
  username: json['username'] as String,
  name: json['name'] as String?,
  ids: TraktCommentUserIds.fromJson(json['ids'] as Map<String, dynamic>),
  images: json['images'] == null ? null : TraktCommentUserImages.fromJson(json['images'] as Map<String, dynamic>),
);

Map<String, dynamic> _$TraktCommentUserToJson(TraktCommentUser instance) => <String, dynamic>{
  'username': instance.username,
  'name': instance.name,
  'ids': instance.ids.toJson(),
  'images': instance.images?.toJson(),
};

TraktCommentUserIds _$TraktCommentUserIdsFromJson(Map<String, dynamic> json) =>
    TraktCommentUserIds(trakt: (json['trakt'] as num?)?.toInt(), slug: json['slug'] as String?);

Map<String, dynamic> _$TraktCommentUserIdsToJson(TraktCommentUserIds instance) => <String, dynamic>{
  'trakt': instance.trakt,
  'slug': instance.slug,
};

TraktCommentUserImages _$TraktCommentUserImagesFromJson(Map<String, dynamic> json) => TraktCommentUserImages(
  avatar: json['avatar'] == null ? null : TraktCommentUserAvatar.fromJson(json['avatar'] as Map<String, dynamic>),
);

Map<String, dynamic> _$TraktCommentUserImagesToJson(TraktCommentUserImages instance) => <String, dynamic>{
  'avatar': instance.avatar?.toJson(),
};

TraktCommentUserAvatar _$TraktCommentUserAvatarFromJson(Map<String, dynamic> json) =>
    TraktCommentUserAvatar(full: json['full'] as String);

Map<String, dynamic> _$TraktCommentUserAvatarToJson(TraktCommentUserAvatar instance) => <String, dynamic>{
  'full': instance.full,
};

TraktComment _$TraktCommentFromJson(Map<String, dynamic> json) => TraktComment(
  id: (json['id'] as num).toInt(),
  parentId: (json['parent_id'] as num).toInt(),
  createdAt: json['created_at'] as String,
  comment: json['comment'] as String,
  spoiler: json['spoiler'] as bool,
  review: json['review'] as bool,
  replies: (json['replies'] as num).toInt(),
  likes: (json['likes'] as num).toInt(),
  language: json['language'] as String?,
  userRating: (json['user_rating'] as num?)?.toInt(),
  user: TraktCommentUser.fromJson(json['user'] as Map<String, dynamic>),
);

Map<String, dynamic> _$TraktCommentToJson(TraktComment instance) => <String, dynamic>{
  'id': instance.id,
  'parent_id': instance.parentId,
  'created_at': instance.createdAt,
  'comment': instance.comment,
  'spoiler': instance.spoiler,
  'review': instance.review,
  'replies': instance.replies,
  'likes': instance.likes,
  'language': instance.language,
  'user_rating': instance.userRating,
  'user': instance.user.toJson(),
};
