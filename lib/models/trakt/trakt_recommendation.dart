import 'package:json_annotation/json_annotation.dart';

import 'trakt_ids.dart';

part 'trakt_recommendation.g.dart';

/// One entry from Trakt's `GET /recommendations/movies` or
/// `/recommendations/shows` (BACKLOG-U1).
///
/// Trakt doesn't host artwork — only [ids.tmdb] is used, to resolve the
/// real poster/overview/availability through Seerr's own TMDB-backed detail
/// lookup. `title`/`year` exist for logging only, never shown directly.
@JsonSerializable()
class TraktRecommendation {
  final String title;
  final int? year;
  final TraktIds ids;

  const TraktRecommendation({required this.title, this.year, required this.ids});

  factory TraktRecommendation.fromJson(Map<String, dynamic> json) => _$TraktRecommendationFromJson(json);

  Map<String, dynamic> toJson() => _$TraktRecommendationToJson(this);
}
