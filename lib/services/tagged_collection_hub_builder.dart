import '../media/media_hub.dart';
import '../media/media_server_client.dart';
import '../utils/future_extensions.dart';
import 'jellyfin_client.dart';
import 'tagged_collection_filter.dart';
import 'row_item_limit.dart';

/// Prefix on every [MediaHub.id] this builder produces — lets callers that
/// need to reorder tagged rows relative to native ones (BACKLOG-P2/P3: shown
/// first) identify them without a separate marker field on [MediaHub].
const taggedRowHubIdPrefix = 'taggedRow.';

/// Fetches and builds one [MediaHub] per real, non-empty tagged row
/// (collection, playlist, or item-level tag, per [source]) visible to
/// [client]'s connected user in [context]. Shared by `DataAggregationService`
/// (multi-server, BACKLOG-P2's home rows) and `LibraryRecommendedTab`
/// (single-server, BACKLOG-P3's library rows) so the fetch+filter+hub-
/// building logic isn't duplicated between them. Rows with zero items are
/// dropped rather than shown as an empty shelf.
///
/// [tagName] is required (and only meaningful) when
/// [source] is [TaggedRowSource.tags] — the one item-level tag the user
/// picked in Settings (BACKLOG-P7). Unlike collections/playlists, this
/// produces at most one hub, not a list of admin-curated ones.
///
/// [libraryId] scopes a [TaggedRowSource.tags] row to one specific library
/// (Jellyfin `ParentId`) — only meaningful (and only passed by callers) for
/// the library-tab contexts, not [TaggedCollectionContext.home]. Without it,
/// a user with two Movie libraries would see the exact same tag-matched
/// items duplicated in both libraries' rows, since the underlying query has
/// no other way to distinguish which library an item belongs to.
Future<List<MediaHub>> fetchTaggedCollectionHubs(
  JellyfinClient client, {
  required TaggedCollectionContext context,
  required TaggedRowSource source,
  String? tagName,
  int? limit,
  String? serverId,
  String? libraryId,
}) async {
  if (source == TaggedRowSource.tags) {
    final tag = tagName?.trim() ?? '';
    if (tag.isEmpty) return const [];
    final effectiveLimit = limit ?? RowItemLimit.fetchSize();

    // Home isn't restricted to one media kind, so a tag spanning both movies
    // and shows is split into two rows here rather than shown as one mixed
    // row — matches how the library tabs already present tag rows. Home has
    // no single library to scope to, so no ParentId is applied here.
    if (context == TaggedCollectionContext.home) {
      const kinds = [
        (types: 'Movie', suffix: 'movies', context: TaggedCollectionContext.libraryMovies),
        (types: 'Series', suffix: 'tv', context: TaggedCollectionContext.libraryTv),
      ];
      // Both rows load together, not one after the other (E7 review).
      final results = await Future.wait(
        kinds.map((kind) => client.fetchLatestItemsByTag(tag, includeItemTypes: kind.types, limit: effectiveLimit)),
      );
      final hubs = <MediaHub>[];
      for (var k = 0; k < kinds.length; k++) {
        final kind = kinds[k];
        final items = results[k];
        if (items.isEmpty) continue;
        hubs.add(
          MediaHub(
            id: '$taggedRowHubIdPrefix$tag.${kind.suffix}',
            identifier: '$taggedRowHubIdPrefix$tag.${kind.suffix}',
            title: _titleForTagRow(tag, kind.context),
            type: 'mixed',
            items: items,
            size: items.length,
            more: false,
            serverId: serverId,
          ),
        );
      }
      return hubs;
    }

    final items = await client.fetchLatestItemsByTag(
      tag,
      includeItemTypes: _includeItemTypesFor(context),
      parentId: libraryId,
      limit: effectiveLimit,
    );
    if (items.isEmpty) return const [];
    return [
      MediaHub(
        id: '$taggedRowHubIdPrefix$tag',
        identifier: '$taggedRowHubIdPrefix$tag',
        title: _titleForTagRow(tag, context),
        type: 'mixed',
        items: items,
        size: items.length,
        more: false,
        serverId: serverId,
      ),
    ];
  }

  final allTagged = source == TaggedRowSource.playlists
      ? await client.fetchAllTaggedPlaylists()
      : await client.fetchAllTaggedBoxSets();
  final matched = TaggedCollectionFilter.filterForContext(
    allTagged,
    context: context,
    currentUserName: client.connection.userName,
  );

  // Four rows at a time, in their order. A row's error is deliberately not
  // caught: it fails the whole call, and DiscoverProvider then keeps the last
  // good rows instead of showing the list with one row missing.
  return collectInBatches(
    matched,
    concurrency: 4,
    lookup: (row) async {
      final page = source == TaggedRowSource.playlists
          ? await client.fetchPlaylistPage(row.id, size: limit ?? RowItemLimit.fetchSize())
          : await client.fetchCollectionPage(row.id, size: limit ?? RowItemLimit.fetchSize());
      if (page.items.isEmpty) return null;
      return MediaHub(
        id: '$taggedRowHubIdPrefix${row.id}',
        identifier: '$taggedRowHubIdPrefix${row.id}',
        title: row.title ?? '',
        type: 'mixed',
        items: page.items,
        size: page.totalCount,
        more: page.totalCount > page.items.length,
        serverId: serverId,
      );
    },
  );
}

/// `Movie`/`Series` restrict a tag-row query to the right media kind per
/// screen — confirmed necessary (2026-08-14): Jellyfin's own tag-filtered
/// browse mixes movies and shows together with no implicit type scoping, so
/// this app applies its own restriction rather than relying on any Jellyfin
/// default. `null` for [TaggedCollectionContext.home] — no restriction, any
/// tagged item can show there regardless of kind.
String? _includeItemTypesFor(TaggedCollectionContext context) => switch (context) {
  TaggedCollectionContext.libraryMovies => 'Movie',
  TaggedCollectionContext.libraryTv => 'Series',
  TaggedCollectionContext.home => null,
};

String _titleForTagRow(String tag, TaggedCollectionContext context) {
  final displayTag = _capitalizeFirst(tag);
  return switch (context) {
    TaggedCollectionContext.libraryMovies => "$displayTag's Movies",
    TaggedCollectionContext.libraryTv => "$displayTag's TV Shows",
    TaggedCollectionContext.home => displayTag,
  };
}

/// Jellyfin tags are conventionally lowercase (they're not proper nouns to
/// the server), but a row title reads better capitalized — matches how
/// native hub titles ("Recently Added", ...) are cased. Only the first
/// character changes; the tag itself (used for matching/queries) stays
/// exactly as the user entered or picked it.
String _capitalizeFirst(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
