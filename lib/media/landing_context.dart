import 'discover_media_item.dart';
import 'media_backend.dart';
import 'library_query.dart';
import 'media_kind.dart';

/// What a Library chip's name should be looked up as on TMDB (it has no TMDB
/// id of its own).
enum LandingLookup { genre, company }

/// One row on a landing page (Feature 44 / BACKLOG-AA21).
enum LandingRow {
  /// The user's own library: a Library genre/studio slice, or a Library
  /// person's titles.
  inLibrary,
  popular,
  topRated,
  newReleases,
  comingSoon,

  /// Person pages only.
  knownFor,
  movies,
  tv,
  crew,
}

/// What a landing page is about. Every genre / studio / network / platform /
/// cast tap in Library and Discovery opens one `ContextLandingScreen` with
/// one of these; the rows it shows follow from it ([rows]).
sealed class LandingContext {
  final String title;

  const LandingContext({required this.title});

  List<LandingRow> get rows;
}

/// The user's own library slice behind a Library genre/studio chip — the
/// "In your library" row, whose View All is today's Library grid.
class LandingLibrarySlice {
  final String libraryId;
  final String serverId;
  final String? serverName;
  final MediaBackend backend;
  final LibraryQuery baseQuery;
  final MediaKind? libraryKind;

  const LandingLibrarySlice({
    required this.libraryId,
    required this.serverId,
    this.serverName,
    required this.backend,
    required this.baseQuery,
    this.libraryKind,
  });
}

/// A genre, studio, network or streaming platform. [kind] is the side the
/// page shows: it follows where the page was opened from (decided
/// 2026-10-17; the Movies | TV switch was tried and removed the same day —
/// confusing in context, user). The TMDB ids can all be null for a Library
/// chip with no TMDB match, which leaves just the library row.
class CatalogLanding extends LandingContext {
  final DiscoverMediaKind kind;
  final int? genreId;
  final int? studioId;
  final int? networkId;
  final int? watchProviderId;

  /// Hero art: a studio/network/platform logo (TMDB path), if any.
  final String? logoPath;
  final LandingLibrarySlice? library;

  /// Set for a Library chip: the screen looks [title] up as this (exact
  /// name match) before loading the catalog rows; no match leaves the
  /// library row alone.
  final LandingLookup? lookup;

  const CatalogLanding({
    required super.title,
    required this.kind,
    this.genreId,
    this.studioId,
    this.networkId,
    this.watchProviderId,
    this.logoPath,
    this.library,
    this.lookup,
  });

  /// This page with the ids a lookup found.
  CatalogLanding resolved({int? genreId, int? studioId, int? networkId, String? logoPath}) => CatalogLanding(
    title: title,
    kind: kind,
    genreId: genreId ?? this.genreId,
    studioId: studioId ?? this.studioId,
    networkId: networkId ?? this.networkId,
    watchProviderId: watchProviderId,
    logoPath: logoPath ?? this.logoPath,
    library: library,
  );

  bool get hasCatalog => genreId != null || studioId != null || networkId != null || watchProviderId != null;

  @override
  List<LandingRow> get rows => [
    if (library != null) LandingRow.inLibrary,
    if (hasCatalog) ...[
      LandingRow.popular,
      LandingRow.topRated,
      LandingRow.newReleases,
      // Nothing is on a streaming platform before it's released.
      if (watchProviderId == null) LandingRow.comingSoon,
    ],
  ];
}

/// A person (cast or crew). [tmdbPersonId] drives the Discovery rows and bio;
/// [libraryPersonId] adds "In your library" first (a Library cast tap).
class PersonLanding extends LandingContext {
  final int? tmdbPersonId;
  final String? profilePath;
  final String? libraryPersonId;
  final String? serverId;
  final String? serverName;
  final MediaBackend? backend;

  const PersonLanding({
    required super.title,
    this.tmdbPersonId,
    this.profilePath,
    this.libraryPersonId,
    this.serverId,
    this.serverName,
    this.backend,
  });

  /// A Library person's TMDB id is looked up by the page, so their
  /// Discovery rows are listed too (empty ones just don't show).
  @override
  List<LandingRow> get rows => [
    if (libraryPersonId != null) LandingRow.inLibrary,
    if (tmdbPersonId != null || libraryPersonId != null) ...[
      LandingRow.knownFor,
      LandingRow.movies,
      LandingRow.tv,
      LandingRow.crew,
    ],
  ];
}
