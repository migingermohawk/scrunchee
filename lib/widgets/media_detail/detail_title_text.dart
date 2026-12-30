import 'package:flutter/material.dart';

import '../fitting_title_text.dart';

/// Detail-screen title, shared by `media_detail_screen.dart`'s
/// `_buildDetailTitle` and `request_detail_screen.dart`'s three title call
/// sites (BACKLOG-Y4 phase 2) — always [FittingTitleText] on `displaySmall`,
/// the one base type-scale tier every one of those call sites already used
/// (Discovery's own TV hero, built in phase 1, drifted to `displayMedium`
/// with no explicit size — fixed here to the same `displaySmall`+explicit
/// `fontSize` convention Library's TV title already established, so the two
/// screens' TV titles are now genuinely the same size, not just close).
///
/// Deliberately takes no default for [color]/[shadowColor]: Library's hero
/// always wants white text with a drop shadow over its backdrop, but
/// Discovery's non-TV titles deliberately render in the theme's plain text
/// colour with no shadow at all (documented at their call sites — the hero
/// gradient there already fades to solid background, so a forced white
/// risked a new low-contrast bug in Light theme). A silent "defaults to
/// white" here would have quietly broken that second, equally real case —
/// every caller states its own intent instead.
class DetailTitleText extends StatelessWidget {
  final String title;
  final double? fontSize;
  final FontWeight fontWeight;
  final Color? color;
  final double? shadowBlur;
  final Color? shadowColor;
  final int maxLines;
  final TextAlign? textAlign;
  final AlignmentGeometry alignment;

  const DetailTitleText(
    this.title, {
    super.key,
    this.fontSize,
    this.fontWeight = FontWeight.bold,
    this.color,
    this.shadowBlur,
    this.shadowColor,
    this.maxLines = 2,
    this.textAlign,
    this.alignment = Alignment.centerLeft,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = (Theme.of(context).textTheme.displaySmall ?? const TextStyle()).copyWith(
      color: color,
      fontWeight: fontWeight,
      fontSize: fontSize,
      shadows: shadowBlur == null
          ? null
          : [Shadow(color: shadowColor ?? Colors.black.withValues(alpha: 0.5), blurRadius: shadowBlur!)],
    );

    return FittingTitleText(title, style: baseStyle, maxLines: maxLines, textAlign: textAlign, alignment: alignment);
  }
}
