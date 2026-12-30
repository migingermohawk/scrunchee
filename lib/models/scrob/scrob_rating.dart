/// One rating from a self-hosted scrob instance (BACKLOG-U6) — matches
/// `routers/ratings.py`'s `format_rating` response shape (also reused
/// verbatim by the new `GET /profile/{user_id}/rating` single-item lookup
/// this item added). scrob's own scale is a real 0.0-10.0 float, unlike
/// Trakt's integer 1-10.
class ScrobRating {
  final double rating;
  final String? review;
  final DateTime ratedAt;

  const ScrobRating({required this.rating, this.review, required this.ratedAt});

  factory ScrobRating.fromJson(Map<String, dynamic> json) => ScrobRating(
    rating: (json['rating'] as num).toDouble(),
    review: json['review'] as String?,
    ratedAt: DateTime.parse(json['rated_at'] as String),
  );
}
