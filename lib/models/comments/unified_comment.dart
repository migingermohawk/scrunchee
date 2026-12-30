import '../../models/scrob/scrob_comment.dart';
import '../../models/tmdb/tmdb_review.dart';
import '../../models/trakt/trakt_comment.dart';

/// Where a [UnifiedComment] came from (BACKLOG-U5) — drives the per-comment
/// source badge/icon once multiple sources are enabled together.
enum CommentSource { trakt, tmdb, scrob }

/// One comment, normalized across every source the Comments section can
/// show at once (BACKLOG-U5) — lets the UI render a single merged,
/// interleaved-by-date list regardless of which source(s) are toggled on,
/// with [source] driving a small badge/icon per comment.
///
/// [rating]/[ratingMax] are the commenter's own score, on that source's real
/// native scale — Trakt and TMDB both happen to be 0-10 today, but nothing
/// here assumes a single fixed scale (display as `rating/ratingMax`, e.g.
/// `6/10`), so a future 5-star source doesn't need a special case. scrob
/// keeps ratings in a separate table/endpoint from comments entirely
/// (BACKLOG-U6), so a scrob comment's rating isn't in the payload the way
/// Trakt's is — [CommentsProvider] attaches it after the fact via
/// [copyWithRating], once it's fetched the commenter's own rating
/// separately; null until then (or if they never rated it).
class UnifiedComment {
  final CommentSource source;
  final String id;

  /// The commenter's own numeric id *within [source]* — e.g. Trakt's
  /// `ids.trakt`, scrob's `user_id` — used to cross-reference against a
  /// friends/following set (see [isFriend]). Null for TMDB, which has no
  /// stable numeric author id and no friends/following concept in this app.
  final int? authorId;
  final String displayName;
  final String? avatarUrl;
  final String content;
  final bool isSpoiler;
  final DateTime createdAt;
  final double? rating;
  final double? ratingMax;

  /// Whether [authorId] is someone the signed-in viewer follows on
  /// [source] — computed by [CommentsProvider] after fetching (this model
  /// has no access to a friends/following set on its own), mirroring the
  /// existing Trakt-only friend badge in `trakt_comments_section.dart`.
  /// Always false at construction; set via [copyWithFriend].
  final bool isFriend;

  /// The original Trakt comment this was built from, for [CommentSource.trakt]
  /// entries only — the existing `TraktCommentDetailSheet`/composer/delete
  /// flow (replies, likes, spoiler-reveal-state, everything BACKLOG-U2/U4
  /// already built and real-device-verified) needs the full native object,
  /// not this normalized one. Null for every other source, and for Trakt
  /// entries nothing here should assume it's non-null without checking
  /// [source] first.
  final TraktComment? rawTrakt;

  /// The original scrob comment this was built from, for [CommentSource.scrob]
  /// entries only — same reasoning as [rawTrakt]: editing (2026-09-10 user
  /// request) needs the real object (its exact `username`, in particular,
  /// which this normalized model doesn't otherwise keep), not a
  /// reconstruction from the fields this class happens to expose. Null for
  /// every other source.
  final ScrobComment? rawScrob;

  const UnifiedComment({
    required this.source,
    required this.id,
    this.authorId,
    required this.displayName,
    this.avatarUrl,
    required this.content,
    required this.isSpoiler,
    required this.createdAt,
    this.rating,
    this.ratingMax,
    this.isFriend = false,
    this.rawTrakt,
    this.rawScrob,
  });

  UnifiedComment copyWithFriend(bool isFriend) => UnifiedComment(
    source: source,
    id: id,
    authorId: authorId,
    displayName: displayName,
    avatarUrl: avatarUrl,
    content: content,
    isSpoiler: isSpoiler,
    createdAt: createdAt,
    rating: rating,
    ratingMax: ratingMax,
    isFriend: isFriend,
    rawTrakt: rawTrakt,
    rawScrob: rawScrob,
  );

