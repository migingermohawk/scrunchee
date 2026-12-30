import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../i18n/strings.g.dart';
import '../utils/formatters.dart';
import 'app_icon.dart';
import 'comment_card.dart';
import 'overlay_sheet.dart';

/// A friend's comment in full (Feature 55): slides up on a phone, a popup on
/// TV and desktop (the app's one adaptive sheet), instead of jumping to the
/// title. "Open title" goes there when wanted.
Future<void> showFriendCommentSheet(
  BuildContext context, {
  required String author,
  String? avatarUrl,
  required String title,
  required String content,
  required DateTime createdAt,
  double? rating,
  required VoidCallback onOpenTitle,
}) => OverlaySheetController.showAdaptive<void>(
  context,
  showDragHandle: true,
  builder: (sheetContext) => FriendCommentSheet(
    author: author,
    avatarUrl: avatarUrl,
    title: title,
    content: content,
    createdAt: createdAt,
    rating: rating,
    onOpenTitle: () {
      Navigator.of(sheetContext).pop();
      onOpenTitle();
    },
  ),
);

class FriendCommentSheet extends StatelessWidget {
  final String author;
  final String? avatarUrl;
  final String title;
  final String content;
  final DateTime createdAt;
  final double? rating;
  final VoidCallback onOpenTitle;

  const FriendCommentSheet({
    super.key,
    required this.author,
    this.avatarUrl,
    required this.title,
    required this.content,
    required this.createdAt,
    this.rating,
    required this.onOpenTitle,
  });

  @override
  Widget build(BuildContext context) {
    return CommentSheet(
      comment: CommentView(
        heading: author,
        avatarUrl: avatarUrl,
        aboutTitle: title,
        content: content,
        createdAt: createdAt,
        ratingLabel: rating == null ? null : formatRating(rating!),
      ),
      extras: [
        const SizedBox(height: 20),
        // Focus starts on the comment's text (UI-01); Down reaches this.
        FilledButton.icon(
          onPressed: onOpenTitle,
          icon: const AppIcon(Symbols.open_in_new_rounded, size: 18),
          label: Text(t.social.openTitle),
        ),
      ],
    );
  }
}
