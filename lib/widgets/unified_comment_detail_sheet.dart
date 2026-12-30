import 'package:flutter/material.dart';

import '../models/comments/unified_comment.dart';
import '../providers/scrob_pictures_provider.dart';
import 'comment_card.dart';

/// A comment from the merged list on a title page, in the one comment sheet.
class UnifiedCommentDetailSheet extends StatelessWidget {
  final UnifiedComment comment;

  const UnifiedCommentDetailSheet({super.key, required this.comment});

  @override
  Widget build(BuildContext context) =>
      CommentSheet(comment: commentViewOf(comment, avatarUrl: commentAvatarUrl(context, comment)));
}
