import 'package:flutter/material.dart';

import '../focus/focusable_button.dart';

/// A dialog action button that wraps [FocusableButton] around a [TextButton]
/// (or [FilledButton] when [isPrimary] is true).
///
/// Use in an [AlertDialog]'s `actions:` list — replaces the 4-line
/// `FocusableButton(onPressed: ..., child: TextButton(onPressed: ..., ...))`
/// boilerplate with a single call.
class DialogActionButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;
  final FocusNode? focusNode;
  final bool isPrimary;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onNavigateRight;

  /// BACKLOG-AA5 (2026-10-09, real Android TV report): [isPrimary]'s
  /// `FilledButton` look is a permanent style choice, not a real focus
  /// state — with no `autofocus` ever set, nothing actually requests
  /// D-pad focus for it, so it visually reads as "the highlighted/default
  /// choice" while Select does nothing until focus is moved there
  /// manually. `null` (default) autofocuses [isPrimary] buttons, matching
  /// how they already look; pass `false` explicitly for a dialog that
  /// wants a different button (or none) to receive initial focus.
  final bool? autofocus;

  const DialogActionButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.focusNode,
    this.isPrimary = false,
    this.onNavigateUp,
    this.onNavigateDown,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.autofocus,
  });

  @override
  Widget build(BuildContext context) {
    return FocusableButton(
      focusNode: focusNode,
      onPressed: onPressed,
      useBackgroundFocus: isPrimary,
      autofocus: autofocus ?? isPrimary,
      onNavigateUp: onNavigateUp,
      onNavigateDown: onNavigateDown,
      onNavigateLeft: onNavigateLeft,
      onNavigateRight: onNavigateRight,
      child: isPrimary
          ? FilledButton(onPressed: onPressed, child: Text(label))
          : TextButton(onPressed: onPressed, child: Text(label)),
    );
  }
}
