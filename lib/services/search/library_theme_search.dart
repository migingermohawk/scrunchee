import '../../media/discover_media_item.dart';
import '../../media/ids.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../providers/multi_server_provider.dart';
import '../../utils/future_extensions.dart';
import '../../utils/app_logger.dart';
import '../../utils/external_ids.dart';
import 'phrase_query.dart';

/// Feature 47 / BACKLOG-AA30: what a library server can answer for a phrase
/// search. Jellyfin only — Scrunchee is Jellyfin + Seerr first.
abstract interface class LibraryThemeClient {
  /// Titles carrying any of [tags].
  Future<List<MediaItem>> fetchItemsByTags(
    List<String> tags, {
    required bool movies,
    required bool shows,
    bool byRating,
    int limit,
  });

  /// The library copies of [tmdbIds], in that order; missing ones left out.
  Future<List<MediaItem>> fetchItemsByTmdbIds(List<int> tmdbIds, {required bool isShow});

  /// Every collection (BoxSet) on the server.
  Future<List<MediaItem>> fetchAllTaggedBoxSets();

  Future<List<MediaItem>> fetchChildren(String parentId);
}

/// A collection whose name matches the phrase's theme ("Halloween",
/// "Christmas Favourites"), with its titles of the asked-for kinds.
class LibraryThemeCollection {
  final MediaItem collection;
  final List<MediaItem> items;

  const LibraryThemeCollection(this.collection, this.items);
}

/// What the library holds for a phrase's theme.
class LibraryThemeResult {
  final List<LibraryThemeCollection> collections;

  /// Titles tagged with the theme (TMDB keywords from the NFO Manager's
  /// enrichment, or the server's own tags), narrowed to the phrase's
  /// genres.
  final List<MediaItem> tagged;

  const LibraryThemeResult({this.collections = const [], this.tagged = const []});

  static const empty = LibraryThemeResult();

  bool get isEmpty => collections.isEmpty && tagged.isEmpty;
}

/// The TMDB id off a Jellyfin item's `ProviderIds`, for de-duping against
/// Seerr's results and the Discovery watched / Not interested checks.
int? libraryItemTmdbId(MediaItem item) {
  final providerIds = item.raw?['ProviderIds'];
  return providerIds is Map<String, Object?> ? ExternalIds.fromJellyfinProviderIds(providerIds).tmdb : null;
}

bool _isMovie(MediaItem item) => item.kind == MediaKind.movie;
bool _isShow(MediaItem item) => item.kind == MediaKind.show;

bool _wanted(MediaItem item, PhraseQuery phrase) =>
    (phrase.wantsMovies && _isMovie(item)) || (phrase.wantsTv && _isShow(item));

/// Every genre the phrase names, by any of its names (movie, TV or the word
/// typed) — the server's genres come from TMDB via NFOs, so movies say
/// "Action" and shows "Action & Adventure".
bool _hasGenres(MediaItem item, PhraseQuery phrase) {
  if (phrase.genres.isEmpty) return true;
  final genres = {for (final g in item.genres ?? const <String>[]) g.toLowerCase()};
  return phrase.genres.every(
    (g) => genres.contains(g.movieName.toLowerCase()) || (g.tvName != null && genres.contains(g.tvName!.toLowerCase())),
  );
}

/// A collection matches when its name contains the theme as whole words
/// ("Halloween Collection", "Christmas Favourites") — never part of a word.
bool collectionMatchesTheme(String name, String theme) {
  final pattern = RegExp('(^|[^a-z0-9])${RegExp.escape(theme.toLowerCase())}(\$|[^a-z0-9])');
  return pattern.hasMatch(name.toLowerCase());
}

List<LibraryThemeClient> _themeClients(MultiServerProvider multiServer) => [
  for (final serverId in multiServer.onlineServerIds)
    if (multiServer.getClientForServer(ServerId(serverId)) case final LibraryThemeClient client) client,
];

const _collectionConcurrency = 4;

/// Library side of a phrase search: tags and collections matching the theme.
/// Genre-only phrases ("recommend an action movie") have no theme, so they're
/// left to Seerr. One server failing just leaves its titles out.
///
/// [includeCollections] false skips the server-wide BoxSet query, which can
/// hang a Jellyfin server whose database is unhealthy (F-OPS1) — its timeout
/// then reads as the server dropping and forces a reconnect. Feature 48's
/// seasonal rows run this unasked on every Home load, so they skip it.
Future<LibraryThemeResult> searchLibraryTheme(
  MultiServerProvider multiServer,
  PhraseQuery phrase, {
  bool includeCollections = true,
}) async {
  final theme = phrase.theme;
  if (!phrase.isPhrase || theme == null) return LibraryThemeResult.empty;

  final collections = <LibraryThemeCollection>[];
  final tagged = <MediaItem>[];
  for (final client in _themeClients(multiServer)) {
    try {
      final (boxSets, items) = await (
        includeCollections ? client.fetchAllTaggedBoxSets() : Future.value(const <MediaItem>[]),
        client.fetchItemsByTags(
          // Tags are matched case-insensitively by Jellyfin; the capitalised
          // form is belt and braces for hand-typed ones ("Halloween").
          {theme, _capitalise(theme)}.toList(),
          movies: phrase.wantsMovies,
          shows: phrase.wantsTv,
          byRating: phrase.sort == PhraseSort.rated,
        ),
      ).wait;
      // Matching collections open a few at a time, not one after another
      // (E7 review); a few, not all, to stay gentle on a struggling server.
      collections.addAll(
        await collectInBatches(
          boxSets.where((b) => collectionMatchesTheme(b.title ?? '', theme)).toList(),
          concurrency: _collectionConcurrency,
          lookup: (boxSet) async {
            final wanted = (await client.fetchChildren(boxSet.id)).where((item) => _wanted(item, phrase)).toList();
            return wanted.isEmpty ? null : LibraryThemeCollection(boxSet, wanted);
          },
        ),
      );
      tagged.addAll(items.where((i) => _wanted(i, phrase) && _hasGenres(i, phrase)));
    } catch (e) {
      appLogger.w('Library theme search failed', error: e);
    }
  }
  return LibraryThemeResult(collections: collections, tagged: tagged);
}

/// Seerr's "in your library" titles as the library's own copies, so the
/// group renders like every other library row (poster, watched state, play).
/// Returns the copies found and the titles no server had a copy of.
Future<(List<MediaItem>, List<DiscoverMediaItem>)> resolveLibraryCopies(
  MultiServerProvider multiServer,
  List<DiscoverMediaItem> items,
) async {
  if (items.isEmpty) return (const <MediaItem>[], const <DiscoverMediaItem>[]);
  final found = <(DiscoverMediaKind, int), MediaItem>{};
  for (final client in _themeClients(multiServer)) {
    for (final kind in DiscoverMediaKind.values) {
      final ids = [
        for (final i in items)
          if (i.mediaType == kind && !found.containsKey((kind, i.tmdbId))) i.tmdbId,
      ];
      if (ids.isEmpty) continue;
      try {
        for (final copy in await client.fetchItemsByTmdbIds(ids, isShow: kind == DiscoverMediaKind.tv)) {
          final tmdbId = libraryItemTmdbId(copy);
          if (tmdbId != null) found[(kind, tmdbId)] = copy;
        }
      } catch (e) {
        appLogger.w('Library copy lookup failed', error: e);
      }
    }
  }
  return (
    [for (final i in items) ?found[(i.mediaType, i.tmdbId)]],
    [
      for (final i in items)
        if (!found.containsKey((i.mediaType, i.tmdbId))) i,
    ],
  );
}

String _capitalise(String text) =>
    text.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
