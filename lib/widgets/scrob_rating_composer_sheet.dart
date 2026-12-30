import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../models/scrob/scrob_rating.dart';
import '../providers/scrob_ratings_provider.dart';
import '../utils/snackbar_helper.dart';
import 'bottom_sheet_header.dart';
import 'overlay_sheet.dart';
import '../focus/focusable_text_field.dart';
import 'star_rating_picker.dart';

/// Composer for rating (+ optional review, one combined action — unlike
/// Trakt, see `ScrobClient.submitRating`'s own doc) a title on scrob
/// (BACKLOG-U6). Unlike `CommentComposerSheet`, the review is
/// genuinely optional — no minimum-word gate, since scrob has no comment-
/// length requirement to work around and a bare rating with no review is a
/// completely normal action here.
///
/// Closes via [OverlaySheetController.closeAdaptive] with the created
/// [ScrobRating] as its result on success, or `null` if dismissed/failed.
class ScrobRatingComposerSheet extends StatefulWidget {
  final int tmdbId;
  final bool isShow;
  final int? seasonNumber;

  const ScrobRatingComposerSheet({super.key, required this.tmdbId, required this.isShow, this.seasonNumber});

  @override
  State<ScrobRatingComposerSheet> createState() => _ScrobRatingComposerSheetState();
}

class _ScrobRatingComposerSheetState extends State<ScrobRatingComposerSheet> {
  final _controller = TextEditingController();
  bool _submitting = false;
  bool _loadingExisting = true;
  int _rating = 0;

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    final existing = await context.read<ScrobRatingsProvider>().ownRatingFor(
      tmdbId: widget.tmdbId,
      isShow: widget.isShow,
      seasonNumber: widget.seasonNumber,
    );
    if (!mounted) return;
    setState(() {
      if (existing != null) {
        _rating = existing.rating.round();
        _controller.text = existing.review ?? '';
      }
      _loadingExisting = false;
    });
  }

  Future<void> _submit() async {
    if (_rating <= 0 || _submitting) return;
    setState(() => _submitting = true);
    final review = _controller.text.trim();
    try {
      final saved = await context.read<ScrobRatingsProvider>().submitRating(
        tmdbId: widget.tmdbId,
        isShow: widget.isShow,
        rating: _rating.toDouble(),
        review: review.isEmpty ? null : review,
        seasonNumber: widget.seasonNumber,
      );
      if (!mounted) return;
      OverlaySheetController.closeAdaptive(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showErrorSnackBar(context, t.trakt.scrobSubmitRatingFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        mainAxisSize: .min,
        crossAxisAlignment: .start,
        children: [
          BottomSheetHeader(title: t.trakt.scrobRateTitle),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: .start,
              children: [
                if (_loadingExisting)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  Text(
                    t.trakt.scrobRatePrompt,
                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  StarRatingPicker(value: _rating, autofocus: true, onChanged: (v) => setState(() => _rating = v)),
                  const SizedBox(height: 16),
                  FocusableTextField(
                    controller: _controller,
                    maxLines: 4,
                    minLines: 3,
                    decoration: InputDecoration(hintText: t.trakt.scrobReviewHint, border: const OutlineInputBorder()),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: (_submitting || _rating <= 0) ? null : _submit,
                    child: _submitting
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(t.trakt.post),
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
