/// A small, hand-picked list of well-known studio/network TMDB ids for the
/// Discover Movies/TV "Studios"/"Networks" tile rows.
///
/// Seerr has no "list all studios/networks" endpoint — Overseerr's own
/// frontend hardcodes exactly this kind of curated tile list too. Every id
/// below (and its name/logo) was confirmed live against a real Seerr server
/// via `/api/v1/discover/movies/studio/{id}` / `/api/v1/discover/tv/network/{id}`
/// before being added here — the *name* is just a fallback label used only
/// until that live call returns the server's own name/logo for the tile.
library;

class SeerrCatalogEntry {
  final int id;
  final String fallbackName;

  const SeerrCatalogEntry({required this.id, required this.fallbackName});
}

const curatedStudios = [
  SeerrCatalogEntry(id: 420, fallbackName: 'Marvel Studios'),
  SeerrCatalogEntry(id: 2, fallbackName: 'Walt Disney Pictures'),
  SeerrCatalogEntry(id: 3, fallbackName: 'Pixar'),
  SeerrCatalogEntry(id: 1, fallbackName: 'Lucasfilm'),
  SeerrCatalogEntry(id: 174, fallbackName: 'Warner Bros. Pictures'),
  SeerrCatalogEntry(id: 33, fallbackName: 'Universal Pictures'),
  SeerrCatalogEntry(id: 4, fallbackName: 'Paramount Pictures'),
  SeerrCatalogEntry(id: 25, fallbackName: '20th Century Studios'),
  SeerrCatalogEntry(id: 521, fallbackName: 'DreamWorks Animation'),
  SeerrCatalogEntry(id: 6704, fallbackName: 'Illumination'),
];

const curatedNetworks = [
  SeerrCatalogEntry(id: 213, fallbackName: 'Netflix'),
  SeerrCatalogEntry(id: 49, fallbackName: 'HBO'),
  SeerrCatalogEntry(id: 2739, fallbackName: 'Disney+'),
  SeerrCatalogEntry(id: 1024, fallbackName: 'Prime Video'),
  SeerrCatalogEntry(id: 2552, fallbackName: 'Apple TV+'),
  SeerrCatalogEntry(id: 453, fallbackName: 'Hulu'),
  SeerrCatalogEntry(id: 88, fallbackName: 'FX'),
  SeerrCatalogEntry(id: 6, fallbackName: 'NBC'),
];
