import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/focus_ring.dart';
import '../focus/focus_theme.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/dpad_navigator.dart';
import 'app_icon.dart';

/// The 5-star picker (half-star steps, value 1-10) the comment and Scrob rating composers use.
/// Tap a star's left or right half; with a keyboard or remote, Left and Right change it by half a
/// star (it was tap-only, so a rating could not be set on TV). Up and Down move on, as usual.
class StarRatingPicker extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final bool autofocus;

  const StarRatingPicker({super.key, required this.value, required this.onChanged, this.autofocus = false});

  @override
  State<StarRatingPicker> createState() => _StarRatingPickerState();
}

class _StarRatingPickerState extends State<StarRatingPicker> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isLeftKey) {
      if (widget.value > 1) widget.onChanged(widget.value - 1);
      return KeyEventResult.handled;
    }
    if (key.isRightKey) {
      if (widget.value < 10) widget.onChanged(widget.value + 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showFocus = _focused && InputModeTracker.isKeyboardMode(context);
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: _onKey,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        foregroundDecoration: FocusRingDecoration(
          color: FocusTheme.getFocusBorderColor(context),
          borderRadius: BorderRadius.circular(FocusTheme.defaultBorderRadius),
          visible: showFocus ? 1 : 0,
        ),
        child: Row(
          mainAxisSize: .min,
          children: List.generate(5, (i) {
            final threshold = (i + 1) * 2;
            final filled = widget.value >= threshold;
            final half = widget.value == threshold - 1;
            return GestureDetector(
              onTapUp: (details) {
                final isRightHalf = details.localPosition.dx > 14;
                widget.onChanged((i * 2) + (isRightHalf ? 2 : 1));
              },
              child: Padding(
                padding: const EdgeInsets.only(right: 2),
                child: AppIcon(
                  half ? Symbols.star_half_rounded : Symbols.star_rounded,
                  fill: filled || half ? 1 : 0,
                  color: filled || half
                      ? Colors.amber.shade700
                      : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.34),
                  size: 28,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
