import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/mono_tokens.dart';
import '../widgets/clickable_cursor.dart';
import '../utils/text_input_diagnostics.dart';
import 'card_focus_scope.dart';
import 'dpad_navigator.dart';
import 'focus_glow_overlay.dart';
import 'focus_theme.dart';
import 'input_mode_tracker.dart';
import 'key_event_utils.dart';

String _describeFocusableKey(KeyEvent event) {
  return 'type=${event.runtimeType} logical=${event.logicalKey.keyLabel}/${event.logicalKey.keyId} '
      'physical=${event.physicalKey.usbHidUsage} deviceType=${event.deviceType} character=${event.character}';
}

void _logFocusableWrapper(String message) {
  TextInputDiagnostics.log('FocusableWrapper', message);
}

/// A wrapper widget that makes its child focusable with D-pad navigation support.
///
/// Provides:
/// - Visual focus indicator (border + scale animation)
/// - Keyboard/D-pad event handling (Enter/Select to activate)
/// - Optional auto-scroll to keep focused item visible
/// - Long-press detection for SELECT key
/// - Navigation callbacks (UP, BACK)
class FocusableWrapper extends StatefulWidget {
  /// The child widget to wrap.
  final Widget child;

  /// Called when the item is selected (Enter/Select/GamepadA).
  /// For short press when [enableLongPress] is true.
  final VoidCallback? onSelect;

  /// Called when long press is triggered (hold SELECT key or context menu key).
  /// Only triggered if [enableLongPress] is true.
  final VoidCallback? onLongPress;

  /// Called when focus changes.
  final ValueChanged<bool>? onFocusChange;

  /// Called when the user presses UP and there's no focusable item above.
  final VoidCallback? onNavigateUp;

  /// Called when the user presses DOWN and there's no focusable item below.
  final VoidCallback? onNavigateDown;

  /// Called when the user presses LEFT and there's no focusable item to the left.
  final VoidCallback? onNavigateLeft;

  /// Called when the user presses RIGHT and there's no focusable item to the right.
  final VoidCallback? onNavigateRight;

  /// Called when the user presses BACK.
  final VoidCallback? onBack;

  /// Whether this widget should request focus when first built.
  final bool autofocus;

  /// Optional external FocusNode for programmatic focus control.
  final FocusNode? focusNode;

  /// Border radius for the focus indicator.
  final double borderRadius;

  /// Per-corner radii for the focus indicator; overrides [borderRadius] when
  /// set (M3E grouped cards: large outer / small inner corners).
  final BorderRadius? borderRadii;

  /// Whether to scroll the widget into view when focused.
  final bool autoScroll;

  /// Alignment for auto-scroll (0.0 = start, 0.5 = center, 1.0 = end).
  final double scrollAlignment;

  /// Whether to use comfortable zone scrolling (only scroll if item is outside middle 60%).
  /// If false, always scrolls to [scrollAlignment].
  final bool useComfortableZone;

  /// Optional semantic label for accessibility.
  final String? semanticLabel;

  /// Whether the wrapper can receive focus.
  final bool canRequestFocus;

  /// Custom key event handler. Return any non-ignored result to stop default handling.
  /// This is called before the default key handling.
  final KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent;

  /// Whether to enable long-press detection for SELECT key.
  /// When enabled, holding SELECT triggers [onLongPress] after 500ms.
  /// Short press triggers [onSelect].
  final bool enableLongPress;

  /// Duration for long-press detection.
  final Duration longPressDuration;

  /// Whether to use background color instead of border for focus indicator.
  /// Useful for video controls where outline doesn't look good.
  final bool useBackgroundFocus;

  /// Custom color for the focus border. Only used when [useBackgroundFocus] is false.
  /// Useful for filled buttons where the default primary border blends in.
  final Color? focusColor;

  /// Whether to disable the scale animation on focus.
  /// Useful for elements like sliders where scaling looks odd.
  final bool disableScale;

  /// Draws the focus ring just inside the item instead of a gap outside it: for list rows that
  /// touch each other or sit against a clip, where an outside ring would be cut off.
  final bool insetFocusRing;

  /// Scale used for the focus animation, when [isCard] and the Focus pop-out setting is on.
  final double focusScale;

  /// A poster or row card: it pops out on focus. Everything else (pills, buttons, list rows)
  /// shows the ring only and never grows (TV feedback, 2026-11-06).
  final bool isCard;

  /// Whether to draw a glow around the focused widget.
  final bool useFocusGlow;

