import 'dart:async';

import '../focus/focusable_wrapper.dart';
import '../theme/mono_tokens.dart';
import '../widgets/comment_card.dart';
import '../widgets/comment_source_badge.dart';
import '../widgets/focusable_tab_chip.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../models/comments/unified_comment.dart';
import '../models/trakt/trakt_ids.dart';
import '../providers/comments_provider.dart';
import '../providers/scrob_ratings_provider.dart';
import '../utils/platform_detector.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_menu.dart';
import '../widgets/centred_sliver.dart';
import '../widgets/desktop_app_bar.dart';
import '../widgets/overlay_sheet.dart';
import '../services/trackers/tracker.dart';
import '../utils/external_ids.dart';
import '../widgets/comment_composer_sheet.dart';
import '../widgets/trakt_comment_detail_sheet.dart';
import '../widgets/unified_comment_detail_sheet.dart';
import '../providers/scrob_pictures_provider.dart';

/// Sort modes for the full comment listing (BACKLOG-U5 generalizes this
/// beyond Trakt — client-side now, since a merged multi-source list can't
/// rely on any one source's own server-side sort param consistently: TMDB
/// and scrob don't support "highest/lowest rated" the way Trakt's own
/// `sort=` values did, and scrob has no sort param at all). [bySource] is
/// new — clusters by source (see [UnifiedCommentListSort.groupedBySource]),
/// added at the user's own request alongside the pre-existing four.
enum CommentSortMode {
  newest,
  oldest,
  highest,
  lowest,
  bySource;

  List<UnifiedComment> apply(List<UnifiedComment> comments) => switch (this) {
    CommentSortMode.newest => comments.sortedByDateDesc(),
    CommentSortMode.oldest => comments.sortedByDateDesc().reversed.toList(),
    CommentSortMode.highest => [...comments]..sort((a, b) => (b.rating ?? -1).compareTo(a.rating ?? -1)),
    CommentSortMode.lowest => [...comments]..sort((a, b) => (a.rating ?? 11).compareTo(b.rating ?? 11)),
    CommentSortMode.bySource => comments.groupedBySource(),
  };
}

/// Full comment listing for a title, reached via "View More" at the end of
/// [TraktCommentsSection]'s row (BACKLOG-U4 follow-up, generalized to every
/// comment source by BACKLOG-U5) — the compact row only ever shows the
/// first handful; this is the real browse surface, with a sort control the
/// row doesn't have room for.
///
/// Unlike the original Trakt-only version, this is a single fetch (a
/// generous but bounded `limit`, see [CommentsProvider.fetchComments]'s own
/// doc), not true infinite-scroll pagination — scrob has no pagination
/// concept at all, and TMDB's isn't wired up here either, so trying to
/// preserve Trakt's own incremental "load more" across three sources with
/// wildly different pagination support would need three separate,
/// inconsistent loading states for one screen. A title with enough
/// comments to exceed this fetch's depth is a rare, acceptable v1 gap.
class TraktCommentsScreen extends StatefulWidget {
  final TraktIds ids;
  final bool isShow;
  final String title;

  const TraktCommentsScreen({super.key, required this.ids, required this.isShow, required this.title});

  @override
  State<TraktCommentsScreen> createState() => _TraktCommentsScreenState();
}

class _TraktCommentsScreenState extends State<TraktCommentsScreen> {
  // Deeper than the compact row's default (20) since this is the actual
  // browse surface — see the class doc for why this is a single bounded
  // fetch, not incremental pagination.
  static const _fetchLimit = 100;

  CommentSortMode _sort = CommentSortMode.newest;
  List<UnifiedComment>? _allComments;
  bool _showSourceBadge = false;

  /// Only meaningful in [CommentSortMode.bySource] — null shows every
  /// source's cluster back to back (the sort's original behavior); set to
  /// filter the list down to just one source's comments. User request
  /// (2026-09-08): "Group by source" only reordered the flat list before,
  /// clustering everything together with no way to jump straight to one
  /// source — these pills sit alongside that clustering as a filter, not a
  /// replacement for it.
  CommentSource? _sourceFilter;

