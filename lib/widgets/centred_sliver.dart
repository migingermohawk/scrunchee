import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// UI-12: on a wide desktop window a settings page is a centred column at
/// most this wide, so a switch sits next to its label instead of across the
/// screen (the user's number).
const double settingsMaxContentWidth = 1024;

/// Centres [sliver] in a column at most [maxWidth] wide. Narrower viewports
/// (phones, small windows) get [sliver] unchanged. The scroll view itself
/// stays full width, so the wheel and the scrollbar work anywhere.
class CentredSliver extends StatelessWidget {
  const CentredSliver({super.key, required this.maxWidth, required this.sliver});

  final double maxWidth;
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final spare = constraints.crossAxisExtent - maxWidth;
        if (spare <= 0) return sliver;
        return _PinnedSliverPadding(
          padding: EdgeInsets.symmetric(horizontal: spare / 2),
          sliver: sliver,
        );
      },
    );
  }
}

/// A [SliverPadding] that keeps a pinned sliver (the title bar) counted as covering the top of the
/// list. Flutter's own drops that, and a row scrolled into view, by focus or by code, then ends up
/// behind the bar.
class _PinnedSliverPadding extends SliverPadding {
  const _PinnedSliverPadding({required super.padding, super.sliver});

  @override
  RenderSliverPadding createRenderObject(BuildContext context) =>
      _RenderPinnedSliverPadding(padding: padding, textDirection: Directionality.of(context));
}

class _RenderPinnedSliverPadding extends RenderSliverPadding {
  _RenderPinnedSliverPadding({required super.padding, super.textDirection});

  @override
  void performLayout() {
    super.performLayout();
    final pinned = child?.geometry?.maxScrollObstructionExtent ?? 0;
    final own = geometry;
    if (pinned <= 0 || own == null || own.scrollOffsetCorrection != null) return;
    geometry = own.copyWith(maxScrollObstructionExtent: pinned);
  }
}