  /// Explicit size for the glow, when it should hug a sub-rect of [child]
  /// (e.g. just the poster, not the caption text below it) rather than the
  /// whole wrapper. Null falls back to the wrapper's own rendered size.
  final Size? glowSize;

  /// Skip drawing the focus border here and expose the focus state through a
  /// [CardFocusScope] instead, so the child places the border on the exact
  /// rect it wants highlighted (e.g. MediaCard's poster image).
  final bool delegateFocusBorder;

  /// Whether descendants can receive focus.
  /// Set to false when the child widget has its own Focus (e.g. buttons)
  /// that would compete with this wrapper's focus handling.
  final bool descendantsAreFocusable;

  const FocusableWrapper({
    super.key,
    required this.child,
    this.onSelect,
    this.onLongPress,
    this.onFocusChange,
    this.onNavigateUp,
    this.onNavigateDown,
    this.onNavigateLeft,
    this.onNavigateRight,
    this.onBack,
    this.autofocus = false,
    this.focusNode,
    this.borderRadius = FocusTheme.defaultBorderRadius,
    this.borderRadii,
    this.autoScroll = true,
    this.scrollAlignment = 0.5,
    this.useComfortableZone = false,
    this.semanticLabel,
    this.canRequestFocus = true,
    this.onKeyEvent,
    this.enableLongPress = false,
    this.longPressDuration = const Duration(milliseconds: 500),
    this.useBackgroundFocus = false,
    this.focusColor,
    this.disableScale = false,
    this.insetFocusRing = false,
    this.focusScale = FocusTheme.focusScale,
    this.isCard = false,
    this.useFocusGlow = false,
    this.glowSize,
    this.delegateFocusBorder = false,
    this.descendantsAreFocusable = true,
  });

  @override
  State<FocusableWrapper> createState() => _FocusableWrapperState();
}

class _FocusableWrapperState extends State<FocusableWrapper> with SingleTickerProviderStateMixin {
  late FocusNode _focusNode;
  bool _ownsNode = false;
  bool _isFocused = false;

  // Mouse hover, tracked independently of Flutter focus — a desktop user
  // browsing by hover never sets keyboard mode (that's InputModeTracker's
  // D-pad/keyboard state, a different concept), so before this the standard
  // focus chrome never appeared for a hovered-but-unfocused card. onEnter/
  // onExit only ever fire for an actual mouse pointer (never touch or
  // D-pad/remote), so this can't cross-talk with TV or touch input.
  bool _isHovering = false;

  // Created lazily on first focus/keyboard-mode build: touch scrolling builds
  // hundreds of these wrappers and must not pay for a Ticker per card.
  AnimationController? _animationController;
  Animation<double>? _scaleAnimation;

  // Long-press detection for SELECT key
  Timer? _longPressTimer;
  bool _isSelectKeyDown = false;

  @override
  void initState() {
    super.initState();
    _initFocusNode();
  }

  void _initFocusNode() {
    if (widget.focusNode != null) {
      _focusNode = widget.focusNode!;
      _ownsNode = false;
    } else {
      _focusNode = FocusNode(
        debugLabel: widget.semanticLabel ?? 'FocusableWrapper',
        canRequestFocus: widget.canRequestFocus,
      );
      _ownsNode = true;
    }
  }

  AnimationController _ensureAnimationController() {
    final existing = _animationController;
    if (existing != null) return existing;
    final controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
    _animationController = controller;
    _scaleAnimation = _createScaleAnimation(controller);
    return controller;
  }

  /// 0 to 1 as the card pops out; the size it grows to is read when drawing
  /// ([FocusTheme.cardScale]), so a change of the Focus pop-out size applies straight away.
  Animation<double> _createScaleAnimation(AnimationController controller) {
    return CurvedAnimation(parent: controller, curve: Curves.easeOutCubic);
  }

