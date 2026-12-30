import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../models/comments/unified_comment.dart';
import '../models/trakt/trakt_ids.dart';
import '../providers/comments_provider.dart';
import '../providers/trakt_account_provider.dart';
import '../screens/trakt_comments_screen.dart';
import '../utils/platform_detector.dart';
import '../providers/scrob_ratings_provider.dart';
import 'app_icon.dart';
import '../services/comments/comment_fan_out.dart';
import '../services/trackers/tracker.dart';
import '../utils/external_ids.dart';
import 'comment_card.dart';
import 'comment_composer_sheet.dart';
import 'generic_hub_row.dart';
import 'overlay_sheet.dart';
import 'trakt_comment_detail_sheet.dart';
import 'unified_comment_detail_sheet.dart';
import '../providers/scrob_pictures_provider.dart';

/// Community comments for a title, shown as a horizontal row of cards
/// (originally Trakt-only, BACKLOG-U2; merges in TMDB/scrob too as of
/// BACKLOG-U5 — the class name is a leftover from before that, the row
/// itself is genuinely multi-source now) — deliberately modeled on Plex's
/// own "comments as a row, similar to the cast row" layout rather than a
/// vertical list: wide enough to read a few lines of each comment,
/// username, star rating, and date at a glance, with the full comment (and
/// rating) opening in a bottom sheet on tap. "Add Comment" posts to every
/// tracker with Post comments on, as one action (Feature 41 —
/// `CommentComposerSheet`, `CommentFanOut`).
///
/// Owns its own async fetch (comments aren't part of the rest of a detail
/// page's payload) and its own section title — self-contained so it drops
/// into both `RequestDetailScreen` (Discovery, not-yet-owned titles) and
/// `MediaDetailScreen` (native library items) the same way.

class TraktCommentsSection extends StatefulWidget {
  final TraktIds ids;
  final bool isShow;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;

  /// The title (movie/show) — only used for the "View More" full-screen
  /// listing's app bar (BACKLOG-U4 follow-up), not shown in the row itself.
  final String title;

  /// Overrides the section title's style — this widget owns its own title
  /// (unlike some host screens' section headers) so it drops into screens
  /// with different heading conventions without a caller-side title getting
  /// duplicated; pass the host screen's own section-title style here to
  /// match its sibling sections instead of the small default.
  final TextStyle? titleStyle;

  /// Whether this widget applies its own 16px horizontal padding, or relies
  /// entirely on an ancestor that already insets its content (2026-09-02
  /// follow-up: "the alignment is still off" — `media_detail_screen.dart`
  /// wraps its whole section Column in 16px padding already, same as
  /// `HubSection`'s own `inset` parameter accounts for; this widget was
  /// unconditionally adding a second 16px on top there, double-indenting
  /// relative to Cast/Extras/"More Like This"). `RequestDetailScreen`
  /// has no such ancestor padding, so it keeps the default `true`.
  final bool applyHorizontalPadding;

  /// Fires after posting/editing a scrob comment changes its rating too
  /// (BACKLOG-U6 follow-up, 2026-09-10) — lets `MediaDetailScreen` refresh
  /// its own separate scrob rating chip fetch, same reasoning as
  /// `ScrobRatingsSection.onRatingChanged`.
  final VoidCallback? onScrobRatingChanged;

  /// Scales the shared rail's TV card size (see [GenericHubRow.tvCardScale]);
  /// the card size itself comes from the shared rail, never from the caller.
  final double tvCardScale;

  /// See [TraktFriendsActivitySection.topPadding] — same fix, same reason.
  final double? topPadding;

  const TraktCommentsSection({
    super.key,
    required this.ids,
    required this.isShow,
    required this.title,
    this.onNavigateUp,
    this.onNavigateDown,
    this.titleStyle,
    this.applyHorizontalPadding = true,
    this.onScrobRatingChanged,
    this.tvCardScale = 1.0,
    this.topPadding,
  });

  @override
  State<TraktCommentsSection> createState() => TraktCommentsSectionState();
}

