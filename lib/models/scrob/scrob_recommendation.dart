/// One entry from a self-hosted scrob instance's `GET /media/recommended`
/// (BACKLOG-U8) — seeded server-side from the account's own most-recently-
/// collected titles, via TMDB's per-title recommendations endpoint.
///
/// scrob's response also carries `poster_path`/`release_date`/`tmdb_rating`,
/// but — same reasoning as `TraktRecommendation` — everything beyond the
/// tmdb id/type is resolved through Seerr's own TMDB-backed detail lookup
/// instead, so this only keeps [title] (logging only, never shown directly).
class ScrobRecommendation {
  final int tmdbId;
  final bool isShow;
  final String title;

  const ScrobRecommendation({required this.tmdbId, required this.isShow, required this.title});

  factory ScrobRecommendation.fromJson(Map<String, dynamic> json) => ScrobRecommendation(
    tmdbId: json['tmdb_id'] as int,
    isShow: json['type'] == 'series',
    title: json['title'] as String? ?? '',
  );
}