  @override
  void didUpdateWidget(FocusableWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Handle focusNode changes
    if (widget.focusNode != oldWidget.focusNode) {
      if (_ownsNode) {
        _focusNode.dispose();
      }
      _initFocusNode();
      // A reordered list can hand this state another item's node. The Focus widget reports no
      // change for a node that already had (or never had) focus, so read the new node's real
      // state; otherwise the old item's focus ring stays on this one.
      if (_isFocused != _focusNode.hasFocus) {
        _isFocused = _focusNode.hasFocus;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _updateScaleAnimation();
        });
      }
    }

    // Update canRequestFocus
    if (widget.canRequestFocus != oldWidget.canRequestFocus) {
      _focusNode.canRequestFocus = widget.canRequestFocus;
    }

    if (widget.focusScale != oldWidget.focusScale) {
      final controller = _animationController;
      if (controller != null) {
        _scaleAnimation = _createScaleAnimation(controller);
      }
    }
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _animationController?.dispose();
    if (_ownsNode) {
      _focusNode.dispose();
    }
    super.dispose();
  }

  void _handleFocusChange(bool hasFocus) {
    if (_isFocused != hasFocus) {
      setState(() {
        _isFocused = hasFocus;
      });

      // Reset long press state when focus is lost
      if (!hasFocus) {
        _longPressTimer?.cancel();
        _isSelectKeyDown = false;
      }

      _updateScaleAnimation();

      // Auto-scroll into view — a hover-driven read here would be a real UX
      // bug (the page shouldn't jump just because the mouse passed over a
      // card), so this stays tied to real focus only, not _updateHover.
      if (hasFocus && widget.autoScroll) {
        _scrollIntoView();
      }

      // Notify listener — a focus callback, not a hover one; kept separate
      // from _updateHover for the same reason.
      widget.onFocusChange?.call(hasFocus);
    }
  }

  void _updateHover(bool hovering) {
    if (_isHovering == hovering) return;
    setState(() => _isHovering = hovering);
    _updateScaleAnimation();
  }

  /// Pop-out scale is driven by whichever of focus-in-keyboard-mode or mouse
  /// hover is currently true — recomputed as a whole rather than reacting to
  /// either trigger in isolation, so e.g. hover ending while keyboard focus
  /// is still active doesn't incorrectly reverse the animation.
  void _updateScaleAnimation() {
    final active = (_isFocused && InputModeTracker.isKeyboardMode(context)) || _isHovering;
    if (active) {
      _ensureAnimationController().forward();
    } else {
      _animationController?.reverse();
    }
  }

  // Extra padding for focus decoration (scale + border extends beyond item bounds)
  // Scale 1.02 adds ~1% on each side, plus 2.5px border = ~8px total padding needed
  static const double _focusDecorationPadding = 8.0;

  void _scrollIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isFocused) return;

      final renderObject = context.findRenderObject();
      if (renderObject == null) return;

      // Find the nearest vertical scrollable that actually has scroll range.
      // Skip inner scrollables with no extent (e.g. shrinkWrap ListView
      // with NeverScrollableScrollPhysics inside an outer scroll view)
      // and horizontal scrollables (e.g. TabBarView) since we only do
      // vertical scroll calculations.
      var scrollable = Scrollable.maybeOf(context);
      while (scrollable != null) {
        final pos = scrollable.position;
        if (pos.axis == Axis.vertical && pos.maxScrollExtent > pos.minScrollExtent) break;
        scrollable = Scrollable.maybeOf(scrollable.context);
      }
      if (scrollable == null) return;

      final viewport = scrollable.context.findRenderObject() as RenderBox?;
      if (viewport == null) return;

      // Get item's position relative to viewport
      final itemBox = renderObject as RenderBox;
      final itemPosition = itemBox.localToGlobal(Offset.zero, ancestor: viewport);

      final viewportHeight = viewport.size.height;
      final itemHeight = itemBox.size.height;
      final itemVerticalCenter = itemPosition.dy + itemHeight / 2;

      // Account for focus decoration when checking item visibility
      final itemTop = itemPosition.dy - _focusDecorationPadding;
      final itemBottom = itemPosition.dy + itemHeight + _focusDecorationPadding;

      if (widget.useComfortableZone) {
        // Define comfortable zone - if item (including focus decoration) is within middle 60% of viewport, don't scroll
        final comfortZoneTop = viewportHeight * 0.2;
        final comfortZoneBottom = viewportHeight * 0.8;

        if (itemTop >= comfortZoneTop && itemBottom <= comfortZoneBottom) {
          // Item is in comfortable zone, no need to scroll
          return;
        }
      } else {
        // When not using comfortable zone, still skip scroll if item is already
        // close to target position (prevents jitter when navigating horizontally)
        final targetY = viewportHeight * widget.scrollAlignment;
        final distance = (itemVerticalCenter - targetY).abs();
        // Skip scroll if within half the item height of target
        if (distance < itemHeight / 2) {
          return;
        }
      }

      // Calculate target scroll offset for the immediate scrollable only.
      // This avoids Scrollable.ensureVisible which scrolls ALL ancestor scrollables,
      // which can cause issues with nested scroll views (e.g., chips bar scrolling
      // out of view when focusing grid items in library browse tab).
      final position = scrollable.position;
      final currentOffset = position.pixels;

      // Target: item center should be at scrollAlignment of viewport
      // Add padding to ensure focus decoration is fully visible
      final targetViewportY = viewportHeight * widget.scrollAlignment;
      var scrollDelta = itemVerticalCenter - targetViewportY;

      // If item would be near the top edge, add extra scroll to show focus decoration
      final projectedItemTop = itemTop - scrollDelta;
      if (projectedItemTop < _focusDecorationPadding) {
        scrollDelta -= (_focusDecorationPadding - projectedItemTop);
      }

      if (!position.maxScrollExtent.isFinite) return;
      final targetOffset = (currentOffset + scrollDelta).clamp(position.minScrollExtent, position.maxScrollExtent);

      position.animateTo(targetOffset, duration: const Duration(milliseconds: 200), curve: Curves.easeInOut);
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    KeyEventResult finish(KeyEventResult result, String reason) {
      _logFocusableWrapper(
        'node=${node.debugLabel} result=$result reason=$reason key=(${_describeFocusableKey(event)}) '
        'onNav(up=${widget.onNavigateUp != null},down=${widget.onNavigateDown != null},'
        'left=${widget.onNavigateLeft != null},right=${widget.onNavigateRight != null}) '
        'onSelect=${widget.onSelect != null} onBack=${widget.onBack != null}',
      );
      return result;
    }

    _logFocusableWrapper('node=${node.debugLabel} received key=(${_describeFocusableKey(event)})');

    if (SelectKeyUpSuppressor.consumeIfSuppressed(event)) {
      return finish(KeyEventResult.handled, 'select-key-up-suppressed');
    }

    // Call custom key handler first
    if (widget.onKeyEvent != null) {
      final result = widget.onKeyEvent!(node, event);
      if (result != KeyEventResult.ignored) {
        return finish(result, 'custom-onKeyEvent');
      }
    }

    if (widget.onBack != null) {
      final backResult = handleBackKeyAction(event, widget.onBack!);
      if (backResult != KeyEventResult.ignored) {
        return finish(backResult, 'onBack');
      }
    }

    // Handle SELECT key with optional long-press detection
    if (key.isSelectKey) {
      if (widget.enableLongPress) {
        if (event is KeyDownEvent) {
          // Only start timer on initial press, not repeats
          if (!_isSelectKeyDown) {
            _isSelectKeyDown = true;
            _longPressTimer?.cancel();
            _longPressTimer = Timer(widget.longPressDuration, () {
              // Long press detected
              if (mounted) {
                SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
                widget.onLongPress?.call();
              }
            });
          }
          return finish(KeyEventResult.handled, 'select-long-press-down');
        } else if (event is KeyRepeatEvent) {
          // Consume repeat events to prevent system sounds
          return finish(KeyEventResult.handled, 'select-long-press-repeat');
        } else if (event is KeyUpEvent) {
          final timerWasActive = _longPressTimer?.isActive ?? false;
          _longPressTimer?.cancel();
          if (timerWasActive && _isSelectKeyDown) {
            // Timer still active - short press
            widget.onSelect?.call();
          }
          // If timer already fired, long press was triggered - do nothing on key up
          _isSelectKeyDown = false;
          return finish(KeyEventResult.handled, 'select-long-press-up');
        }
      } else if (widget.onSelect != null) {
        return finish(handleOneShotSelect(event, widget.onSelect!), 'one-shot-select');
      }
    }

    // Ignore key up events for other keys
    if (!event.isActionable) {
      return finish(KeyEventResult.ignored, 'non-actionable');
    }

    // Context menu key
    if (key.isContextMenuKey) {
      SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
      widget.onLongPress?.call();
      return finish(KeyEventResult.handled, 'context-menu');
    }

    // UP arrow - if callback provided, navigate up
    if (key == LogicalKeyboardKey.arrowUp && widget.onNavigateUp != null) {
      widget.onNavigateUp!();
      return finish(KeyEventResult.handled, 'onNavigateUp');
    }

    // DOWN arrow - if callback provided, navigate down
    if (key == LogicalKeyboardKey.arrowDown && widget.onNavigateDown != null) {
      widget.onNavigateDown!();
      return finish(KeyEventResult.handled, 'onNavigateDown');
    }

    // LEFT arrow - if callback provided, navigate left (caller is responsible
    // for only providing this callback when the item is at the left edge)
    if (key == LogicalKeyboardKey.arrowLeft && widget.onNavigateLeft != null) {
      widget.onNavigateLeft!();
      return finish(KeyEventResult.handled, 'onNavigateLeft');
    }

    // RIGHT arrow - if callback provided, navigate right (caller is responsible
    // for only providing this callback when the item is at the right edge)
    if (key == LogicalKeyboardKey.arrowRight && widget.onNavigateRight != null) {
      widget.onNavigateRight!();
      return finish(KeyEventResult.handled, 'onNavigateRight');
    }

    return finish(KeyEventResult.ignored, 'fall-through');
  }

  @override
  Widget build(BuildContext context) {
    // Focus chrome builds in two cases: real keyboard/d-pad focus, or mouse
    // hover (a desktop user browsing by hover, who may never set keyboard
    // mode at all). In touch mode, with neither active, no card ever builds
    // it — skip the animated scale/border wrappers entirely, they cost real
    // build time multiplied by every card in a grid. At most one card is
    // ever hovered at a time, same bound the focused-card case already had,
    // so this doesn't reintroduce the per-card cost the original gate was
    // protecting against. The Focus node stays mounted regardless so d-pad
    // traversal finds the cards the moment keyboard mode activates (which
    // rebuilds this widget via the inherited dependency below).
    final isKeyboardMode = InputModeTracker.isKeyboardMode(context);
    final showFocus = (_isFocused && isKeyboardMode) || _isHovering;

    Widget inner;
    if (!isKeyboardMode && !_isHovering) {
      inner = widget.child;
    } else {
      final duration = FocusTheme.getAnimationDuration(context);
      final controller = _ensureAnimationController();
      // Update animation duration if theme changes
      if (controller.duration != duration) {
        controller.duration = duration;
      }

      inner = AnimatedBuilder(
        animation: _scaleAnimation!,
        builder: (context, child) {
          final canScale = widget.isCard && !widget.disableScale;
          final shouldScale = showFocus && canScale && FocusTheme.popOutEnabled;
          // A card that draws its own border (a poster) grows and glows there, so only the picture
          // pops out and its title stays put (Feature 75 pop-out sizes).
          if (widget.delegateFocusBorder) {
            return CardFocusScope(
              showFocus: showFocus,
              scale: canScale ? FocusTheme.cardScale(widget.focusScale) : 1.0,
              glow: widget.useFocusGlow,
              child: widget.child,
            );
          }
          // The glow (full-bleed cards) is drawn in an overlay above siblings so
          // it stays symmetric; the in-card decoration only carries the border.
          Widget card;
          {
            final focusDecoration = widget.useBackgroundFocus
                ? FocusTheme.focusBackgroundDecoration(
                    context,
                    isFocused: showFocus,
                    borderRadius: widget.borderRadius,
                    radii: widget.borderRadii,
                  )
                : FocusTheme.focusDecoration(
                    context,
                    isFocused: showFocus,
                    borderRadius: widget.borderRadius,
                    radii: widget.borderRadii,
                    color: widget.focusColor,
                    borderStrokeAlign: widget.insetFocusRing
                        ? BorderSide.strokeAlignInside
                        : BorderSide.strokeAlignOutside,
                  );
            card = AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              decoration: focusDecoration,
              child: widget.child,
            );
          }
          if (widget.useFocusGlow) {
            card = FocusGlowOverlay(
              isFocused: showFocus,
              borderRadius: widget.borderRadius,
              glowSize: widget.glowSize,
              color: widget.focusColor ?? FocusTheme.getFocusBorderColor(context),
              blurred: tokens(context).frostedGlass,
              child: card,
            );
          }
          final popScale = 1 + _scaleAnimation!.value * (FocusTheme.cardScale(widget.focusScale) - 1);
          return Transform.scale(scale: shouldScale ? popScale : 1.0, child: card);
        },
      );
    }

    Widget result = Focus(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      descendantsAreFocusable: widget.descendantsAreFocusable,
      onFocusChange: _handleFocusChange,
      onKeyEvent: _handleKeyEvent,
      child: inner,
    );

    // Add semantics if label provided
    if (widget.semanticLabel != null) {
      result = Semantics(label: widget.semanticLabel, button: widget.onSelect != null, child: result);
    }

    if (widget.onSelect != null || widget.onLongPress != null) {
      result = ClickableCursor(child: result);
    }

    // Mouse-only: onEnter/onExit never fire for touch or D-pad/remote input,
    // so this can't cross-talk with those modes' own focus handling above.
    result = MouseRegion(onEnter: (_) => _updateHover(true), onExit: (_) => _updateHover(false), child: result);

    return result;
  }
}
