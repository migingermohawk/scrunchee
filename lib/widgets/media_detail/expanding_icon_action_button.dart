import 'package:flutter/material.dart';

import '../../focus/input_mode_tracker.dart';
import '../../utils/platform_detector.dart';
import '../hover_label.dart';

/// A compact icon-only action button. With D-pad or keyboard focus (TV and
/// desktop) it widens into a labelled pill; under the mouse it only fills with
/// the accent and shows its label in a [HoverLabel] below, so the buttons beside
/// it stay put (UI-13). Shared by Library's title page
/// (`_expandingIconActionButton` in `action_buttons.dart`) and Discovery's
/// (`request_detail_screen.dart`), so both behave the same.
class ExpandingIconActionButton extends StatefulWidget {
  final Widget icon;
  final VoidCallback? onPressed;
  final String label;
  final bool showFocus;
  final double actionSize;

  /// Idle-state icon/text tint override (e.g. a media-source badge's own
  /// per-tag color) — ignored under focus or the mouse, which always use the
  /// focus foreground color instead, same as the idle default.
  final Color? idleForegroundColor;

  /// The page's main action (UI-03): with a mouse or touch it rests filled
  /// with the accent, like Library's Play; with a keyboard or remote it rests
  /// like the others, so the fill still means focus.
  final bool filled;

  /// A long press shows the label too (Discovery's page on a phone).
  final bool longPressLabel;

  /// Multiplies every internal metric (icon size, padding, text size) —
  /// pass `TvLayoutConstants.scaleOf(context)` on TV, `1.0` elsewhere, same
  /// as every other TV-scaled metric in this app.
  final double scale;

  const ExpandingIconActionButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.label,
    required this.showFocus,
    required this.actionSize,
    this.scale = 1.0,
    this.idleForegroundColor,
    this.filled = false,
    this.longPressLabel = false,
  });

  @override
  State<ExpandingIconActionButton> createState() => _ExpandingIconActionButtonState();
}

class _ExpandingIconActionButtonState extends State<ExpandingIconActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // Feature 75 round 4 (TV feedback, 2026-11-05): focus widens the button to show its label and
    // fills it with the accent colour, like the sidebar and the pills. (Round 2 had tried the
    // gapped ring here instead.) The mouse fills it too, but never widens it (UI-13).
    final focusBg = colorScheme.primary;
    final focusFg = colorScheme.onPrimary;
    final restsFilled = widget.filled && !PlatformDetector.isTV() && !InputModeTracker.isKeyboardMode(context);
    final idleBg = restsFilled ? colorScheme.primary : colorScheme.secondaryContainer.withValues(alpha: 0.38);
    final idleFg = restsFilled ? colorScheme.onPrimary : colorScheme.onSecondaryContainer;
    final active = widget.showFocus || _isHovered;
    final expanded = widget.showFocus && widget.label.isNotEmpty;
    final bg = active ? focusBg : idleBg;
    final fg = active ? focusFg : (widget.idleForegroundColor ?? idleFg);
    final iconSize = 21 * widget.scale;
    final horizontalPadding = 17 * widget.scale;
    final iconGap = 7 * widget.scale;

    final button = MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onPressed,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: widget.actionSize,
              child: expanded
                  ? Padding(
                      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconTheme.merge(
                            data: IconThemeData(color: fg, size: iconSize),
                            child: widget.icon,
                          ),
                          SizedBox(width: iconGap),
                          Text(
                            widget.label,
                            style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15 * widget.scale),
                          ),
                        ],
                      ),
                    )
                  : SizedBox(
                      width: widget.actionSize,
                      child: Center(
                        child: IconTheme.merge(
                          data: IconThemeData(color: fg, size: iconSize),
                          child: widget.icon,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
    return HoverLabel(
      label: widget.label,
      enabled: !widget.showFocus,
      longPress: widget.longPressLabel,
      buttonHeight: widget.actionSize,
      child: button,
    );
  }
}
