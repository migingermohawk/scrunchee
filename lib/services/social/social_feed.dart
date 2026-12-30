import '../../models/scrob/scrob_friend_profile.dart';
import '../../models/scrob/scrob_profile.dart';

/// One friend, as the Social page names them on a card.
class SocialFriendRef {
  final int id;
  final String displayName;
  final String? avatarUrl;

  const SocialFriendRef({required this.id, required this.displayName, this.avatarUrl});
}

/// One title that one or more friends watched inside the window
/// (Feature 55 / BACKLOG-AA12): [friends] is everyone who did, newest first.
class SocialWatch {
  final int tmdbId;
  final bool isShow;
  final String title;
  final String? posterPath;

  /// When the most recent of [friends] watched it.
  final DateTime watchedAt;
  final List<SocialFriendRef> friends;

  /// The first friend's rating, if they gave one.
  final double? rating;

  const SocialWatch({
    required this.tmdbId,
    required this.isShow,
    required this.title,
    required this.posterPath,
    required this.watchedAt,
    required this.friends,
    this.rating,
  });
}

/// One friend's comment, shown on the Social page.
class SocialComment {
  final SocialFriendRef friend;
  final ScrobProfileComment comment;

  const SocialComment({required this.friend, required this.comment});

  bool get isShow => comment.mediaType == 'series' || comment.mediaType == 'season' || comment.mediaType == 'episode';
}

class SocialFeed {
  final List<SocialWatch> watches;
  final List<SocialComment> comments;

  const SocialFeed({this.watches = const [], this.comments = const []});

  bool get isEmpty => watches.isEmpty && comments.isEmpty;
}

/// Builds the Social feed from each followed friend's profile
/// (`profiles` keyed by scrob user id; [friends] gives the display names).
/// Only activity newer than [now] minus [window] counts. One entry per title
/// across friends, newest first.
SocialFeed buildSocialFeed({
  required List<ScrobFriendProfile> friends,
  required Map<int, ScrobProfile?> profiles,
  required Duration window,
  required DateTime now,
}) {
  final cutoff = now.subtract(window);
  final byTitle = <(bool, int), _WatchAccumulator>{};
  final comments = <SocialComment>[];

  for (final friend in friends) {
    final profile = profiles[friend.id];
    if (profile == null) continue;
    final ref = SocialFriendRef(
      id: friend.id,
      displayName: profile.displayName.isNotEmpty ? profile.displayName : friend.displayName,
      avatarUrl: profile.avatarUrl ?? friend.avatarUrl,
    );

    for (final entry in [...profile.recentlyWatchedMovies, ...profile.recentlyWatchedShows]) {
      final at = entry.watchedAt;
      if (at == null || at.isBefore(cutoff)) continue;
      final isShow = entry.isShowEntry;
      final key = (isShow, entry.openTmdbId);
      byTitle.putIfAbsent(key, () => _WatchAccumulator(entry, isShow)).add(ref, at, entry.userRating);
    }

    for (final comment in profile.recentComments) {
      if (comment.createdAt.isBefore(cutoff)) continue;
      comments.add(SocialComment(friend: ref, comment: comment));
    }
  }

  final watches = [for (final a in byTitle.values) a.toWatch()]..sort((a, b) => b.watchedAt.compareTo(a.watchedAt));
  comments.sort((a, b) => b.comment.createdAt.compareTo(a.comment.createdAt));
  return SocialFeed(watches: watches, comments: comments);
}

class _WatchAccumulator {
  final ScrobProfileMediaEntry entry;
  final bool isShow;
  final List<(SocialFriendRef, DateTime)> watchers = [];
  double? rating;

  _WatchAccumulator(this.entry, this.isShow);

  void add(SocialFriendRef friend, DateTime at, double? userRating) {
    if (watchers.any((w) => w.$1.id == friend.id)) return;
    watchers.add((friend, at));
    rating ??= userRating;
  }

  SocialWatch toWatch() {
    final sorted = [...watchers]..sort((a, b) => b.$2.compareTo(a.$2));
    return SocialWatch(
      tmdbId: entry.openTmdbId,
      isShow: isShow,
      title: entry.displayTitle,
      posterPath: entry.posterPath,
      watchedAt: sorted.first.$2,
      friends: [for (final w in sorted) w.$1],
      rating: rating,
    );
  }
}
