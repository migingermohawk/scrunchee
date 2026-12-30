import '../media/media_item.dart';
import '../utils/media_label_matcher.dart';

/// Where a tagged collection can be shown — maps 1:1 to the reserved
/// Jellyfin collection tags from BACKLOG-P1's spec (Track P, Feature 18).
enum TaggedCollectionContext {
  home('home'),
  libraryMovies('lib-movies'),
  libraryTv('lib-tv');

  const TaggedCollectionContext(this.tag);

  final String tag;
}

/// Which mechanism backs a tagged row. `collections`/`playlists` follow the
/// original spec — tag a *container* item with a reserved context tag.
/// `tags` (BACKLOG-P7) is a different, simpler mechanism: the user picks one
/// ordinary item-level tag (e.g. a genre/mood tag already on their movies
/// and shows) directly in Scrunchee's own settings, and the row becomes
/// "the latest N items carrying that tag" — no container item, no reserved
/// context tags, filtered to the right media kind per screen automatically.
enum TaggedRowSource { collections, playlists, tags }

/// Filters/orders server-wide tagged rows (from
/// `JellyfinClient.fetchAllTaggedBoxSets()` or `fetchAllTaggedPlaylists()`)
/// down to what a given user should see in a given context. Deliberately not
/// Jellyfin-specific in its own logic — it only reads `MediaItem.labels`, the
/// same unified field Plex labels also map onto — even though only Jellyfin
/// populates BoxSets/Playlists this way today.
class TaggedCollectionFilter {
  TaggedCollectionFilter._();

  static const _reservedContextTags = {'home', 'lib-movies', 'lib-tv'};

  /// [allCollections] must already be `SortName`-ordered (server-side, via
  /// `fetchAllTaggedBoxSets`'s `SortBy=SortName`) — filtering here preserves
  /// input order rather than re-sorting, since `MediaItem` doesn't carry a
  /// `sortName` field to sort by client-side.
  ///
  /// A collection is included when it carries [context]'s tag AND either
  /// carries no other non-reserved tag, or one of its other tags matches
  /// [currentUserName] case-insensitively. A collection tagged for a
  /// different (or no-longer-existing) user is excluded the same way —
  /// there's no need to distinguish "restricted to someone else" from "a
  /// stale tag from a renamed/deleted user": either way it simply doesn't
  /// match [currentUserName], so it's silently excluded, never an error.
  static List<MediaItem> filterForContext(
    List<MediaItem> allCollections, {
    required TaggedCollectionContext context,
    required String currentUserName,
  }) {
    return allCollections.where((item) {
      if (!MediaLabelMatcher.hasLabel(item.labels, context.tag)) return false;

      final restrictionTags = (item.labels ?? const [])
          .where((label) => !_reservedContextTags.contains(label.trim().toLowerCase()))
          .toList();
      if (restrictionTags.isEmpty) return true;

      return MediaLabelMatcher.hasLabel(restrictionTags, currentUserName);
    }).toList();
  }
}
