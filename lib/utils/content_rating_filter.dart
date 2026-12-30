/// Content-rating comparison for "More Like This" rows (BACKLOG-Y36) — drops
/// suggested titles rated more restrictively than the item currently being
/// viewed (e.g. a PG movie's suggestions shouldn't include an 18).
///
/// No single numeric scale exists across regions (UK U/PG/12/15/18 vs. US
/// G/PG/PG-13/R/NC-17 vs. US TV TV-Y/TV-G/TV-PG/TV-14/TV-MA, etc.), so every
/// known rating string is mapped onto one small shared 0-4 ordinal scale
/// below instead of comparing strings across systems directly. An unknown
/// rating string (any system not covered here) ranks as `null` — treated as
/// "can't tell," never excluded, matching this app's existing stance
/// elsewhere of not hiding content on ambiguous/missing data.
library;

/// Shared 0 (universal) - 4 (adult) ordinal scale every known rating string
/// below maps onto. Case-insensitive, exact match on the already-cleaned
/// string (see `formatContentRating` in `content_utils.dart` for the
/// country-prefix stripping this assumes already happened upstream, e.g.
/// Jellyseerr's `certification` and `MediaItem.contentRating` are both
/// already bare values like "15" or "PG-13", not "gb/15").
const _ratingRanks = <String, int>{
  // US movies (MPAA)
  'g': 0,
  'pg': 1,
  'pg-13': 2,
  'pg13': 2,
  'r': 3,
  'nc-17': 4,
  'nc17': 4,
  // US TV
  'tv-y': 0,
  'tv-y7': 0,
  'tv-g': 0,
  'tv-pg': 1,
  'tv-14': 2,
  'tv-ma': 3,
  // UK (BBFC)
  'u': 0,
  '12': 2,
  '12a': 2,
  '15': 3,
  '18': 4,
  // UK TV / other common bare numerics some agents report
  '7': 0,
  '13': 2,
  '16': 3,
};

/// Ordinal rank for [rawRating] on the shared 0-4 scale, or `null` when the
/// string is empty or not a rating this table recognizes.
int? contentRatingRank(String? rawRating) {
  final cleaned = rawRating?.trim().toLowerCase();
  if (cleaned == null || cleaned.isEmpty) return null;
  // Jellyfin can still hand over a country-prefixed value ("GB-12A",
  // "gb/15") - found on the server server 2026-10-12, where every
  // rating is "GB-..." and this filter silently matched nothing. Exact
  // match first so a hyphenated rating like "TV-14" isn't stripped to "14".
  return _ratingRanks[cleaned] ?? _ratingRanks[cleaned.replaceFirst(_countryPrefix, '')];
}

final _countryPrefix = RegExp(r'^[a-z]{2,3}[-/]');

/// Whether a "More Like This" candidate should be dropped relative to the
/// item currently being viewed.
///
/// - Both ratings known: candidate excluded iff it ranks strictly higher
///   (more restrictive) than the viewed item.
/// - Candidate's rating unknown (missing/unrecognized): never excluded on
///   rating grounds alone — ambiguous data shouldn't hide content.
/// - **Viewed item's own rating unknown** (explicit user direction,
///   2026-10-07): falls back to genre overlap instead of showing
///   everything unfiltered — excluded iff it shares *no* genre with the
///   viewed item. Either genre list being empty disables this fallback too
///   (nothing to compare), same "can't tell, don't exclude" stance.
bool shouldExcludeFromMoreLikeThis({
  required String? viewedContentRating,
  required List<String> viewedGenres,
  required String? candidateContentRating,
  required List<String> candidateGenres,
}) {
  final viewedRank = contentRatingRank(viewedContentRating);
  if (viewedRank != null) {
    final candidateRank = contentRatingRank(candidateContentRating);
    if (candidateRank == null) return false;
    return candidateRank > viewedRank;
  }
  if (viewedGenres.isEmpty || candidateGenres.isEmpty) return false;
  final viewedLower = viewedGenres.map((g) => g.toLowerCase()).toSet();
  return !candidateGenres.any((g) => viewedLower.contains(g.toLowerCase()));
}
