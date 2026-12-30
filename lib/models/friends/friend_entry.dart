import '../../providers/scrob_ratings_provider.dart';
import '../../providers/trakt_friends_activity_provider.dart';
import '../scrob/scrob_watcher.dart';

/// Which tracker a [FriendEntry] came from. A new tracker with friend data
/// adds a value here and a `from…` constructor, nothing else (BACKLOG-AA32).
enum FriendSource { scrob, trakt }

/// One friend's activity on one title, merged across everything that tracker
/// knows: that they watched it (and when), their rating, their review
/// (Feature 55 / BACKLOG-AA32). The detail pages' single "Friends" rail
/// draws one card per entry.
class FriendEntry {
  final FriendSource source;

  /// Unique within [source]: the scrob user id, or the Trakt username.
  final String key;
  final String displayName;
  final String? avatarUrl;

  /// On the 0-10 scale (scrob's own; Trakt's 1-10 integers fit it).
  final double? rating;
  final String? review;

  /// When the friend last watched it, if they did.
  final DateTime? watchedAt;

  /// When they rated it, if they did — only used to order the rail when
  /// [watchedAt] is unknown.
  final DateTime? ratedAt;

  /// Set for scrob friends: opens their profile page.
  final int? scrobUserId;

  /// Set for Trakt friends: their profile slug.
  final String? traktSlug;

  const FriendEntry({
    required this.source,
    required this.key,
    required this.displayName,
    this.avatarUrl,
    this.rating,
    this.review,
    this.watchedAt,
    this.ratedAt,
    this.scrobUserId,
    this.traktSlug,
  });

  /// The most recent thing this friend did with the title.
  DateTime? get activityAt => watchedAt ?? ratedAt;

  bool get hasReview => review != null && review!.trim().isNotEmpty;

  factory FriendEntry.fromTrakt(TraktFriendActivity activity) => FriendEntry(
    source: FriendSource.trakt,
    key: activity.friend.username,
    displayName: activity.friend.displayName,
    avatarUrl: activity.friend.avatarUrl,
    rating: activity.rating?.toDouble(),
    watchedAt: activity.watchedAt,
    traktSlug: activity.friend.ids.slug ?? activity.friend.username,
  );
}

/// One card per scrob friend: their rating and review joined with the fact
/// they watched it. A friend who only watched (no rating) still gets a card;
/// so does one who only rated.
List<FriendEntry> mergeScrobFriends({required List<ScrobFriendRating> ratings, required List<ScrobWatcher> watchers}) {
  final byId = <int, FriendEntry>{};
  for (final r in ratings) {
    byId[r.profile.id] = FriendEntry(
      source: FriendSource.scrob,
      key: '${r.profile.id}',
      displayName: r.profile.displayName,
      avatarUrl: r.profile.avatarUrl,
      rating: r.rating.rating,
      review: r.rating.review,
      ratedAt: r.rating.ratedAt,
      scrobUserId: r.profile.id,
    );
  }
  for (final w in watchers) {
    final existing = byId[w.id];
    byId[w.id] = FriendEntry(
      source: FriendSource.scrob,
      key: '${w.id}',
      displayName: existing?.displayName ?? w.displayName,
      avatarUrl: existing?.avatarUrl ?? w.avatarUrl,
      rating: existing?.rating,
      review: existing?.review,
      ratedAt: existing?.ratedAt,
      watchedAt: w.lastWatchedAt,
      scrobUserId: w.id,
    );
  }
  return byId.values.toList();
}

/// Newest activity first; entries with no date last, in their given order.
List<FriendEntry> sortFriendEntries(List<FriendEntry> entries) {
  final indexed = entries.indexed.toList();
  indexed.sort((a, b) {
    final aTime = a.$2.activityAt;
    final bTime = b.$2.activityAt;
    if (aTime == null && bTime == null) return a.$1.compareTo(b.$1);
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    final byTime = bTime.compareTo(aTime);
    return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}
