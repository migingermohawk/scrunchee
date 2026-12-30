import 'package:flutter/widgets.dart';

import '../utils/platform_detector.dart';

/// Swipe left or right on a pill page to move to the next or previous pill,
/// for pages whose pills filter one body instead of sitting over a
/// [TabBarView] (Search, Discovery, a Scrob profile). Library, Notifications,
/// Live TV and Downloads get this from their [TabBarView].
///
/// Phone only: like the [TabBarView]s, it is off where the side navigation
/// is shown (TV and desktop), where trackpad scrolls could switch pills by
/// accident. Horizontal rows inside the page keep their own swipes.
class SwipeTabSwitcher extends StatelessWidget {
  const SwipeTabSwitcher({super.key, required this.child, this.onPrevious, this.onNext});

  final Widget child;

  /// Swiping right; null on the first pill.
  final VoidCallback? onPrevious;

  /// Swiping left; null on the last pill.
  final VoidCallback? onNext;

  /// A fling slower than this is a stray drag, not a swipe.
  static const _minVelocity = 300.0;

  @override
  Widget build(BuildContext context) {
    if (PlatformDetector.shouldUseSideNavigation(context)) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity <= -_minVelocity) {
          onNext?.call();
        } else if (velocity >= _minVelocity) {
          onPrevious?.call();
        }
      },
      child: child,
    );
  }
}
