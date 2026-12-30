/// UI-20: the rules for a profile's recent searches
/// (`SettingsService.recentSearchesForProfile`). They are private: nothing
/// logs, syncs or exports them.
library;

/// Where each profile's list is kept, followed by the profile id.
const recentSearchesPrefPrefix = 'recent_searches_';

const maxRecentSearches = 8;

/// [recent] (newest first) with [query] now at the front: trimmed, at least two
/// characters, once whatever its capitals, and no more than
/// [maxRecentSearches].
List<String> withRecentSearch(List<String> recent, String query) {
  final term = query.trim();
  if (term.length < 2) return recent;
  final same = term.toLowerCase();
  return [term, ...recent.where((t) => t.toLowerCase() != same)].take(maxRecentSearches).toList();
}
