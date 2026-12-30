/// Rich per-title models for the Seerr detail screen (BACKLOG-D-detail) —
/// deliberately separate from the lightweight [DiscoverMediaItem] used by
/// browse rows, which only carries what a poster card needs. Shapes below
/// are verified against a real Seerr server in `test_live/seerr/`.
library;

import 'discover_media_item.dart';

/// A cast member from `credits.cast` on `/api/v1/movie/{id}` or
/// `/api/v1/tv/{id}`. Movie entries also have a `castId`, TV entries don't —
/// neither is needed here, `id` (the person's TMDB id) is unique enough.
class SeerrCastMember {
  final int id;
  final String name;
  final String? character;
  final String? profilePath;

  const SeerrCastMember({required this.id, required this.name, this.character, this.profilePath});
}

/// A production company (movie) or network (TV) — same wire shape in both
/// cases: `{id, name, originCountry, logoPath}`.
class SeerrCompany {
  final int id;
  final String name;
  final String? logoPath;

  const SeerrCompany({required this.id, required this.name, this.logoPath});
}

/// One tile from `/api/v1/discover/genreslider/{movie|tv}` — that endpoint
/// returns a raw JSON array (not the usual `{results: [...]}` envelope) of
/// `{id, name, backdrops}`, verified live.
class SeerrGenreTile {
  final int id;
  final String name;
  final List<String> backdropPaths;

  const SeerrGenreTile({required this.id, required this.name, this.backdropPaths = const []});
}

/// One entry from a movie/TV detail response's `genres` array — kept as
/// `{id, name}` (not just the name) so a genre chip on the detail screen can
/// be tapped through to the same genre-filtered grid the Discover genre row
/// already opens.
class SeerrGenre {
  final int id;
  final String name;

  const SeerrGenre({required this.id, required this.name});
}

/// One TMDB keyword from `/api/v1/search/keyword` (Feature 47 phrase
/// search) — `{id, name}`, e.g. 3335 "halloween", 207317 "christmas".
class SeerrKeyword {
  final int id;
  final String name;

  const SeerrKeyword({required this.id, required this.name});
}

/// A person's bio/photo from `/api/v1/person/{id}` — shown at the top of
/// the filmography screen opened by tapping a cast member.
class SeerrPersonDetail {
  final int id;
  final String name;
  final String? biography;
  final String? profilePath;

  const SeerrPersonDetail({required this.id, required this.name, this.biography, this.profilePath});
}

/// One of a person's credits (Feature 44): the title, how many votes it has
/// on TMDB (to rank "Known for"), and — for crew — the job.
class SeerrPersonCredit {
  final DiscoverMediaItem item;
  final int voteCount;
  final String? job;

  const SeerrPersonCredit({required this.item, required this.voteCount, this.job});
}

/// A person's combined credits, cast and crew kept apart.
class SeerrPersonCredits {
  final List<SeerrPersonCredit> cast;
  final List<SeerrPersonCredit> crew;

  const SeerrPersonCredits({this.cast = const [], this.crew = const []});
}

/// The studio/network metadata bundled alongside `results` on
/// `/api/v1/discover/movies/studio/{id}` and `/api/v1/discover/tv/network/{id}`
/// — verified live. Letting the row fetch its own logo from this instead of
/// a curated image URL means the app never has to guess a TMDB logo path.
class SeerrCompanyPage {
  final SeerrCompany company;
  final List<DiscoverMediaItem> items;

  const SeerrCompanyPage({required this.company, required this.items});
}

/// One TV season, merging TMDB-sourced metadata (`name`/`episodeCount`,
/// always present) with Seerr's own per-season availability
/// (`status`/`status4k`, present once the title has any media record at
/// all — same gate as `mediaInfo` itself). [status]/[status4k] reuse
/// [RequestStatus] since Seerr's `MediaStatus` numbering is shared across
/// both a title's overall status and each season's own status/status4k
/// columns (`SeerrClient._mapMediaStatus`; per Overseerr's public source,
/// `server/entity/Season.ts`, as of 2026-09-19, not yet confirmed against a
/// live instance). Drives `SeerrRequestSheet`'s per-season checklist
/// (BACKLOG-Y3 phase 3) — a season already `available`/`partiallyAvailable`
/// (in whichever quality, SD or 4K, the sheet's toggle currently asks for)
/// is shown disabled rather than requestable again.
class SeerrSeason {
  final int seasonNumber;
  final String name;
  final int episodeCount;
  final RequestStatus status;
  final RequestStatus status4k;

  const SeerrSeason({
    required this.seasonNumber,
    required this.name,
    required this.episodeCount,
    this.status = RequestStatus.notRequested,
    this.status4k = RequestStatus.notRequested,
  });
}

/// Full detail for one title's detail screen — cast, studios/networks,
/// tagline, runtime, genre names. `item.overview`/`item.requestStatus` etc.
/// come from the same `DiscoverMediaItem` fields already used elsewhere.
class SeerrMediaDetail {
  final DiscoverMediaItem item;
  final String? tagline;
  final String? backdropPath;

  /// Movie runtime, or a TV show's typical episode runtime — both in
  /// minutes. Null when the server doesn't report one.
  final int? runtimeMinutes;

  final List<SeerrGenre> genres;

  /// `productionCompanies` (movie) or `networks` (TV).
  final List<SeerrCompany> studios;

  final List<SeerrCastMember> cast;

  /// Raw status string from the server, e.g. "Released" (movie) or
  /// "Returning Series" / "Ended" (TV) — shown as-is, no enum mapping
  /// needed since it's just informational text, not something the app
  /// branches on.
  final String? statusLabel;

  /// BBFC-style age rating (e.g. "12A", "15", "18"), GB preferred, falling
  /// back to US then any other reported country — see
  /// `SeerrClient._extractMovieCertification`/`_extractTvCertification` for
  /// the real wire shapes this comes from (movie `releases.results`, TV
  /// `contentRatings.results` — different shapes, verified live). Null when
  /// no country reported a non-empty certification.
  final String? certification;

  /// The GB certification alone (no US/other fallback), for BACKLOG-X4's
  /// strict UK rating cap - null when TMDB has no UK rating for the title.
  final String? ukCertification;

  /// TMDB's own community rating (0-10 scale), independent of whatever the
  /// media server's own metadata agent reports — same source used by
  /// [youtubeTrailerKey], so both come free of an extra TMDB key when Seerr
  /// is already configured (#29).
  final double? voteAverage;

  /// Best-match YouTube trailer id from TMDB's `videos` response, or null
  /// when the server reported none — see [SeerrClient._parseDetail].
  final String? youtubeTrailerKey;

  /// Empty for movies. Excludes season 0 ("Specials") — see
  /// [SeerrClient._parseSeasons]'s own doc comment.
  final List<SeerrSeason> seasons;

  const SeerrMediaDetail({
    required this.item,
    this.tagline,
    this.backdropPath,
    this.runtimeMinutes,
    this.genres = const [],
    this.studios = const [],
    this.cast = const [],
    this.statusLabel,
    this.certification,
    this.ukCertification,
    this.voteAverage,
    this.youtubeTrailerKey,
    this.seasons = const [],
  });
}
