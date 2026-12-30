import 'package:flutter/material.dart';

import '../utils/platform_detector.dart';

/// UI-26: the header of a main page that isn't built from slivers. It's the
/// same app bar as Settings and Search (the theme's title style and height),
/// with the page's actions on the same line at the right instead of on a row
/// of their own. On TV the title is left out, as on Home; the actions stay.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.actions});

  final String title;

  /// Usually a [FocusableActionBar], so the remote moves along the actions.
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final actions = this.actions;
    return AppBar(
      primary: false,
      automaticallyImplyLeading: false,
      title: PlatformDetector.isTV() ? null : Text(title),
      actions: [if (actions != null) actions],
      actionsPadding: const EdgeInsets.only(right: 12),
    );
  }
}
