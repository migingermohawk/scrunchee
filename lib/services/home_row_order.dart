/// BACKLOG-D20: reconciles the user's saved Home row order/visibility
/// against whichever rows actually exist right now. Native and tagged hub
/// rows are dynamic — they can appear or disappear as the server's data or
/// the user's tag/collection config changes — so the stored order can't be
/// treated as the full picture; it's only ever a preference over whatever is
/// currently live.
library;

/// Fixed sentinel ids for rows that aren't backed by a `MediaHub` — the
/// single Home Continue Watching row (BACKLOG-D20: deliberately not the
/// per-library `home.continue`/`library.<id>.continue` hub variants; the
/// user asked for "just the one already in Home, no change") and the three
/// Seerr Discovery sections, each independently positionable even though
/// their group visibility stays governed by the single showSeerrRowsOnHome
/// toggle (BACKLOG-D20: "keep them as single layer for now").
const continueWatchingRowId = 'continue_watching';
const seerrTrendingMoviesRowId = 'seerrTrendingMovies';
const seerrTrendingTvRowId = 'seerrTrendingTv';
const seerrMyRequestsRowId = 'seerrMyRequests';

/// BACKLOG-U1: Trakt's personalized recommendations row — joins the same
/// reorderable "Seerr block" group as the three ids above (see
/// `HomeRowOrderScreen`'s doc comment for why that's one group, not
/// interleaved with native hubs) rather than becoming a new group of its
/// own; it depends on Seerr to resolve posters/status either way.
const traktRecommendationsRowId = 'traktRecommendations';

/// BACKLOG-U8: scrob's own personalized recommendations row — same
/// reasoning/group as [traktRecommendationsRowId] above, just a separate,
/// independently positionable row (the two are complementary signals, not
/// a replacement for each other — see BACKLOG-U8's backlog entry).
const scrobRecommendationsRowId = 'scrobRecommendations';

/// Feature 48 / BACKLOG-AA31: a season's two Home rows. The library row
/// joins the Continue Watching + hubs group (its items are the library's
/// own); the to-request row joins the Seerr block. Ids are per season, not
/// per year, so a row the user moved or hid stays put next year.
///
/// The library row is a server-less synthetic `MediaHub` with
/// [seasonalLibraryHubIdentifier] as its identifier, and Home keys hubs by
/// `MediaHub.homeRowId` (`serverId:identifier`) — hence the leading colon.
String seasonalLibraryHubIdentifier(String seasonKey) => 'seasonal_library_$seasonKey';
String seasonalLibraryRowId(String seasonKey) => ':${seasonalLibraryHubIdentifier(seasonKey)}';
String seasonalRequestRowId(String seasonKey) => 'seasonal_request_$seasonKey';

/// A season's row, or the slot standing for them all ([seasonalRowsSlotId]
/// — declared below).
bool isSeasonalRowId(String id) =>
    id == 'seasonalRows' || id.startsWith(':seasonal_library_') || id.startsWith('seasonal_request_');

/// One slot standing for all of a user's tagged rows (tag, collection or
/// playlist rows, movies and TV), wherever it sits in a stored order or the
/// hidden list. A tagged row's own id embeds that user's tag or collection
/// id, so a server-wide order from the plugin can't name it; this slot
/// stays the same whatever each user picks (user, 2026-10-16).
const taggedRowsSlotId = 'taggedRows';

/// One slot standing for all the active seasons' rows: each season's "in
/// your library" row, then its "to request" row (user, 2026-10-16: one
/// "Seasons" option in the plugin's Home row order, like [taggedRowsSlotId]).
const seasonalRowsSlotId = 'seasonalRows';

/// A tagged row's `MediaHub.homeRowId` (`serverId:taggedRow.…`).
bool isTaggedRowId(String id) => id.contains(':taggedRow.') || id.startsWith('taggedRow.');

/// Row ids that are the same on every server — the plugin sends them as
/// they are, so the sync mustn't prefix a server id onto them (a prefixed
/// `seerrMyRequests` matched no row, so the plugin's order and hiding of
/// the Seerr/scrob rows never applied).
bool isServerlessHomeRowId(String id) =>
    id == continueWatchingRowId ||
    id == taggedRowsSlotId ||
    id == seasonalRowsSlotId ||
    isSeerrBlockRowId(id) ||
    isSeasonalRowId(id);

