import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../focus/focus_theme.dart';
import '../focus/dpad_navigator.dart';
import '../services/settings_service.dart';
import '../utils/grid_size_calculator.dart';
import '../utils/layout_constants.dart';
import '../utils/platform_detector.dart';
import '../widgets/focus_builders.dart';
import '../widgets/focused_scroll_scaffold.dart';
import '../widgets/settings_builder.dart';

/// BACKLOG-AA39: View All for a row that has no full-list page of its own
/// (a detail page's Cast, Genres, Studio or Extras, Discovery's genre and
/// studio rows). Shows every item the row has, as a grid of the row's own
/// cards, and opens them the way the row does — so a cast member still
/// opens their page and an extra still plays.
class RowItemsGridScreen<T extends Object> extends StatelessWidget {
  final String title;
  final List<T> items;

  /// The row's own card builder — see `GenericHubRow.cardBuilder`.
  final Widget Function(
    BuildContext context,
    T item, {
    required int index,
    required double width,
    required double height,
    required bool isMixedHub,
  })
  cardBuilder;

  final void Function(T item) onActivate;
  final FutureOr<bool> Function(T item)? onActivateOverride;
  final void Function(T item, int index)? onLongPress;

  /// Card shape, as in the row: square (people), 16:9, or a 2:3 poster.
  final bool squareCards;
  final bool wideCards;

  /// A fixed card shape (height / width), for a row with its own tile size.
  final double? cardAspectRatio;
  final bool showsCaption;
  final bool useFocusGlow;
  final bool delegateFocusBorder;
  final double? focusBorderRadius;

  const RowItemsGridScreen({
    super.key,
    required this.title,
    required this.items,
    required this.cardBuilder,
    required this.onActivate,
    this.onActivateOverride,
    this.onLongPress,
    this.squareCards = false,
    this.wideCards = false,
    this.cardAspectRatio,
    this.showsCaption = true,
    this.useFocusGlow = true,
    this.delegateFocusBorder = true,
    this.focusBorderRadius,
  });

  void _activate(T item) {
    final override = onActivateOverride;
    if (override == null) {
      onActivate(item);
      return;
    }
    unawaited(
      Future.sync(() => override(item)).then((handled) {
        if (!handled) onActivate(item);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTv = PlatformDetector.isTV();
    return FocusedScrollScaffold(
      title: Text(title),
      slivers: [
        SettingsBuilder(
          prefs: const [SettingsService.libraryDensity],
          builder: (context) => SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final density = SettingsService.instance.read(SettingsService.libraryDensity);
                final available = constraints.crossAxisExtent;
                final baseWidth = GridSizeCalculator.getCellWidth(available, context, density);
                final cellWidth = wideCards || cardAspectRatio != null ? baseWidth * 1.5 : baseWidth;
                final columns = (available / cellWidth).floor().clamp(1, 1000);
                final width = GridSizeCalculator.getCellWidthForColumnCount(available, columns);
                final cardWidth = width - 6;
                final cardHeight = cardAspectRatio != null
                    ? cardWidth * cardAspectRatio!
                    : squareCards
                    ? cardWidth
                    : wideCards
                    ? cardWidth * 9 / 16
                    : cardWidth * 1.5;
                // Focus pop-out Medium and Large (Feature 75): room for the grown card above the
                // first row, between cells, and under it (its caption moves down by as much). Zero
                // on Small.
                final popRoom = FocusTheme.popOutRoom(cardHeight).ceilToDouble();
                final captionBudget = showsCaption ? (isTv ? 40 : (squareCards ? 58 : 33)) + popRoom : 0;
                return SliverPadding(
                  padding: EdgeInsets.only(top: popRoom),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: GridLayoutConstants.crossAxisSpacing + popRoom,
                      mainAxisSpacing: GridLayoutConstants.crossAxisSpacing + popRoom,
                      childAspectRatio: width / (cardHeight + captionBudget + 6),
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _RowGridCell(
                      onActivate: () => _activate(items[index]),
                      onLongPress: onLongPress == null ? null : () => onLongPress!(items[index], index),
                      useFocusGlow: useFocusGlow,
                      delegateFocusBorder: delegateFocusBorder,
                      borderRadius: focusBorderRadius ?? FocusTheme.defaultBorderRadius,
                      glowSize: Size(cardWidth, cardHeight),
                      child: cardBuilder(
                        context,
                        items[index],
                        index: index,
                        width: cardWidth,
                        height: cardHeight,
                        isMixedHub: false,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _RowGridCell extends StatefulWidget {
  final VoidCallback onActivate;
  final VoidCallback? onLongPress;
  final bool useFocusGlow;
  final bool delegateFocusBorder;
  final double borderRadius;
  final Size glowSize;
  final Widget child;

  const _RowGridCell({
    required this.onActivate,
    required this.onLongPress,
    required this.useFocusGlow,
    required this.delegateFocusBorder,
    required this.borderRadius,
    required this.glowSize,
    required this.child,
  });

  @override
  State<_RowGridCell> createState() => _RowGridCellState();
}

class _RowGridCellState extends State<_RowGridCell> {
  final FocusNode _node = FocusNode();

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (!mounted) return;
    setState(() {});
    if (_node.hasFocus) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150));
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChange);
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey.isSelectKey) {
      widget.onActivate();
      return KeyEventResult.handled;
    }
    if (event.logicalKey.isContextMenuKey && widget.onLongPress != null) {
      widget.onLongPress!();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: FocusBuilders.buildFocusableCard(
        context: context,
        focusNode: _node,
        isFocused: _node.hasFocus,
        onKeyEvent: _onKey,
        onTap: widget.onActivate,
        onLongPress: widget.onLongPress,
        useFocusGlow: widget.useFocusGlow,
        delegateFocusBorder: widget.delegateFocusBorder,
        borderRadius: widget.borderRadius,
        glowSize: widget.useFocusGlow ? widget.glowSize : null,
        child: widget.child,
      ),
    );
  }
}
