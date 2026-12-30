import 'scrob_avatar.dart';

/// One followed account's preview profile, from scrob's own
/// `GET /profile/{id}`'s `following` list (BACKLOG-U6) — `id`/`display_name`/
/// `avatar_url` are all it returns per entry (no username, no bio), which is
/// all a friend-rating card needs.
class ScrobFriendProfile {
  final int id;
  final String displayName;
  final String? avatarUrl;

  const ScrobFriendProfile({required this.id, required this.displayName, this.avatarUrl});

  factory ScrobFriendProfile.fromJson(Map<String, dynamic> json, {required String baseUrl, String? apiKey}) =>
      ScrobFriendProfile(
        id: json['id'] as int,
        displayName: json['display_name'] as String? ?? '',
        avatarUrl: resolveScrobAvatarUrl(baseUrl, json['avatar_url'] as String?, apiKey: apiKey),
      );
}
