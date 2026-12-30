/// The tabs a library screen can show. `recommended`/`browse` are always
/// available (subject to `MediaLibrary.isShared`); every type is
/// user-hideable (BACKLOG-V1's tab visibility settings, extended to
/// Recommended/Browse 2026-10-05) and user-reorderable (their
/// default-tab-on-open follow-up). `watched` (BACKLOG-Y35) lists this
/// library's fully-watched items in the same grid Browse uses.
enum LibraryTabType { recommended, browse, genres, collections, playlists, watched }

/// Turns a stored list of `LibraryTabType.name` strings into a full,
/// deduplicated order over every tab type: unknown names (stale data) are
/// dropped, and any type missing from [storedNames] (e.g. one added to the
/// app after the order was saved) is appended at the end in
/// enum-declaration order — so a partially-stale or empty stored list still
/// resolves to a complete order.
List<LibraryTabType> resolveTabOrderList(List<String> storedNames) {
  final ordered = <LibraryTabType>[];
  for (final name in storedNames) {
    final type = LibraryTabType.values.where((t) => t.name == name).firstOrNull;
    if (type != null && !ordered.contains(type)) ordered.add(type);
  }
  for (final type in LibraryTabType.values) {
    if (!ordered.contains(type)) ordered.add(type);
  }
  return ordered;
}
