import 'package:json_annotation/json_annotation.dart';

import '../../utils/json_utils.dart';

part 'jellyfin_public_user.g.dart';

/// One entry from `GET /Users/Public` — Jellyfin's unauthenticated
/// "who can sign in" list, the same endpoint official Jellyfin clients use
/// for their avatar-based "Select User" screen. Scalar fields coerce
/// tolerantly, mirroring `PlexHomeUser`'s handling of the equally
/// drift-prone Plex account API.
@JsonSerializable()
class JellyfinPublicUser {
  // Jellyfin's API is PascalCase and this project's json_serializable config
  // has field_rename: none (see build.yaml) — every field needs an explicit
  // JSON key, unlike PlexHomeUser (Plex's API is already lowercase).
  @JsonKey(name: 'Id', readValue: readStringField, defaultValue: '')
  final String id;
  @JsonKey(name: 'Name', readValue: readStringField, defaultValue: 'Unknown')
  final String name;
  @JsonKey(name: 'HasPassword', fromJson: flexibleBool)
  final bool hasPassword;

  /// `PrimaryImageTag` — combined with the user id to build the avatar URL
  /// (`/Users/{id}/Images/Primary?tag={primaryImageTag}`). Null when the
  /// user has no avatar set.
  @JsonKey(name: 'PrimaryImageTag', readValue: readStringField)
  final String? primaryImageTag;

  const JellyfinPublicUser({required this.id, required this.name, required this.hasPassword, this.primaryImageTag});

  factory JellyfinPublicUser.fromJson(Map<String, dynamic> json) => _$JellyfinPublicUserFromJson(json);

  Map<String, dynamic> toJson() => _$JellyfinPublicUserToJson(this);

  /// Full avatar image URL for this user against [baseUrl], or `null` when
  /// the user has no avatar — callers fall back to an initials avatar the
  /// same way [ProfileAvatar] already does for missing Plex thumbs.
  ///
  /// [accessToken], when given, is appended as `api_key` — the same
  /// convention every other Jellyfin image URL in this app uses
  /// (`images_downloads.dart`, `playback.dart`), required because this URL
  /// is fetched by a plain `CachedNetworkImage` with no `Authorization`
  /// header of its own. Without it the request 401s and silently falls
  /// back to the initials avatar — this was a real, previously-shipped bug.
  String? avatarUrl(String baseUrl, {String? accessToken}) {
    final tag = primaryImageTag;
    if (tag == null || tag.isEmpty) return null;
    final tokenParam = accessToken == null || accessToken.isEmpty ? '' : '&api_key=${Uri.encodeComponent(accessToken)}';
    return '$baseUrl/Users/${Uri.encodeComponent(id)}/Images/Primary?tag=${Uri.encodeComponent(tag)}$tokenParam';
  }
}