/// BACKLOG-AA36: rewrites `<serverId>:<fixed id>` to the bare fixed id for
/// every id [isServerlessHomeRowId] covers. Before Feature 48's round 5 fix
/// the plugin sync prefixed the server id onto the Seerr/scrob row ids; a
/// profile on a manual Home row order is skipped by the sync, so its saved
/// order and hidden list kept those ids, which match no row. Idempotent;
/// library rows and the colon-led seasonal library rows are left alone.
List<String> stripStaleServerPrefixes(List<String> ids) {
  final out = <String>[];
  for (final id in ids) {
    final colon = id.indexOf(':');
    final bare = colon > 0 ? id.substring(colon + 1) : id;
    final fixed = colon > 0 && isServerlessHomeRowId(bare) && !bare.startsWith(':');
    final result = fixed ? bare : id;
    if (!out.contains(result)) out.add(result);
  }
  return out;
}

/// A row id from the plugin as Home knows it: the fixed ones as they are,
/// a season's library row with its leading colon (the plugin sends
/// `seasonal_library_<key>`, see [seasonalLibraryRowId]), and every library
/// row prefixed with [serverId].
String composePluginHomeRowId(String rawId, String serverId) {
  if (rawId.startsWith('seasonal_library_')) return ':$rawId';
  return isServerlessHomeRowId(rawId) ? rawId : '$serverId:$rawId';
}

/// The Seerr-block rows (see `HomeRowOrderScreen`), seasonal to-request
/// rows included.
bool isSeerrBlockRowId(String id) =>
    id == seerrTrendingMoviesRowId ||
    id == seerrTrendingTvRowId ||
    id == seerrMyRequestsRowId ||
    id == traktRecommendationsRowId ||
    id == scrobRecommendationsRowId ||
    id.startsWith('seasonal_request_');

/// A single Home row's stable id plus the label to show for it wherever it's
/// picked from a list (the row-order settings screen today).
class HomeRowDescriptor {
  final String id;
  final String label;
  const HomeRowDescriptor({required this.id, required this.label});
}

/// Builds the live, default-ordered row list — the same shape both Home's
/// actual rendering and the row-order settings screen need, kept as one pure
/// function (no Flutter/provider imports) so the two can never drift on what
/// "currently exists" means. Callers supply already-resolved availability
/// flags and i18n'd labels rather than raw provider/hub objects, so this
/// stays trivially testable.
List<HomeRowDescriptor> buildLiveHomeRowDescriptors({
  required bool showContinueWatching,
  required String continueWatchingLabel,
  required List<({String id, String label})> hubs,
  required bool showSeerrRows,
  required bool trendingMoviesAvailable,
  required String trendingMoviesLabel,
  required bool trendingTvAvailable,
  required String trendingTvLabel,
  required bool myRequestsAvailable,
  required String myRequestsLabel,
  bool traktRecommendationsAvailable = false,
  String traktRecommendationsLabel = '',
  bool scrobRecommendationsAvailable = false,
  String scrobRecommendationsLabel = '',
  List<({String id, String label})> seasonalRequestRows = const [],
}) {
  final descriptors = <HomeRowDescriptor>[];
  if (showContinueWatching) {
    descriptors.add(HomeRowDescriptor(id: continueWatchingRowId, label: continueWatchingLabel));
  }
  for (final hub in hubs) {
    descriptors.add(HomeRowDescriptor(id: hub.id, label: hub.label));
  }
  // Feature 48: seasonal to-request rows show even with Seerr rows off.
  for (final row in seasonalRequestRows) {
    descriptors.add(HomeRowDescriptor(id: row.id, label: row.label));
  }
  if (showSeerrRows) {
    if (traktRecommendationsAvailable) {
      descriptors.add(HomeRowDescriptor(id: traktRecommendationsRowId, label: traktRecommendationsLabel));
    }
    if (scrobRecommendationsAvailable) {
      descriptors.add(HomeRowDescriptor(id: scrobRecommendationsRowId, label: scrobRecommendationsLabel));
    }
    if (trendingMoviesAvailable) {
      descriptors.add(HomeRowDescriptor(id: seerrTrendingMoviesRowId, label: trendingMoviesLabel));
    }
    if (trendingTvAvailable) {
      descriptors.add(HomeRowDescriptor(id: seerrTrendingTvRowId, label: trendingTvLabel));
    }
    if (myRequestsAvailable) {
      descriptors.add(HomeRowDescriptor(id: seerrMyRequestsRowId, label: myRequestsLabel));
    }
  }
  return descriptors;
}

