import 'package:flutter/material.dart';

/// Rounded metadata/accent pill shared by `media_detail_screen.dart`'s
/// `_buildMetadataChip` (year/rating/runtime/quality/studio/genre chips) and
/// `request_detail_screen.dart`'s `_buildAccentPill` (certification/genre
/// pills, the requested-by attribution pill) — BACKLOG-Y3 phase 1.
///
/// Deliberately just the shape (container, radius, text, optional leading
/// icon, optional tap target) — callers decide colour/size. Library's
/// `_buildMetadataChip` always uses a neutral `secondaryContainer` tint.
/// Discovery used to colour its certification/genre pills with the theme's
/// accent instead (`_buildAccentPill`) — a real side-by-side comparison
/// against Library (BACKLOG-AA3 follow-up, 2026-10-08) found that an
/// unintended mismatch, not a deliberate difference worth keeping, so
/// Discovery's own `_buildInfoPill` now matches Library's neutral tint for
/// those two pills too. `_buildAccentPill` is kept for pills that genuinely
/// want the accent colour (the requested-by attribution pill). Only Library
/// scales its chips for TV.
class DetailPillChip extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final double horizontalPadding;
  final double verticalPadding;
  final double fontSize;
  final Widget? leading;
  final double leadingGap;
  final VoidCallback? onTap;

  const DetailPillChip({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.horizontalPadding = 12,
    this.verticalPadding = 6,
    this.fontSize = 13,
    this.leading,
    this.leadingGap = 4,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = TextStyle(color: foregroundColor, fontSize: fontSize, fontWeight: FontWeight.w600);
    final pill = Container(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: verticalPadding),
      decoration: BoxDecoration(color: backgroundColor, borderRadius: const BorderRadius.all(Radius.circular(100))),
      child: leading == null
          ? Text(label, style: textStyle)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leading!,
                SizedBox(width: leadingGap),
                Text(label, style: textStyle),
              ],
            ),
    );
    if (onTap == null) return pill;
    return InkWell(borderRadius: const BorderRadius.all(Radius.circular(100)), onTap: onTap, child: pill);
  }
}
