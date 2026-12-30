import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import '../widgets/app_icon.dart';
import '../widgets/clickable_cursor.dart';
import 'focus_theme.dart';
import 'input_mode_tracker.dart';
import 'key_event_utils.dart';
import '../navigation/tab_navigator.dart';

typedef FocusableActionBuilder = Widget Function(BuildContext context, FocusableActionBuildState state);

class FocusableActionBuildState {
  final FocusNode focusNode;
  final bool isFocused;
  final bool showFocus;
  final bool isKeyboardMode;
  final Duration animationDuration;

  const FocusableActionBuildState({
    required this.focusNode,
    required this.isFocused,
    required this.showFocus,
    required this.isKeyboardMode,
    required this.animationDuration,
  });
}

class FocusableAction {
  final IconData icon;
  final Color? iconColor;
  final double iconFill;

  final String? debugLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  final String? tooltip;
  final VoidCallback? onPressed;
  final Widget? child;
  final FocusableActionBuilder? builder;

  /// Corner radius of the focus fill drawn behind [child] (or the default
  /// icon). Defaults to a circle (a pill on a wider action), the same for every
  /// top-bar icon (TV feedback, 2026-11-07: refresh and cast were rounded
  /// squares next to the bell's circle).
  final double focusBorderRadius;

  const FocusableAction({
    this.icon = Icons.circle,
    this.iconColor,
    this.iconFill = 1.0,
    this.debugLabel,
    this.focusNode,
    this.autofocus = false,
    this.tooltip,
    this.onPressed,
    this.child,
    this.builder,
    this.focusBorderRadius = 999,
  });
}

class FocusableActionBar extends StatefulWidget {
  final List<FocusableAction> actions;

  /// Called when the user presses down from any action button.
  final VoidCallback? onNavigateDown;

  /// Called when the user presses up from any action button.
  final VoidCallback? onNavigateUp;

  /// Called when the user presses left from the leftmost button.
  final VoidCallback? onNavigateLeft;

  /// Called when the user presses right from the rightmost button.
  final VoidCallback? onNavigateRight;

  /// Called when the user presses the back key while an action is focused.
  final VoidCallback? onBack;

  /// Called when any action in the row gains or loses focus.
  final ValueChanged<bool>? onFocusChange;

  final double spacing;
  final MainAxisSize mainAxisSize;

  /// Puts the first action on its own line, with the rest in a row underneath
  /// (a title page's main button on a phone, UI-23). Down and up move between
  /// the two lines.
  final bool firstOnOwnLine;

  const FocusableActionBar({
    super.key,
    required this.actions,
    this.onNavigateDown,
    this.onNavigateUp,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onBack,
    this.onFocusChange,
    this.spacing = 0,
    this.mainAxisSize = MainAxisSize.min,
    this.firstOnOwnLine = false,
  });

  @override
  State<FocusableActionBar> createState() => FocusableActionBarState();
}

class FocusableActionBarState extends State<FocusableActionBar> {
  late List<FocusNode> _focusNodes;
  late List<bool> _ownsFocusNodes;
  late List<VoidCallback> _focusListeners;
  late List<bool> _focusStates;
  late List<GlobalKey> _buttonKeys;
  bool _hasAnyFocus = false;
  // Real device report (2026-09-20): this row has no length limit of its
  // own — a media detail screen's full action set (play/trailer/shuffle/
  // download/watched/media-source/more/comments/ratings, up to 9 buttons)
  // could exceed the available width on a real TV, and a plain Row with no
  // scroll/wrap silently clips the overflow in a release build (no error,
  // just gone) — which took the TV-only comments/ratings buttons living at
  // the end of that row with it. Scrolling here is a no-op when everything
  // already fits (every other caller of this shared bar), so it's safe to
  // apply unconditionally rather than gating it to just the one screen that
  // exposed it.
  final ScrollController _scrollController = ScrollController();

  FocusNode? getFocusNode(int index) => index >= 0 && index < _focusNodes.length ? _focusNodes[index] : null;

  void requestFocusOnFirst() {
    if (_focusNodes.isNotEmpty) _focusNodes.first.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    _initNodes();
  }