/// Public so callers can reach [focusFirst] via a `GlobalKey`, matching
/// `DiscoveryHubSectionState`'s own pattern for chaining a screen's
/// section-to-section keyboard/D-pad navigation into a self-contained row.
class TraktCommentsSectionState extends State<TraktCommentsSection> {
  // Follow-up, 2026-09-02: too many cards to swipe through before reaching
  // Add Comment/View More — the row is a teaser, not the browse surface
  // (that's `TraktCommentsScreen`, reached via "View More", uncapped).
  static const _rowLimit = 5;

  // The two rows are the shared rail engine's: it owns scrolling, focus and
  // card sizes. These keys only let this section move focus between them.
  final _mainRowKey = GlobalKey<GenericHubRowState<Object>>();
  final _followingRowKey = GlobalKey<GenericHubRowState<Object>>();

  // Explicit state list, not a Future rebuilt via FutureBuilder — after
  // posting/deleting, a fresh GET is not reliable here: Trakt's own
  // comments-list endpoint can lag a beat behind a just-created comment
  // (read-after-write delay), confirmed live 2026-09-02 — a real POST that
  // returned 201, followed immediately by a GET, came back without the new
  // comment. Create/delete instead mutate this list directly using data we
  // already have (the created comment from the POST response; the deleted
  // comment's own id), which is both correct and instant.
  List<UnifiedComment>? _comments;

  @override
  void initState() {
    super.initState();
    final provider = context.read<CommentsProvider>();
    // Ordered here, not in build, so a comment posted from this page stays in
    // front whatever its language. "View All" keeps the order picked there.
    unawaited(
      provider.fetchComments(ids: widget.ids, isShow: widget.isShow).then((result) {
        if (mounted) setState(() => _comments = result.englishFirst());
      }),
    );
  }

  bool get _hasFollowingRow => _comments?.any((c) => c.isFriend) ?? false;

  /// Posting is mobile/desktop only (not TV — worse text-entry experience
  /// there), and only when some tracker has Post comments on (Feature 41).
  bool get _canPost => !PlatformDetector.isTV() && CommentFanOut.writers().isNotEmpty;

  /// Nothing in this section can take focus: the comments haven't loaded, or
  /// there are none and no "Add Comment" tile (always so on TV). A TV rail
  /// steps over the section then (UI-08).
  bool get hasNothingToFocus {
    final comments = _comments;
    return comments == null || (comments.isEmpty && !_canPost);
  }

  // Enters at the top of whichever row is actually visible first — the
  // Following row sits above the main row when present, so D-pad entry
  // should land there, not skip straight past it into the main row.
  void focusFirst() => (_hasFollowingRow ? _followingRowKey : _mainRowKey).currentState?.requestFocusAtStart();

  /// Dispatches by [UnifiedComment.source]: Trakt keeps using the existing,
  /// richer sheet (replies, likes, delete — needs [UnifiedComment.rawTrakt],
  /// always non-null for Trakt entries); a scrob comment that's the
  /// viewer's own opens the same composer used to create it, in edit mode
  /// (2026-09-10 user request: "if I click my own comment I would like to
  /// be able to edit it along with my rating"); TMDB, and anyone else's
  /// scrob comment, open the lighter read-only sheet, since none of those
  /// support edit/delete here.
  Future<void> _openComment(UnifiedComment comment) async {
    if (comment.source == CommentSource.trakt) {
      final raw = comment.rawTrakt!;
      final deleted = await OverlaySheetController.showAdaptive<bool>(
        context,
        builder: (context) => TraktCommentDetailSheet(comment: raw, isFriend: comment.isFriend),
        // This row scrolls, so which comment card was clicked varies widely -
        // anchoring toward the pointer read as random left/right/center rather
        // than contextual (reported 2026-09-05). Force true center instead.
        anchorToPointer: false,
      );
      if (deleted != true || !mounted) return;
      setState(() {
        _comments = _comments?.where((c) => !(c.source == CommentSource.trakt && c.id == comment.id)).toList();
      });
      return;
    }
    if (comment.source == CommentSource.scrob && !PlatformDetector.isTV()) {
      final ownId = await context.read<ScrobRatingsProvider>().resolveOwnUserId();
      if (!mounted) return;
      if (ownId != null && comment.authorId == ownId) {
        final result = await OverlaySheetController.showAdaptive<CommentComposerResult>(
          context,
          builder: (context) => CommentComposerSheet(target: _commentTarget, existingComment: comment),
          anchorToPointer: false,
        );
        if (result == null || !mounted) return;
        await _applyComposerResult(result, replacing: comment);
        return;
      }
    }
    await OverlaySheetController.showAdaptive<void>(
      context,
      builder: (context) => UnifiedCommentDetailSheet(comment: comment),
      anchorToPointer: false,
    );
  }

