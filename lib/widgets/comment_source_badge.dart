import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/comments/unified_comment.dart';

/// Source names are proper nouns (brand names), deliberately not run
/// through i18n, same as how "Trakt" itself already appears as literal
/// text elsewhere in the app. Shared between [CommentSourceBadge] and the
/// "Group by source" filter pills (`trakt_comments_screen.dart`) so both
/// agree on the exact same labels.
String commentSourceLabel(CommentSource source) => switch (source) {
  CommentSource.trakt => 'Trakt',
  CommentSource.tmdb => 'TMDB',
  CommentSource.scrob => 'scrob',
};

/// Small source-name pill shown on a comment card/detail when more than one
/// comment source is active at once (BACKLOG-U5, per the user's own request
/// — "add an icon on each comment to indicate source"). Real logo assets
/// added 2026-09-08 (previously text-only, despite that original request) —
/// reuses the same Trakt/TMDB marks already shipped elsewhere in the app
/// (`assets/trakt_circlemark.svg`, tracker settings; `assets/rating_icons/
/// tmdb.svg`, the media-detail rating row). scrob's real mark
/// (`assets/scrob_mark.png`, BACKLOG-U9, added 2026-09-11) replaced the
/// generic podcast-icon placeholder — full-color gradient (purple/magenta),
/// not tinted, same treatment as TMDB's own full-color mark below.
class CommentSourceBadge extends StatelessWidget {
  final CommentSource source;

  const CommentSourceBadge({super.key, required this.source});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iconColor = theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: .min,
        children: [
          _sourceIcon(iconColor),
          const SizedBox(width: 4),
          Text(
            commentSourceLabel(source),
            style: theme.textTheme.labelSmall?.copyWith(color: iconColor, fontWeight: .w600),
          ),
        ],
      ),
    );
  }

  Widget _sourceIcon(Color mutedColor) => switch (source) {
    // Trakt's mark is a monochrome circlemark, tinted to match the badge
    // text (same convention as trackers_settings_screen.dart's own use of
    // this asset).
    CommentSource.trakt => SvgPicture.asset(
      'assets/trakt_circlemark.svg',
      width: 12,
      height: 12,
      theme: SvgTheme(currentColor: mutedColor),
    ),
    // TMDB's mark is a real full-color logo (blue/green) - not tinted, same
    // as its existing use on the media-detail rating row.
    CommentSource.tmdb => SvgPicture.asset('assets/rating_icons/tmdb.svg', width: 16, height: 16),
    CommentSource.scrob => Image.asset('assets/scrob_mark.png', width: 12, height: 12),
  };
}
