import 'package:flutter/material.dart';

import '../utils/platform_detector.dart';

/// The small label under a button the mouse is over (UI-13). It is drawn in the
/// overlay, so nothing in the row moves.
///
/// [Tooltip] does the showing, hides it on leaving and on a press, and keeps to
/// one label at a time. This adds what it leaves out: the label also goes when
/// the page scrolls, and as soon as the page starts to close or be covered.
class HoverLabel extends StatefulWidget {
  final String label;

  /// Off while the button shows its label itself (keyboard or remote focus).
  final bool enabled;

  /// On a phone, show the label on a long press (the plain system tooltip).
  final bool longPress;

  /// The button's height, so the label sits just below it.
  final double buttonHeight;

  final Widget child;

  const HoverLabel({
    super.key,
    required this.label,
    required this.child,
    required this.buttonHeight,
    this.enabled = true,
    this.longPress = false,
  });

  @override
  State<HoverLabel> createState() => _HoverLabelState();
}

class _HoverLabelState extends State<HoverLabel> {
  /// Keeps the button's own state when the tooltip is added or taken away.
  final _childKey = GlobalKey();
  ScrollPosition? _scroll;
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(Tooltip.dismissAllToolTips);
      _scroll = scroll?..addListener(Tooltip.dismissAllToolTips);
    }
    final route = ModalRoute.of(context);
    if (route != _route) {
      _stopWatchingRoute();
      _route = route;
      route?.animation?.addStatusListener(_onClosing);
      route?.secondaryAnimation?.addStatusListener(_onCovered);
    }
  }

  void _onClosing(AnimationStatus status) {
    if (status == AnimationStatus.reverse) Tooltip.dismissAllToolTips();
  }

  void _onCovered(AnimationStatus status) {
    if (status == AnimationStatus.forward) Tooltip.dismissAllToolTips();
  }

  void _stopWatchingRoute() {
    _route?.animation?.removeStatusListener(_onClosing);
    _route?.secondaryAnimation?.removeStatusListener(_onCovered);
  }

  @override
  void dispose() {
    _scroll?.removeListener(Tooltip.dismissAllToolTips);
    _stopWatchingRoute();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = KeyedSubtree(key: _childKey, child: widget.child);
    if (!widget.enabled || widget.label.isEmpty) return child;
    // A phone has no mouse: keep the usual long-press tooltip where there was one.
    if (widget.longPress && PlatformDetector.isMobile(context)) return Tooltip(message: widget.label, child: child);
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: widget.label,
      preferBelow: true,
      verticalOffset: widget.buttonHeight / 2 + 6,
      waitDuration: const Duration(milliseconds: 100),
      exitDuration: Duration.zero,
      // The mouse only: a touch never raises it.
      triggerMode: TooltipTriggerMode.manual,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: ShapeDecoration(color: colors.primary, shape: const StadiumBorder()),
      textStyle: TextStyle(color: colors.onPrimary, fontWeight: FontWeight.w700, fontSize: 14),
      child: child,
    );
  }
}
