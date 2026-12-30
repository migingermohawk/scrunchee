import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'rasterized_gradient.dart';

/// UI-26: the round back / up / home buttons in a title page's top-left
/// corner, in Library and in Discovery, with a scrim behind them once the page
/// has scrolled. Before, the fade there was too light and a section heading
/// scrolling under the buttons ("More like this", "Cast") showed through
/// them. Now a near-solid band covers the buttons' height and fades out below.
///
/// Put it at the top of the page's [Stack] across the full width:
/// `Positioned(top: 0, left: 0, right: 0, child: TitlePageCornerButtons(...))`.
class TitlePageCornerButtons extends StatelessWidget {
  const TitlePageCornerButtons({super.key, required this.buttons, this.scrollOffset});

  /// The buttons, left to right ([AppBarBackButton], [CircularIconActionButton]).
  final List<Widget> buttons;

  /// How far the page has scrolled. Null (TV's title page, which doesn't
  /// scroll under the buttons) draws no scrim.
  final ValueListenable<double>? scrollOffset;

  /// How far below the buttons the scrim fades out.
  static const double fadeHeight = 24;

  /// The band's strength behind the buttons: a heading under it doesn't read.
  static const double scrimAlpha = 0.95;

  @override
  Widget build(BuildContext context) {
    final row = Align(
      alignment: Alignment.topLeft,
      child: Row(mainAxisSize: MainAxisSize.min, children: buttons),
    );
    final offset = scrollOffset;
    if (offset == null) return row;
    final background = Theme.of(context).scaffoldBackgroundColor;
    final solid = background.withValues(alpha: scrimAlpha);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          bottom: -fadeHeight,
          // Hidden, it lets taps through; once it shows, a tap on the band doesn't
          // reach the hidden card under it (the band is opaque to taps).
          child: ValueListenableBuilder<double>(
            valueListenable: offset,
            builder: (context, value, child) => IgnorePointer(
              ignoring: value < 50,
              child: AnimatedOpacity(
                key: const Key('title-page-corner-scrim'),
                opacity: (value / 100).clamp(0.0, 1.0),
                duration: const Duration(milliseconds: 150),
                child: child,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ColoredBox(color: solid)),
                SizedBox(
                  height: fadeHeight,
                  child: RasterizedGradient(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [solid, background.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        row,
      ],
    );
  }
}
