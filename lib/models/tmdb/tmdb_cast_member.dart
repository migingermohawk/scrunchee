/// One entry from TMDB's `GET /movie|tv/{id}/credits` `cast` array
/// (BACKLOG-Y31) — a client-side fallback for titles whose server (Jellyfin/
/// Plex) returns no cast of its own. Deliberately minimal (id/name/
/// character/a resolved image URL) — [id] is the TMDB person id, not a
/// Jellyfin/Plex one, so the caller maps it to a `MediaRole` whose id is
/// `tmdb:<id>` (opens the person's Discovery page, with no "In your library"
/// row) rather than treating it as a real in-library person.
class TmdbCastMember {
  final int id;
  final String name;
  final String? character;

  /// A fully-resolved, ready-to-load image URL — never the raw
  /// `profile_path` TMDB returns (a bare relative path like `/abc123.jpg`,
  /// not loadable on its own). `null` when TMDB has no profile photo for
  /// this person.
  final String? profileImageUrl;

  const TmdbCastMember({required this.id, required this.name, this.character, this.profileImageUrl});

  /// Same `w185` crop every other cast/person avatar in this app already
  /// uses (`context_landing_screen.dart`, `search_screen.dart`,
  /// `discovery/person_detail_screen.dart`, etc.).
  static const profileImageBase = 'https://image.tmdb.org/t/p/w185';

  factory TmdbCastMember.fromJson(Map<String, dynamic> json) {
    final profilePath = json['profile_path'] as String?;
    return TmdbCastMember(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      character: json['character'] as String?,
      profileImageUrl: profilePath != null ? '$profileImageBase$profilePath' : null,
    );
  }
}