  CommentTarget get _commentTarget => CommentTarget(
    ids: ExternalIds(imdb: widget.ids.imdb, tmdb: widget.ids.tmdb, tvdb: widget.ids.tvdb),
    isShow: widget.isShow,
  );

  Future<void> _openComposer() async {
    final result = await OverlaySheetController.showAdaptive<CommentComposerResult>(
      context,
      builder: (context) => CommentComposerSheet(target: _commentTarget),
      // Same reasoning as _openComment above - the "Add Comment" tile's own
      // position in the row shouldn't determine where this opens.
      anchorToPointer: false,
    );
    if (result == null || !mounted) return;
    await _applyComposerResult(result);
  }

  /// Puts the composer's result into the row without a refetch — a fresh
  /// GET isn't reliable straight after a write (see [_comments]). A picked
  /// rating travels separately from the comment (scrob keeps them in
  /// different tables), so the scrob rating is re-read for the row.
  Future<void> _applyComposerResult(CommentComposerResult result, {UnifiedComment? replacing}) async {
    double? scrobRating;
    if (result.rated && widget.ids.tmdb != null) {
      scrobRating = (await context.read<ScrobRatingsProvider>().ownRatingFor(
        tmdbId: widget.ids.tmdb!,
        isShow: widget.isShow,
      ))?.rating;
      widget.onScrobRatingChanged?.call();
    }
    if (!mounted) return;
    UnifiedComment withRating(UnifiedComment c) => c.source == CommentSource.scrob && scrobRating != null
        ? c.copyWithRating(rating: scrobRating, ratingMax: 10)
        : c;
    bool isReplaced(UnifiedComment c) => replacing != null && c.source == replacing.source && c.id == replacing.id;
    setState(() {
      if (result.deleted) {
        _comments = _comments?.where((c) => !isReplaced(c)).toList();
      } else if (result.updated != null) {
        // copyWithContent keeps isFriend, which CommentsProvider adds after
        // the fact.
        _comments = _comments?.map((c) => isReplaced(c) ? withRating(result.updated!) : c).toList();
      } else {
        _comments = [...result.created.map(withRating), ...?_comments];
      }
    });
  }