  /// Cross-source filter down to comments from people the viewer follows
  /// (`UnifiedComment.isFriend`) — sits alongside [_sourceFilter] rather
  /// than replacing it, and unlike the source pills isn't gated to
  /// [CommentSortMode.bySource], since "just show me Following" is useful
  /// regardless of sort. Direct user request (2026-09-08), same pass as the
  /// new "Following" row on the compact card view.
  bool _followingFilter = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final result = await context.read<CommentsProvider>().fetchComments(
      ids: widget.ids,
      isShow: widget.isShow,
      limit: _fetchLimit,
    );
    if (!mounted) return;
    setState(() {
      _allComments = result;
      _showSourceBadge = result.map((c) => c.source).toSet().length > 1;
    });
  }

  void _changeSort(CommentSortMode sort) {
    if (sort == _sort) return;
    // The source-filter pills only make sense while grouped by source —
    // clear any active filter when leaving that mode so it doesn't linger,
    // invisibly filtering a different sort the user never chose to filter.
    setState(() {
      _sort = sort;
      if (sort != CommentSortMode.bySource) _sourceFilter = null;
    });
  }

  void _changeSourceFilter(CommentSource? source) {
    setState(() => _sourceFilter = _sourceFilter == source ? null : source);
  }

  void _toggleFollowingFilter() {
    setState(() => _followingFilter = !_followingFilter);
  }

  void _clearFilters() {
    setState(() {
      _sourceFilter = null;
      _followingFilter = false;
    });
  }

  /// Same dispatch as `TraktCommentsSectionState._openComment` (the
  /// compact row) — kept in sync deliberately, per direct user request
  /// (2026-09-10): "remember to... have the same ordering and filtering in
  /// the all comment view" extends naturally to the same edit behavior too.
  Future<void> _openComment(UnifiedComment comment) async {
    if (comment.source == CommentSource.trakt) {
      final raw = comment.rawTrakt!;
      final deleted = await OverlaySheetController.showAdaptive<bool>(
        context,
        builder: (context) => TraktCommentDetailSheet(comment: raw, isFriend: comment.isFriend),
      );
      if (deleted != true || !mounted) return;
      setState(() {
        _allComments = _allComments?.where((c) => !(c.source == CommentSource.trakt && c.id == comment.id)).toList();
      });
      return;
    }
    if (comment.source == CommentSource.scrob && !PlatformDetector.isTV()) {
      final ownId = await context.read<ScrobRatingsProvider>().resolveOwnUserId();
      if (!mounted) return;
      if (ownId != null && comment.authorId == ownId) {
        final result = await OverlaySheetController.showAdaptive<CommentComposerResult>(
          context,
          builder: (context) => CommentComposerSheet(
            target: CommentTarget(
              ids: ExternalIds(imdb: widget.ids.imdb, tmdb: widget.ids.tmdb, tvdb: widget.ids.tvdb),
              isShow: widget.isShow,
            ),
            existingComment: comment,
          ),
        );
        if (result == null || !mounted) return;
        double? freshRating;
        final tmdbId = widget.ids.tmdb;
        if (result.rated && tmdbId != null) {
          freshRating = (await context.read<ScrobRatingsProvider>().ownRatingFor(
            tmdbId: tmdbId,
            isShow: widget.isShow,
          ))?.rating;
        }
        if (!mounted) return;
        bool isThis(UnifiedComment c) => c.source == comment.source && c.id == comment.id;
        setState(() {
          if (result.deleted) {
            _allComments = _allComments?.where((c) => !isThis(c)).toList();
          } else if (result.updated != null) {
            var replacement = result.updated!;
            if (freshRating != null) replacement = replacement.copyWithRating(rating: freshRating, ratingMax: 10);
            _allComments = _allComments?.map((c) => isThis(c) ? replacement : c).toList();
          }
        });
        return;
      }
    }
    await OverlaySheetController.showAdaptive<void>(
      context,
      builder: (context) => UnifiedCommentDetailSheet(comment: comment),
    );
  }

  /// UI-12: on a wide desktop window the list is a centred column, the same
  /// width as Settings, so a comment isn't one line across the screen. TV
  /// keeps the full width.
  Widget _centred(Widget sliver) =>
      PlatformDetector.isTV() ? sliver : CentredSliver(maxWidth: settingsMaxContentWidth, sliver: sliver);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allComments = _allComments;
    final grouped = allComments == null ? null : _sort.apply(allComments);
    final sourceFilter = _sourceFilter;
    final sourceFiltered = grouped == null || sourceFilter == null
        ? grouped
        : grouped.where((c) => c.source == sourceFilter).toList();
    final sorted = sourceFiltered == null || !_followingFilter
        ? sourceFiltered
        : sourceFiltered.where((c) => c.isFriend).toList();
    final availableSources = allComments == null
        ? const <CommentSource>[]
        : [
            for (final s in CommentSource.values)
              if (allComments.any((c) => c.source == s)) s,
          ];
    final hasFollowing = allComments?.any((c) => c.isFriend) ?? false;

    return Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          CustomAppBar(
            title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            pinned: true,
            actions: [
              AppMenuButton<CommentSortMode>(
                icon: const AppIcon(Symbols.sort_rounded),
                tooltip: t.trakt.sortComments,
                sheetTitle: t.trakt.sortComments,
                entriesBuilder: (context) => [
                  AppMenuItem(
                    value: CommentSortMode.newest,
                    label: t.trakt.sortNewest,
                    selected: _sort == CommentSortMode.newest,
                  ),
                  AppMenuItem(
                    value: CommentSortMode.oldest,
                    label: t.trakt.sortOldest,
                    selected: _sort == CommentSortMode.oldest,
                  ),
                  AppMenuItem(
                    value: CommentSortMode.highest,
                    label: t.trakt.sortHighestRating,
                    selected: _sort == CommentSortMode.highest,
                  ),
                  AppMenuItem(
                    value: CommentSortMode.lowest,
                    label: t.trakt.sortLowestRating,
                    selected: _sort == CommentSortMode.lowest,
                  ),
                  // BACKLOG-U5: new, only useful once more than one source
                  // is actually active — still offered otherwise (a no-op
                  // sort when everything's the same source), matching the
                  // other four options' own always-visible convention.
                  AppMenuItem(
                    value: CommentSortMode.bySource,
                    label: t.trakt.sortBySource,
                    selected: _sort == CommentSortMode.bySource,
                  ),
                ],
                onSelected: _changeSort,
              ),
              const SizedBox(width: 8),
            ],
          ),
          if ((_sort == CommentSortMode.bySource && availableSources.length > 1) || hasFollowing)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Wrap(
                  spacing: 8,
                  children: [
                    FocusableTabChip(
                      label: t.trakt.sourceFilterAll,
                      isSelected: sourceFilter == null && !_followingFilter,
                      onSelect: () => _clearFilters(),
                    ),
                    if (hasFollowing)
                      FocusableTabChip(
                        label: t.trakt.sourceFilterFollowing,
                        isSelected: _followingFilter,
                        onSelect: () => _toggleFollowingFilter(),
                      ),
                    if (_sort == CommentSortMode.bySource && availableSources.length > 1)
                      for (final source in availableSources)
                        FocusableTabChip(
                          label: commentSourceLabel(source),
                          isSelected: sourceFilter == source,
                          onSelect: () => _changeSourceFilter(source),
                        ),
                  ],
                ),
              ),
            ),
          if (sorted == null)
            const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
          else if (sorted.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Text(
                  t.trakt.commentsEmpty,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final comment = sorted[index];
                // The shared focus ring (UI-28): a list row, so inside the row and no grow.
                return FocusableWrapper(
                  onSelect: () => _openComment(comment),
                  borderRadius: tokens(context).radiusSm,
                  insetFocusRing: true,
                  disableScale: true,
                  autoScroll: true,
                  child: InkWell(
                    onTap: () => _openComment(comment),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: CommentCard.row(
                        commentViewOf(
                          comment,
                          avatarUrl: commentAvatarUrl(context, comment),
                          showSource: _showSourceBadge,
                        ),
                      ),
                    ),
                  ),
                );
              }, childCount: sorted.length),
            ),
        ].map(_centred).toList(),
      ),
    );
  }
}
