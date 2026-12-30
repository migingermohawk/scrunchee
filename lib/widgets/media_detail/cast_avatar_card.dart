import 'package:flutter/material.dart';

import '../../focus/card_focus_scope.dart';
import '../../focus/focus_theme.dart';

/// One cast member's avatar + name + role, shared by
/// `media_detail_screen.dart`'s `_buildCastSectionContent` and
/// `request_detail_screen.dart`'s `_buildCastSection` (BACKLOG-Y4 phase 3)
/// — the visual card itself, not the row/focus mechanics around it: Library
/// uses a locked-focus-row node and `OptimizedMediaImage`+`MediaServerClient`
/// (server-authenticated images), Discovery uses a per-item `FocusNode`
/// chain and `CachedNetworkImage`+TMDB URLs (public, unauthenticated) —
/// genuinely different infrastructure, left entirely to each caller.
/// [avatarBuilder] is the seam: each screen supplies its own image widget,
/// already sized correctly by [size]; this widget only owns the shape
/// (circular clip, focus-border delegation) and the text layout beneath it.
///
/// [onTap] is optional because the two callers wire tap differently: Library
/// passes its activation callback to the surrounding locked-focus wrapper
/// instead (this card renders inside an already-tappable region), Discovery
/// has no such outer tap surface and needs this card to provide its own.
class CastAvatarCard extends StatelessWidget {
  final double size;
  final String name;
  final String? role;
  final TextStyle? nameStyle;
  final TextStyle? roleStyle;
  final WidgetBuilder avatarBuilder;
  final VoidCallback? onTap;
  final double innerPadding;

  /// BACKLOG-Y28 (2026-09-26, explicit user direction): centers the avatar
  /// and the name/role text beneath it, instead of the original left
  /// alignment. `false` (every caller before this) keeps today's exact
  /// layout — Library's TV Cast row is the first to opt in.
  final bool centered;

  const CastAvatarCard({
    super.key,
    required this.size,
    required this.name,
    this.role,
    this.nameStyle,
    this.roleStyle,
    required this.avatarBuilder,
    this.onTap,
    this.innerPadding = 3.0,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    final crossAxis = centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = centered ? TextAlign.center : TextAlign.start;
    final content = Padding(
      padding: EdgeInsets.all(innerPadding),
      child: SizedBox(
        width: size,
        child: Column(
          crossAxisAlignment: crossAxis,
          children: [
            CardFocusBorder(
              borderRadius: size / 2,
              glow: true,
              child: ClipOval(
                child: SizedBox(width: size, height: size, child: avatarBuilder(context)),
              ),
            ),
            // Room for a grown picture (Focus pop-out Medium and Large) above the name.
            SizedBox(height: 8 + FocusTheme.popOutRoom(size).ceilToDouble()),
            Expanded(
              child: Column(
                crossAxisAlignment: crossAxis,
                children: [
                  Text(name, style: nameStyle, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: textAlign),
                  if (role != null) ...[
                    const SizedBox(height: 2),
                    Text(role!, style: roleStyle, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: textAlign),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return onTap == null ? content : GestureDetector(onTap: onTap, child: content);
  }
}