  void _openViewMore() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TraktCommentsScreen(ids: widget.ids, isShow: widget.isShow, title: widget.title),
      ),
    );
  }

  /// One of the rail's cards: a comment, or the "add comment" tile. The
  /// trailing "View All" tile is the shared rail's own.
  Widget _card(
    BuildContext context,
    Object item, {
    required double width,
    required double height,
    required bool showSourceBadge,
  }) {
    final Widget card = item is UnifiedComment
        ? CommentCard.rail(
            commentViewOf(item, avatarUrl: commentAvatarUrl(context, item), showSource: showSourceBadge),
            width: width,
            height: height,
          )
        : _AddCommentTile(width: width, height: height);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => item is UnifiedComment ? unawaited(_openComment(item)) : unawaited(_openComposer()),
      child: card,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allComments = _comments;
    // Like the Friends rail: nothing until the comments have loaded.
    if (allComments == null) return const SizedBox.shrink();

    // Display only — `_comments` itself stays uncapped so delete-by-id and
    // prepend-on-post keep working normally.
    final followingComments = allComments.where((c) => c.isFriend).take(_rowLimit).toList();
    // UI-28: with the Following row showing, friends' comments are only there,
    // not a second time in the main row.
    final showsFollowing = followingComments.isNotEmpty;
    final comments = (showsFollowing ? allComments.where((c) => !c.isFriend) : allComments).take(_rowLimit).toList();
    // Only show the per-comment source badge once there's actually more than
    // one source to distinguish.
    final showSourceBadge = allComments.map((c) => c.source).toSet().length > 1;
    // Posting is mobile/desktop only (not TV — worse text-entry experience
    // there). "View All" is read-only, so it is available everywhere,
    // including with zero comments. "Add Comment" only shows when some
    // tracker has Post comments on (Feature 41), so watch the Trakt account
    // for sign-in/out.
    context.watch<TraktAccountProvider>();
    final canPost = _canPost;
    final mainItems = <Object>[...comments, if (canPost) const _AddCommentMarker()];
    // Only friends commented: Following holds them all (and its own View all),
    // so the main row stays only for its Add tile.
    final showsMain = !showsFollowing || mainItems.isNotEmpty;

    Widget row({
      required GlobalKey<GenericHubRowState<Object>> key,
      required String rowKey,
      required String title,
      required IconData icon,
      required List<Object> items,
      required bool Function(bool isUp) onVertical,
      String? emptyMessage,
    }) {
      return GenericHubRow<Object>(
        emptyMessage: emptyMessage,
        // On a title page Back leaves the page from these rows too.
        onBack: () => Navigator.maybePop(context),
        key: key,
        items: items,
        rowKey: rowKey,
        title: title,
        icon: icon,
        hasMore: true,
        onViewAll: _openViewMore,
        limitItems: false,
        showsCaption: false,
        inset: !widget.applyHorizontalPadding,
        // The same wide (16:9) card size as the Genres and Studio rows.
        forceWideAspectRatio: true,
        tvCardScale: widget.tvCardScale,
        useFocusGlow: true,
        delegateFocusBorder: false,
        focusBorderRadius: 12,
        cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
            _card(context, item, width: width, height: height, showSourceBadge: showSourceBadge),
        onActivate: (item) => item is UnifiedComment ? unawaited(_openComment(item)) : unawaited(_openComposer()),
        onVerticalNavigation: onVertical,
      );
    }

    bool leave(VoidCallback? target) {
      if (target == null) return false;
      target();
      return true;
    }

    return Padding(
      padding: EdgeInsets.only(top: widget.topPadding ?? 24, bottom: 8),
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: [
          if (showsFollowing) ...[
            row(
              key: _followingRowKey,
              rowKey: 'comments_following',
              title: t.trakt.followingSectionTitle,
              icon: Symbols.group_rounded,
              items: followingComments,
              onVertical: (isUp) => isUp
                  ? leave(widget.onNavigateUp)
                  : leave(showsMain ? _mainRowKey.currentState?.requestFocusAtStart : widget.onNavigateDown),
            ),
            if (showsMain) const SizedBox(height: 12),
          ],
          if (showsMain)
            row(
              key: _mainRowKey,
              rowKey: 'comments',
              title: t.trakt.commentsSectionTitle,
              icon: Symbols.comment_rounded,
              items: mainItems,
              // With no cards at all (always on TV), the rail's own line is the only "none" message (UI-08).
              emptyMessage: t.trakt.commentsEmpty,
              onVertical: (isUp) => isUp
                  ? leave(showsFollowing ? _followingRowKey.currentState?.requestFocusAtStart : widget.onNavigateUp)
                  : leave(widget.onNavigateDown),
            ),
          if (allComments.isEmpty && mainItems.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: widget.applyHorizontalPadding ? const EdgeInsets.symmetric(horizontal: 16) : EdgeInsets.zero,
              child: Text(
                t.trakt.commentsEmpty,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Marks the "add comment" tile among the rail's items.
class _AddCommentMarker {
  const _AddCommentMarker();
}

/// Trailing tile in the comments row that opens the composer (BACKLOG-U4)
/// — placed last, not first, matching `DiscoveryHubSection`'s own trailing
/// "View All" tile convention, and so it doesn't push the newest real
/// comment out of the first visible slot.
class _AddCommentTile extends StatelessWidget {
  final double width;
  final double height;

  const _AddCommentTile({required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Center(
        child: Column(
          mainAxisSize: .min,
          children: [
            AppIcon(Symbols.add_comment_rounded, fill: 1, size: 32, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text(t.trakt.addComment, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
          ],
        ),
      ),
    );
  }
}
