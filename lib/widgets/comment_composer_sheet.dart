import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../i18n/strings.g.dart';
import '../media/media_kind.dart';
import '../models/comments/unified_comment.dart';
import '../providers/trakt_comments_provider.dart' show TraktCommentActionException;
import '../services/comments/comment_fan_out.dart';
import '../services/trackers/tracker.dart';
import '../services/trackers/tracker_id_resolver.dart';
import '../utils/snackbar_helper.dart';
import 'app_icon.dart';
import 'bottom_sheet_header.dart';
import 'overlay_sheet.dart';
import 'app_popup.dart';
import '../focus/focusable_text_field.dart';
import 'star_rating_picker.dart';

/// What the composer did, returned via [OverlaySheetController.closeAdaptive].
class CommentComposerResult {
  /// New comments, one per tracker that accepted it.
  final List<UnifiedComment> created;

  /// The edited comment (edit mode).
  final UnifiedComment? updated;

  /// The edited comment was deleted instead.
  final bool deleted;

  /// A rating was picked and sent along with it.
  final bool rated;

  const CommentComposerResult({this.created = const [], this.updated, this.deleted = false, this.rated = false});
}

/// The one comment composer (Feature 41), replacing the separate Trakt and
/// scrob composers. A new comment goes to every tracker with Post comments
/// on, as one action; pass [existingComment] to edit or delete one of your
/// own on the tracker it lives on. An optional 1-10 rating goes to every
/// tracker with Ratings on (0 = leave ratings as they are).
///
/// Mobile/desktop only — the caller is responsible for not offering this on
/// TV, as before.
class CommentComposerSheet extends StatefulWidget {
  final CommentTarget target;
  final UnifiedComment? existingComment;

  const CommentComposerSheet({super.key, required this.target, this.existingComment});

  @override
  State<CommentComposerSheet> createState() => _CommentComposerSheetState();
}

class _CommentComposerSheetState extends State<CommentComposerSheet> {
  late final _controller = TextEditingController(text: widget.existingComment?.content ?? '');
  late bool _spoiler = widget.existingComment?.isSpoiler ?? false;
  bool _submitting = false;
  bool _loadingRating = true;
  int _rating = 0;
  int _initialRating = 0;

  bool get _isEditing => widget.existingComment != null;

  /// Where a new comment goes — or, when editing, the comment's own tracker.
  late final List<String> _destinations = _isEditing
      ? [if (widget.existingComment != null) _sourceName(widget.existingComment!.source)]
      : CommentFanOut.writers().map((t) => t.displayName).toList();

  static String _sourceName(CommentSource source) => switch (source) {
    CommentSource.trakt => 'Trakt',
    CommentSource.scrob => 'scrob',
    CommentSource.tmdb => 'TMDB',
  };

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
    _loadRating();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  TrackerRatingContext get _ratingContext => TrackerRatingContext(
    ids: TrackerIds(external: widget.target.ids),
    kind: widget.target.seasonNumber != null
        ? MediaKind.season
        : widget.target.isShow
        ? MediaKind.show
        : MediaKind.movie,
    season: widget.target.seasonNumber,
  );

  /// Prefills the picker from the first tracker with Ratings on.
  Future<void> _loadRating() async {
    final raters = CommentFanOut.raters();
    int? existing;
    if (raters.isNotEmpty) {
      try {
        existing = await raters.first.getRating(_ratingContext);
      } catch (_) {
        // Best-effort prefill only.
      }
    }
    if (!mounted) return;
    setState(() {
      _rating = _initialRating = existing ?? 0;
      _loadingRating = false;
    });
  }

  String _errorText(Object e) => e is TraktCommentActionException && e.message != null ? e.message! : '$e';

  Future<void> _submit() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _submitting) return;
    setState(() => _submitting = true);

    // Best-effort, as before: a rating failure never blocks the comment.
    final rated = _rating > 0 && _rating != _initialRating;
    if (rated) await CommentFanOut.rate(widget.target, _rating);

    final existing = widget.existingComment;
    if (existing != null) {
      final owner = CommentFanOut.ownerOf(existing);
      try {
        if (owner == null) throw const TraktCommentActionException();
        await owner.updateComment(existing, content: text, spoiler: _spoiler);
        if (!mounted) return;
        OverlaySheetController.closeAdaptive(
          context,
          CommentComposerResult(
            updated: existing.copyWithContent(text, isSpoiler: _spoiler),
            rated: rated,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _submitting = false);
        showErrorSnackBar(context, t.comments.composer.saveFailed(error: _errorText(e)));
      }
      return;
    }

    final outcomes = await CommentFanOut.post(widget.target, content: text, spoiler: _spoiler);
    if (!mounted) return;
    final created = [for (final o in outcomes) ?o.created];
    final failed = outcomes.where((o) => !o.ok).toList();
    if (created.isEmpty) {
      setState(() => _submitting = false);
      showErrorSnackBar(
        context,
        failed.isEmpty
            ? t.trakt.postCommentFailed
            : t.comments.composer.postFailed(
                services: failed.map((o) => '${o.displayName}: ${_errorText(o.error!)}').join('; '),
              ),
      );
      return;
    }
    if (failed.isNotEmpty) {
      showAppSnackBar(
        context,
        t.comments.composer.partlyPosted(
          services: failed.map((o) => '${o.displayName} (${_errorText(o.error!)})').join(', '),
        ),
      );
    }
    OverlaySheetController.closeAdaptive(context, CommentComposerResult(created: created, rated: rated));
  }

  Future<void> _delete() async {
    final existing = widget.existingComment;
    if (existing == null || _submitting) return;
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
    setState(() => _submitting = true);
    try {
      final owner = CommentFanOut.ownerOf(existing);
      if (owner == null) throw const TraktCommentActionException();
      await owner.deleteComment(existing);
      if (!mounted) return;
      OverlaySheetController.closeAdaptive(context, const CommentComposerResult(deleted: true));
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showErrorSnackBar(context, t.trakt.deleteCommentFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canSubmit = !_submitting && _controller.text.trim().isNotEmpty && _destinations.isNotEmpty;

    return SafeArea(
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .start,
        children: [
          BottomSheetHeader(
            title: _isEditing ? t.comments.composer.edit : t.comments.composer.add,
            action: _isEditing
                ? IconButton(
                    onPressed: _submitting ? null : _delete,
                    icon: AppIcon(Symbols.delete_rounded, color: theme.colorScheme.error),
                    tooltip: t.trakt.deleteComment,
                  )
                : null,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                Text(
                  _destinations.isEmpty
                      ? t.comments.composer.noDestinations
                      : t.comments.composer.postingTo(services: _destinations.join(', ')),
                  style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                if (CommentFanOut.raters().isNotEmpty) ...[
                  if (_loadingRating)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    Text(
                      t.comments.composer.ratePrompt,
                      style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    StarRatingPicker(value: _rating, onChanged: (v) => setState(() => _rating = v)),
                  ],
                  const SizedBox(height: 16),
                ],
                FocusableTextField(
                  controller: _controller,
                  maxLines: 4,
                  minLines: 3,
                  autofocus: true,
                  decoration: InputDecoration(hintText: t.trakt.commentHint, border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => setState(() => _spoiler = !_spoiler),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: .min,
                      children: [
                        Checkbox(value: _spoiler, onChanged: (v) => setState(() => _spoiler = v ?? false)),
                        Text(t.trakt.markAsSpoiler, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: canSubmit ? _submit : null,
                    child: _submitting
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(_isEditing ? t.common.save : t.trakt.post),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