  @override
  void didUpdateWidget(FocusableActionBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldRebuildFocusNodes(oldWidget)) {
      _disposeNodes();
      _initNodes();
    }
  }

  bool _shouldRebuildFocusNodes(FocusableActionBar oldWidget) {
    if (oldWidget.actions.length != widget.actions.length) return true;
    for (var i = 0; i < widget.actions.length; i++) {
      if (oldWidget.actions[i].focusNode != widget.actions[i].focusNode) return true;
      if (oldWidget.actions[i].debugLabel != widget.actions[i].debugLabel) return true;
    }
    return false;
  }

  void _initNodes() {
    _focusNodes = List.generate(
      widget.actions.length,
      (i) => widget.actions[i].focusNode ?? FocusNode(debugLabel: widget.actions[i].debugLabel ?? 'ActionBar[$i]'),
    );
    _ownsFocusNodes = List.generate(widget.actions.length, (i) => widget.actions[i].focusNode == null);
    _buttonKeys = List.generate(widget.actions.length, (_) => GlobalKey());
    _focusListeners = [];
    _focusStates = List.generate(widget.actions.length, (i) => _focusNodes[i].hasFocus);
    _hasAnyFocus = _focusNodes.any((node) => node.hasFocus);
    for (var i = 0; i < _focusNodes.length; i++) {
      final idx = i;
      void listener() {
        final hasFocus = _focusNodes[idx].hasFocus;
        if (_focusStates[idx] != hasFocus) {
          setState(() => _focusStates[idx] = hasFocus);
        }
        if (hasFocus) _scrollButtonIntoView(idx);
        _notifyRowFocusIfChanged();
      }

      _focusListeners.add(listener);
      _focusNodes[i].addListener(listener);
    }
  }

  // Post-frame: the button's own RenderBox (needed by Scrollable.ensureVisible)
  // isn't laid out yet within the same synchronous focus-change callback.
  void _scrollButtonIntoView(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _buttonKeys[index].currentContext;
      if (ctx == null) return;
      unawaited(
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          alignment: 0.5,
        ),
      );
    });
  }

  void _notifyRowFocusIfChanged() {
    final hasAnyFocus = _focusNodes.any((node) => node.hasFocus);
    if (_hasAnyFocus == hasAnyFocus) return;
    _hasAnyFocus = hasAnyFocus;
    widget.onFocusChange?.call(hasAnyFocus);
  }

  void _disposeNodes() {
    for (var i = 0; i < _focusNodes.length; i++) {
      _focusNodes[i].removeListener(_focusListeners[i]);
      if (_ownsFocusNodes[i]) {
        _focusNodes[i].dispose();
      }
    }
  }

  @override
  void dispose() {
    _disposeNodes();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboard = InputModeTracker.isKeyboardMode(context);
    final duration = FocusTheme.getAnimationDuration(context);

    final buttons = [
      for (var i = 0; i < widget.actions.length; i++)
        KeyedSubtree(key: _buttonKeys[i], child: _buildButton(i, isKeyboard, duration)),
    ];
    Widget line(List<Widget> items) => Row(
      mainAxisSize: widget.mainAxisSize,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0 && widget.spacing > 0) SizedBox(width: widget.spacing),
          items[i],
        ],
      ],
    );
    final row = _isStacked
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              buttons.first,
              if (widget.spacing > 0) SizedBox(height: widget.spacing),
              line(buttons.sublist(1)),
            ],
          )
        : line(buttons);
    // Scrolls instead of clipping when the row's natural width exceeds
    // what's available — see the ScrollController field's own doc for why.
    // A no-op (row already fits, nothing to scroll) for every caller that
    // never has enough actions to overflow.
    final scrollableRow = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      controller: _scrollController,
      child: row,
    );
    // While focus is outside the row (the common state — the user is browsing
    // content), every button is equally dimmed, so dim once at row level:
    // each sub-1.0 opacity is its own saveLayer, i.e. a full render-pass
    // switch on the tiled GPUs low-end TVs use, and these bars sit on screen
    // permanently. Per-button dims (below) take over only while the row holds
    // focus; mid-transition the two multiply, which stays visually seamless.
    return AnimatedOpacity(opacity: isKeyboard && !_hasAnyFocus ? 0.6 : 1.0, duration: duration, child: scrollableRow);
  }

  bool get _isStacked => widget.firstOnOwnLine && widget.actions.length > 1;

  Widget _buildButton(int index, bool isKeyboard, Duration duration) {
    final action = widget.actions[index];
    final isFocused = _focusStates[index];
    final showFocus = isFocused && isKeyboard;
    final opacity = isKeyboard && _hasAnyFocus && !isFocused ? 0.6 : 1.0;

    final buildState = FocusableActionBuildState(
      focusNode: _focusNodes[index],
      isFocused: isFocused,
      showFocus: showFocus,
      isKeyboardMode: isKeyboard,
      animationDuration: duration,
    );
    final customChild = action.builder?.call(context, buildState);

    return Focus(
      focusNode: _focusNodes[index],
      autofocus: action.autofocus,
      descendantsAreFocusable: false,
      onKeyEvent: (node, event) {
        if (widget.onBack != null) {
          final backResult = handleBackKeyAction(event, widget.onBack!);
          if (backResult != KeyEventResult.ignored) return backResult;
        }
        // Stacked, the first action is a line of its own: left and right stay
        // on a line, down and up cross between them.
        final onUpperLine = _isStacked && index == 0;
        final onLowerLine = _isStacked && index > 0;
        final firstOnLine = onLowerLine ? 1 : 0;
        return dpadKeyHandler(
          onSelect: action.onPressed,
          onLeft: index > firstOnLine
              ? () => _focusNodes[index - 1].requestFocus()
              : widget.onNavigateLeft ?? sidebarFromTabPage(context),
          onRight: !onUpperLine && index < _focusNodes.length - 1
              ? () => _focusNodes[index + 1].requestFocus()
              : widget.onNavigateRight,
          onDown: onUpperLine ? () => _focusNodes[1].requestFocus() : widget.onNavigateDown,
          onUp: onLowerLine ? () => _focusNodes[0].requestFocus() : widget.onNavigateUp,
          // Consume LEFT/RIGHT at the row's first/last button when no edge
          // callback is wired, so focus can't fall off the row (#1181).
          trapHorizontalEdges: true,
        )(node, event);
      },
      child: ClickableCursor(
        enabled: action.onPressed != null || action.child != null || customChild != null,
        child: AnimatedOpacity(
          opacity: showFocus ? 1.0 : opacity,
          duration: duration,
          child:
              customChild ??
              AnimatedContainer(
                duration: duration,
                // Feature 75 round 4 (TV feedback, 2026-11-05): the focused top-bar button is filled
                // with the accent colour, like the back arrow, the title page buttons and the sidebar.
                decoration: BoxDecoration(
                  color: showFocus ? Theme.of(context).colorScheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(action.focusBorderRadius),
                ),
                child:
                    action.child ??
                    IconButton(
                      icon: AppIcon(
                        action.icon,
                        fill: action.iconFill,
                        color: showFocus ? Theme.of(context).colorScheme.onPrimary : action.iconColor,
                      ),
                      tooltip: action.tooltip,
                      onPressed: action.onPressed,
                    ),
              ),
        ),
      ),
    );
  }
}
