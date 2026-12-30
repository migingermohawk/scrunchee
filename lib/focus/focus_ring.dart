import 'package:flutter/material.dart';

import 'focus_theme.dart';
import 'hover_builder.dart';

/// Feature 75: the one "the remote is here" look. A ring in the theme's accent colour, drawn a small
/// gap outside the item so the page shows between them - which keeps it visible on something
/// already filled with the accent colour (a selected chip or sidebar item). It takes no layout space.
class FocusRingBorder extends BoxBorder {
  const FocusRingBorder({
    required this.color,
    this.width = FocusTheme.focusBorderWidth,
    this.gap = FocusTheme.focusRingGap,
  });

  final Color color;
  final double width;
  final double gap;

  @override
  BorderSide get top => BorderSide.none;

  @override
  BorderSide get bottom => BorderSide.none;

  @override
  bool get isUniform => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => FocusRingBorder(color: color, width: width * t, gap: gap * t);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    TextDirection? textDirection,
    BoxShape shape = BoxShape.rectangle,
    BorderRadius? borderRadius,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true;
    final outset = gap + width / 2;
    if (shape == BoxShape.circle) {
      canvas.drawCircle(rect.center, rect.shortestSide / 2 + outset, paint);
      return;
    }
    final rrect = (borderRadius ?? BorderRadius.zero).toRRect(rect).inflate(outset);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool operator ==(Object other) =>
      other is FocusRingBorder && other.color == color && other.width == width && other.gap == gap;

  @override
  int get hashCode => Object.hash(color, width, gap);
}

/// Feature 75: the focus ring as a [Decoration] that can fade in and out. Flutter only animates
/// its own border types, so an animated container switching to [FocusRingBorder] crashed; this
/// fades the ring's strength instead ([visible] 0 to 1).
class FocusRingDecoration extends Decoration {
  const FocusRingDecoration({
    required this.color,
    required this.borderRadius,
    this.visible = 1,
    this.gap = FocusTheme.focusRingGap,
    this.width = FocusTheme.focusBorderWidth,
  });

  final Color color;
  final BorderRadius borderRadius;
  final double visible;
  final double gap;
  final double width;

  FocusRingDecoration _withVisible(double v) =>
      FocusRingDecoration(color: color, borderRadius: borderRadius, visible: v, gap: gap, width: width);

  @override
  FocusRingDecoration? lerpFrom(Decoration? a, double t) {
    if (a == null) return _withVisible(visible * t);
    if (a is FocusRingDecoration) {
      return FocusRingDecoration(
        color: Color.lerp(a.color, color, t)!,
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
        visible: a.visible + (visible - a.visible) * t,
        gap: gap,
        width: width,
      );
    }
    return null;
  }

  @override
  FocusRingDecoration? lerpTo(Decoration? b, double t) {
    if (b == null) return _withVisible(visible * (1 - t));
    if (b is FocusRingDecoration) return b.lerpFrom(this, t);
    return null;
  }

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _FocusRingPainter(this);

  @override
  bool operator ==(Object other) =>
      other is FocusRingDecoration &&
      other.color == color &&
      other.borderRadius == borderRadius &&
      other.visible == visible &&
      other.gap == gap &&
      other.width == width;

  @override
  int get hashCode => Object.hash(color, borderRadius, visible, gap, width);
}

class _FocusRingPainter extends BoxPainter {
  _FocusRingPainter(this.decoration);

  final FocusRingDecoration decoration;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || decoration.visible <= 0) return;
    FocusRingBorder(
      color: decoration.color.withValues(alpha: decoration.color.a * decoration.visible.clamp(0.0, 1.0)),
      width: decoration.width,
      gap: decoration.gap,
    ).paint(canvas, offset & size, borderRadius: decoration.borderRadius);
  }
}

/// Feature 75: the ring for list and settings rows. Shows the accent ring while anything inside has
/// remote/keyboard focus, and turns off Material's own focus wash for the rows inside, so focus looks
/// the same as on posters and chips. Rows sit in clipped boxes next to each other, so by default the
/// ring is drawn just inside the row's edge ([inset]) instead of outside it.
class FocusRingRow extends StatefulWidget {
  const FocusRingRow({super.key, required this.child, this.borderRadius, this.inset = true});

  final Widget child;
  final BorderRadius? borderRadius;
  final bool inset;

  @override
  State<FocusRingRow> createState() => _FocusRingRowState();
}

class _FocusRingRowState extends State<FocusRingRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    // A mouse over the row shows the same ring as keyboard focus, as on TV, instead of Material's
    // faint hover wash (Windows feedback, 2026-11-08).
    return HoverBuilder(
      builder: (context, hovering) => _ring(theme, show: (_focused && keyboard) || hovering),
    );
  }

  Widget _ring(ThemeData theme, {required bool show}) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused != _focused) setState(() => _focused = focused);
      },
      child: Container(
        foregroundDecoration: FocusRingDecoration(
          color: FocusTheme.getFocusBorderColor(context),
          borderRadius: widget.borderRadius ?? BorderRadius.circular(FocusTheme.defaultBorderRadius),
          visible: show ? 1 : 0,
          // Inset: the ring's outer edge 1px inside the row.
          gap: widget.inset ? -(FocusTheme.focusBorderWidth + 1) : FocusTheme.focusRingGap,
        ),
        child: Theme(
          data: theme.copyWith(focusColor: Colors.transparent, hoverColor: Colors.transparent),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Feature 75: the focus ring for Flutter's own buttons (FilledButton, TextButton, OutlinedButton),
/// given through the theme as the focused-state shape. A pill like [StadiumBorder] that also draws
/// the accent ring a small gap outside itself, so the ring shows on an accent-filled button too.
/// Drawn only in keyboard/remote mode, so a button that is focused on a touch screen (a dialog's
/// autofocused button) looks as before.
class FocusRingStadiumBorder extends StadiumBorder {
  const FocusRingStadiumBorder({
    super.side,
    required this.ringColor,
    this.ringWidth = FocusTheme.focusBorderWidth,
    this.gap = FocusTheme.focusRingGap,
  });

  final Color ringColor;
  final double ringWidth;
  final double gap;

  @override
  FocusRingStadiumBorder copyWith({BorderSide? side}) =>
      FocusRingStadiumBorder(side: side ?? this.side, ringColor: ringColor, ringWidth: ringWidth, gap: gap);

  @override
  FocusRingStadiumBorder scale(double t) =>
      FocusRingStadiumBorder(side: side.scale(t), ringColor: ringColor, ringWidth: ringWidth * t, gap: gap * t);

  // Switch rather than blend with a plain pill, so the ring is never lost at the end of the
  // button's shape animation.
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => t < 0.5 ? a : this;

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => t < 0.5 ? this : b;

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) return;
    final outer = rect.inflate(gap + ringWidth / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outer, Radius.circular(outer.shortestSide / 2)),
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FocusRingStadiumBorder &&
      other.side == side &&
      other.ringColor == ringColor &&
      other.ringWidth == ringWidth &&
      other.gap == gap;

  @override
  int get hashCode => Object.hash(side, ringColor, ringWidth, gap);
}
