// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'jellyfin_public_user.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

JellyfinPublicUser _$JellyfinPublicUserFromJson(Map<String, dynamic> json) => JellyfinPublicUser(
  id: readStringField(json, 'Id') as String? ?? '',
  name: readStringField(json, 'Name') as String? ?? 'Unknown',
  hasPassword: flexibleBool(json['HasPassword']),
  primaryImageTag: readStringField(json, 'PrimaryImageTag') as String?,
);

Map<String, dynamic> _$JellyfinPublicUserToJson(JellyfinPublicUser instance) => <String, dynamic>{
  'Id': instance.id,
  'Name': instance.name,
  'HasPassword': instance.hasPassword,
  'PrimaryImageTag': instance.primaryImageTag,
};
