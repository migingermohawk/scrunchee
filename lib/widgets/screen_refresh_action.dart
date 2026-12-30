import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/focusable_action_bar.dart';
import '../i18n/strings.g.dart';
import '../utils/platform_detector.dart';
import 'tv_clock.dart';

/// The refresh icon for desktop and TV — the same icon Home's top bar has —
/// so every main screen refreshes the same way (BACKLOG-AA33 follow-up, user
/// 2026-10-21). Phones and tablets draw no refresh icon: they pull to refresh
/// ([PullToRefresh]) instead.
class ScreenRefreshAction extends StatefulWidget {
  final VoidCallback onRefresh;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onBack;

  /// The page's other actions, before the refresh icon in the same bar, so the
  /// remote moves along all of them. Shown on every device, phones included
  /// (UI-26: Social's "Your profile").
  final List<FocusableAction> leadingActions;

  const ScreenRefreshAction({
    super.key,
    required this.onRefresh,
    this.onNavigateLeft,
    this.onNavigateDown,
    this.onBack,
    this.leadingActions = const [],
  });

  @override
  State<ScreenRefreshAction> createState() => ScreenRefreshActionState();
}

class ScreenRefreshActionState extends State<ScreenRefreshAction> {
  final _barKey = GlobalKey<FocusableActionBarState>();

  void requestFocus() => _barKey.currentState?.requestFocusOnFirst();

  @override
  Widget build(BuildContext context) {
    final showRefresh = !PlatformDetector.isMobile(context);
    if (!showRefresh && widget.leadingActions.isEmpty) return const SizedBox.shrink();
    final bar = FocusableActionBar(
      key: _barKey,
      onNavigateLeft: widget.onNavigateLeft,
      onNavigateDown: widget.onNavigateDown,
      onBack: widget.onBack,
      actions: [
        ...widget.leadingActions,
        if (showRefresh)
          FocusableAction(icon: Symbols.refresh_rounded, tooltip: t.common.refresh, onPressed: widget.onRefresh),
      ],
    );
    if (!PlatformDetector.isTV()) return bar;
    // On TV the clock ends the bar, as on Home.
    return Row(mainAxisSize: MainAxisSize.min, children: [bar, const TvClock()]);
  }
}
