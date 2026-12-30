import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../models/comments/unified_comment.dart';
import '../services/comments/comment_fan_out.dart';
import '../models/trakt/trakt_comment.dart';
import '../providers/trakt_comments_provider.dart';
import '../utils/snackbar_helper.dart';
import '../focus/focusable_button.dart';
import 'app_icon.dart';
import 'comment_card.dart';
import 'overlay_sheet.dart';
import 'app_popup.dart';

/// Full comment (and rating) view, opened by tapping a card in
/// [TraktCommentsSection] (BACKLOG-U2). Handles the two things a card
/// preview deliberately doesn't: revealing a spoiler-flagged comment on
/// demand, and lazily loading replies (Trakt returns those from a separate
/// endpoint, not inline with the top-level comment). For the viewer's own
/// comments, also offers delete (BACKLOG-U4) — closes with `true` as its
/// result when the comment was deleted, so the caller knows to refresh.
class TraktCommentDetailSheet extends StatefulWidget {
  final TraktComment comment;
  final bool isFriend;

  const TraktCommentDetailSheet({super.key, required this.comment, required this.isFriend});

  @override
  State<TraktCommentDetailSheet> createState() => _TraktCommentDetailSheetState();
}

class _TraktCommentDetailSheetState extends State<TraktCommentDetailSheet> {
  Future<List<TraktComment>>? _repliesFuture;

  // No way to know the viewer's prior like state from the comment payload
  // itself (Trakt's comment shape carries a like *count*, not a per-viewer
  // liked flag) — starts unliked, toggles optimistically, reverts on
  // failure (BACKLOG-U2 follow-up, 2026-09-02: "thumbs up" had no action).
  bool _liked = false;
  late int _likeCount = widget.comment.likes;
  bool _likeInFlight = false;
  bool _deleting = false;

  void _loadReplies() {
    setState(() {
      _repliesFuture = context.read<TraktCommentsProvider>().fetchReplies(widget.comment.id);
    });
  }

  Future<void> _toggleLike() async {
    if (_likeInFlight) return;
    final wasLiked = _liked;
    setState(() {
      _likeInFlight = true;
      _liked = !wasLiked;
      _likeCount += wasLiked ? -1 : 1;
    });
    final provider = context.read<TraktCommentsProvider>();
    final success = wasLiked
        ? await provider.unlikeComment(widget.comment.id)
        : await provider.likeComment(widget.comment.id);
    if (!mounted) return;
    setState(() {
      _likeInFlight = false;
      if (!success) {
        _liked = wasLiked;
        _likeCount += wasLiked ? 1 : -1;
      }
    });
    if (!success) showErrorSnackBar(context, t.trakt.likeFailed);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showAppPopup<bool>(
      context: context,
      builder: (context) => AppPopupContent(
        title: Text(t.trakt.deleteComment),
        content: Text(t.trakt.deleteCommentConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(t.common.cancel)),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: Text(t.common.delete)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    // Feature 41: through the comment's own tracker, like every other
    // comment write.
    final unified = UnifiedComment.fromTrakt(widget.comment);
    var success = false;
    try {
      final owner = CommentFanOut.ownerOf(unified);
      if (owner != null) {
        await owner.deleteComment(unified);
        success = true;
      }
    } catch (_) {
      success = false;
    }
    if (!mounted) return;
    if (success) {
      OverlaySheetController.closeAdaptive(context, true);
      return;
    }
    setState(() => _deleting = false);
    showErrorSnackBar(context, t.trakt.deleteCommentFailed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final comment = widget.comment;
    final ownUsername = context.select<TraktCommentsProvider, String?>((p) => p.ownUsername);
    final isOwnComment = ownUsername != null && ownUsername == comment.user.username;

    return CommentSheet(
      comment: CommentView(
        heading: comment.user.displayName,
        avatarUrl: comment.user.avatarUrl,
        content: comment.comment,
        ratingLabel: comment.userRating == null ? null : '${comment.userRating}/10',
        isFriend: widget.isFriend,
        isSpoiler: comment.spoiler,
        createdAt: comment.createdAt.isEmpty ? null : DateTime.tryParse(comment.createdAt),
      ),
      // The shared focus ring on every control (UI-28), not Material's faint default.
      headerAction: isOwnComment
          ? FocusableButton(
              onPressed: _deleting ? null : _confirmDelete,
              child: IconButton(
                onPressed: _deleting ? null : _confirmDelete,
                icon: _deleting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : AppIcon(Symbols.delete_rounded, color: theme.colorScheme.error),
                tooltip: t.trakt.deleteComment,
              ),
            )
          : null,
      extras: [
        const SizedBox(height: 16),
        FocusableButton(
          onPressed: _likeInFlight ? null : _toggleLike,
          child: InkWell(
            onTap: _likeInFlight ? null : _toggleLike,
            borderRadius: BorderRadius.circular(100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisSize: .min,
                children: [
                  AppIcon(
                    Symbols.thumb_up_rounded,
                    fill: _liked ? 1 : 0,
                    size: 18,
                    color: _liked ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$_likeCount',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _liked ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                      fontWeight: _liked ? .w700 : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (comment.replies > 0) ...[
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          if (_repliesFuture == null)
            FocusableButton(
              onPressed: _loadReplies,
              child: OutlinedButton(
                onPressed: _loadReplies,
                child: Text(t.trakt.viewReplies(count: comment.replies)),
              ),
            )
          else
            _buildReplies(theme),
        ],
      ],
    );
  }

  Widget _buildReplies(ThemeData theme) {
    return FutureBuilder<List<TraktComment>>(
      future: _repliesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final replies = snapshot.data ?? const [];
        if (replies.isEmpty) {
          return Text(
            t.trakt.repliesLoadFailed,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          );
        }
        return Column(
          crossAxisAlignment: .start,
          children: [
            for (final reply in replies)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: .start,
                  children: [
                    CommentAvatar(url: reply.user.avatarUrl, diameter: 24),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: .start,
                        children: [
                          Text(reply.user.displayName, style: theme.textTheme.labelMedium),
                          Text(reply.spoiler ? spoilerHint(context) : reply.comment, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
