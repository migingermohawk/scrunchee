import 'package:flutter/material.dart';

import '../utils/platform_detector.dart';

/// Pull-to-refresh on phones and tablets, nothing elsewhere (desktop and TV
/// use the refresh icon in the top bar instead). One wrapper for every main
/// screen, so it behaves the same everywhere (BACKLOG-AA33 follow-up).
class PullToRefresh extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const PullToRefresh({super.key, required this.onRefresh, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!PlatformDetector.isMobile(context)) return child;
    return RefreshIndicator(onRefresh: onRefresh, child: child);
  }
}
