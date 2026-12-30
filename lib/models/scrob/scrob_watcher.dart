import 'scrob_avatar.dart';

/// One followed account that has watched a title, from scrob-scrunchee's
/// `GET /media/{movie|series}/{tmdb_id}/watchers` (Feature 46, BACKLOG-AA23)
/// — the "Watched by" avatars on detail pages. scrob already drops private
/// profiles and friends-only ones that don't follow back.
class ScrobWatcher {
  final int id;
  final String displayName;
  final String? avatarUrl;
  final DateTime? lastWatchedAt;

  const ScrobWatcher({required this.id, required this.displayName, this.avatarUrl, this.lastWatchedAt});

  factory ScrobWatcher.fromJson(Map<String, dynamic> json, {required String baseUrl, String? apiKey}) => ScrobWatcher(
    id: json['id'] as int,
    displayName: (json['display_name'] as String?) ?? (json['username'] as String?) ?? '',
    avatarUrl: resolveScrobAvatarUrl(baseUrl, json['avatar_url'] as String?, apiKey: apiKey),
    lastWatchedAt: DateTime.tryParse(json['last_watched_at'] as String? ?? ''),
  );
}