  /// Attaches the commenter's own rating for the title (2026-09-10 user
  /// request: "hook up the scrob comment with a rating too", matching how
  /// Trakt/TMDB comments already carry one) — [CommentsProvider] calls this
  /// per scrob comment after a bulk per-author rating lookup, since scrob
  /// keeps ratings in a separate table/endpoint from comments entirely
  /// (unlike Trakt, which embeds them in the comment payload itself).
  UnifiedComment copyWithRating({required double rating, required double ratingMax}) => UnifiedComment(
    source: source,
    id: id,
    authorId: authorId,
    displayName: displayName,
    avatarUrl: avatarUrl,
    content: content,
    isSpoiler: isSpoiler,
    createdAt: createdAt,
    rating: rating,
    ratingMax: ratingMax,
    isFriend: isFriend,
    rawTrakt: rawTrakt,
    rawScrob: rawScrob,
  );

  /// The same comment after an in-place edit (Feature 41's shared composer).
  UnifiedComment copyWithContent(String content, {required bool isSpoiler}) => UnifiedComment(
    source: source,
    id: id,
    authorId: authorId,
    displayName: displayName,
    avatarUrl: avatarUrl,
    content: content,
    isSpoiler: isSpoiler,
    createdAt: createdAt,
    rating: rating,
    ratingMax: ratingMax,
    isFriend: isFriend,
    rawTrakt: rawTrakt,
    rawScrob: rawScrob,
  );

  /// Formatted `rating/ratingMax` (e.g. `"6/10"`), or null when this
  /// comment/source has no rating.
  String? get ratingLabel {
    final r = rating;
    final max = ratingMax;
    if (r == null || max == null) return null;
    final rStr = r == r.roundToDouble() ? r.toInt().toString() : r.toStringAsFixed(1);
    final maxStr = max == max.roundToDouble() ? max.toInt().toString() : max.toStringAsFixed(1);
    return '$rStr/$maxStr';
  }

  factory UnifiedComment.fromTrakt(TraktComment c) => UnifiedComment(
    source: CommentSource.trakt,
    id: c.id.toString(),
    authorId: c.user.ids.trakt,
    displayName: c.user.displayName,
    avatarUrl: c.user.avatarUrl,
    content: c.comment,
    isSpoiler: c.spoiler,
    createdAt: DateTime.parse(c.createdAt),
    rating: c.userRating?.toDouble(),
    ratingMax: c.userRating != null ? 10 : null,
    rawTrakt: c,
  );

  factory UnifiedComment.fromTmdb(TmdbReview r) => UnifiedComment(
    source: CommentSource.tmdb,
    id: r.id,
    displayName: r.authorDisplayName,
    avatarUrl: r.authorAvatarUrl,
    content: r.content,
    isSpoiler: false,
    createdAt: r.createdAt,
    rating: r.rating,
    ratingMax: r.rating != null ? 10 : null,
  );

  factory UnifiedComment.fromScrob(ScrobComment c) => UnifiedComment(
    source: CommentSource.scrob,
    id: c.id.toString(),
    authorId: c.userId,
    displayName: c.displayName,
    avatarUrl: c.avatarUrl,
    content: c.content,
    isSpoiler: c.isSpoiler,
    createdAt: c.createdAt,
    // Rating starts null - CommentsProvider attaches it via copyWithRating
    // after a separate per-author lookup (see that class's own doc).
    rawScrob: c,
  );
}

/// Newest-first across every source, interleaved by [UnifiedComment.createdAt]
/// (BACKLOG-U5 — confirmed with the user: merge, don't group, in the compact
/// row). See [groupedBySource] for the View All screen's alternate sort.
extension UnifiedCommentListSort on List<UnifiedComment> {
  List<UnifiedComment> sortedByDateDesc() => [...this]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// English comments first, then the rest, keeping the order within each
  /// group: the title page only has room for a few. Only Trakt says what
  /// language a comment is in, and not always, so one without a language
  /// counts as English.
  List<UnifiedComment> englishFirst() {
    bool isEnglish(UnifiedComment c) => (c.rawTrakt?.language ?? 'en') == 'en';
    return [...where(isEnglish), ...where((c) => !isEnglish(c))];
  }

  /// Clusters comments by [CommentSource] (Trakt, then TMDB, then scrob —
  /// stable enum declaration order), each group internally newest-first —
  /// the View All screen's "Group by source" sort option.
  List<UnifiedComment> groupedBySource() {
    final byDate = sortedByDateDesc();
    return [for (final source in CommentSource.values) ...byDate.where((c) => c.source == source)];
  }
}