/// Orders [liveRowIds] (already in their natural/default sequence) by
/// [storedOrder] where possible, appends any live row [storedOrder] doesn't
/// mention (new rows default to their natural position, at the end), and
/// drops anything in [hiddenIds]. The exception is a seasonal row
/// ([isSeasonalRowId]) the stored order doesn't mention yet: it goes near
/// the top — straight after Continue Watching, or first without it — since
/// it's only around for a few weeks (Feature 48). Stale entries in [storedOrder] that no
/// longer correspond to a live row are silently ignored rather than erroring
/// — a removed tag/collection or a hub the server stopped returning
/// shouldn't need any cleanup step of its own.
List<String> resolveHomeRowOrder({
  required List<String> liveRowIds,
  required List<String> storedOrder,
  required Set<String> hiddenIds,
}) {
  // Each slot stands for every live row of its kind the order doesn't name
  // on its own: tagged rows in their natural order, seasonal rows season by
  // season with the library row first.
  for (final (slot, rows) in [
    (taggedRowsSlotId, liveRowIds.where(isTaggedRowId).toList()),
    (seasonalRowsSlotId, _libraryFirstBySeason(liveRowIds.where(isSeasonalRowId).toList())),
  ]) {
    // A list that has the slot itself as a row (Home Row Order's own
    // grouped list) keeps it as one.
    if (liveRowIds.contains(slot)) continue;
    if (storedOrder.contains(slot)) {
      final named = storedOrder.toSet();
      storedOrder = [
        for (final id in storedOrder)
          if (id == slot) ...rows.where((r) => !named.contains(r)) else id,
      ];
    }
    if (hiddenIds.contains(slot)) hiddenIds = {...hiddenIds, ...rows};
  }
  final liveSet = liveRowIds.toSet();
  final resolved = <String>[];
  for (final id in storedOrder) {
    if (liveSet.contains(id) && !hiddenIds.contains(id)) resolved.add(id);
  }
  final storedSet = storedOrder.toSet();
  final newSeasonal = <String>[];
  for (final id in liveRowIds) {
    if (storedSet.contains(id) || hiddenIds.contains(id)) continue;
    (isSeasonalRowId(id) ? newSeasonal : resolved).add(id);
  }
  resolved.insertAll(resolved.indexOf(continueWatchingRowId) + 1, newSeasonal);
  return resolved;
}

/// [seasonalIds] grouped by season (in the order each season first
/// appears), its library row before its request row.
List<String> _libraryFirstBySeason(List<String> seasonalIds) {
  String seasonOf(String id) => id.replaceFirst(':seasonal_library_', '').replaceFirst('seasonal_request_', '');
  final seasons = <String>[];
  for (final id in seasonalIds) {
    if (!seasons.contains(seasonOf(id))) seasons.add(seasonOf(id));
  }
  return [
    for (final season in seasons) ...[
      if (seasonalIds.contains(seasonalLibraryRowId(season))) seasonalLibraryRowId(season),
      if (seasonalIds.contains(seasonalRequestRowId(season))) seasonalRequestRowId(season),
    ],
  ];
}

/// The slot a row is shown under in Home Row Order lists (the app's and the
/// plugin's): every tagged row under [taggedRowsSlotId], every seasonal row
/// under [seasonalRowsSlotId], anything else as itself.
String homeRowOrderEntryId(String id) {
  if (isTaggedRowId(id)) return taggedRowsSlotId;
  if (isSeasonalRowId(id)) return seasonalRowsSlotId;
  return id;
}
