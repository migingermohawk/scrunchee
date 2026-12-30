import 'package:flutter/material.dart';

import '../app_icon.dart';

/// Icon + title row shared by every section header on both detail screens
/// (Cast, Studio, Overview here; More Like This/scrob Ratings/Comments
/// already used this exact icon-then-text shape via GenericHubRow/
/// ScrobRatingsSection/TraktCommentsSection). Direct user request
/// (2026-09-20): Cast/Studio/Overview never had a leading icon at all,
/// reading as inconsistent next to the sections that did — and Library's
/// own Cast/Overview headers should match Discovery's exactly, not just
/// have their own icon.
class SectionHeaderRow extends StatelessWidget {
  const SectionHeaderRow({super.key, required this.icon, required this.title, this.style});

  final IconData icon;
  final String title;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, fill: 1),
        const SizedBox(width: 8),
        Flexible(child: Text(title, style: style)),
      ],
    );
  }
}
