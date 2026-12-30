import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show FocusNode, KeyEventResult;

import 'dpad_navigator.dart';
import 'key_event_utils.dart';

/// Which key pair drives index movement within a [LockedFocusRowController]
/// row. [horizontal] (the default, and every use before BACKLOG-Y2's Profile
/// Comments-row migration) is Left/Right-for-index, Up/Down-delegates-out —
/// every hub/tile rail in the app. [vertical] swaps that: Up/Down move the
/// index, boundary calls go to [LockedFocusRowController.handleKeyEvent]'s
/// `onNavigateUp`/`onNavigateDown`, Left always calls `onNavigateToSidebar`
/// (there's no horizontal sub-content in a vertical list to move within),
/// and Right is consumed as a no-op (locked: nothing to its right, but still
/// never lets focus escape).
enum LockedFocusRowAxis { horizontal, vertical }

/// Content-agnostic "locked focus" row engine (BACKLOG-Y2) — extracted from
/// `HubSection`'s original inline implementation (`lib/widgets/hub_section.dart`,
/// pre-2026-09-13) so Discovery/Profile's rows can get the same D-pad
/// robustness native library rows already have, without forcing non-library
/// content (Jellyseerr discover items, scrob comments) into `MediaItem`'s
/// shape just to reuse [HubSection] directly.
///
/// Owns exactly what [HubSection]'s own doc comment calls "locked" focus:
/// - A single [FocusNode] intercepts ALL arrow keys for the row.
/// - The visually-focused index is tracked here, not by Flutter's own focus
///   tree, so focus can never "escape" mid-row to some other widget.
/// - Entering the row (from another row, or from outside the rows) always
///   starts at the first item — BACKLOG-AA44 (2026-10-17, user decision)
///   dropped the old per-row remembered position.
///
/// Deliberately NOT responsible for: rendering, item content, activation
/// semantics beyond firing a callback, or scrolling — scroll geometry is
/// card-width/layout specific, so callers drive their own `ScrollController`
/// from the `onChanged` callback passed to [requestFocusAt]/[handleKeyEvent],
/// same as [HubSection]'s original `_scrollToIndex` did inline.
class LockedFocusRowController {
  LockedFocusRowController({required this.hubKey, String? debugLabel}) {
    focusNode = FocusNode(debugLabel: debugLabel ?? 'locked_focus_row_$hubKey');
  }

  /// Stable row identity, used for [focusNode]'s debug label — same role
  /// [MediaHub.id] played in the original [HubSection]-only implementation.
  final String hubKey;

  static const _longPressDuration = Duration(milliseconds: 500);
  static const _selectSuppressionTimeout = Duration(milliseconds: 220);
  static const _selectSuppressionGestureBackstop = Duration(seconds: 3);

  late final FocusNode focusNode;
  int _focusedIndex = 0;
  int get focusedIndex => _focusedIndex;

  Timer? _longPressTimer;
  bool _isSelectKeyDown = false;
  bool _longPressTriggered = false;

  bool _suppressSelectUntilKeyUp = false;
  Timer? _selectSuppressionTimer;
  Timer? _selectSuppressionMaxTimer;
  VoidCallback? _gestureSignalListener;
  ValueListenable<bool>? _activeGestureSignal;

  bool get hasFocusedItem => focusNode.hasFocus;

  /// Clears in-flight long-press state when this row loses real Flutter
  /// focus (e.g. the user tabbed/clicked away) — otherwise a stale timer
  /// could fire `onLongPress` for a row that's no longer focused. Callers
  /// should invoke this from a listener on [focusNode].
  void resetPressStateIfUnfocused() {
    if (!focusNode.hasFocus) {
      _longPressTimer?.cancel();
      _isSelectKeyDown = false;
      _longPressTriggered = false;
    }
  }

  void dispose() {
    _longPressTimer?.cancel();
    _selectSuppressionTimer?.cancel();
    _selectSuppressionMaxTimer?.cancel();
    _detachGestureSignalListener();
    focusNode.dispose();
  }

  /// Swallows every select key event (down, repeat, and the up that would
  /// otherwise fire [handleKeyEvent]'s `onActivate`) until the next key-up —
  /// ported from `TvBrowseRail`'s own mechanism (BACKLOG-Y9 phase 3.3),
  /// fixing a real reported bug (#1281): an Apple TV Siri Remote touch
  /// gesture can deliver a stray extra select within the same physical
  /// touch that just navigated Home, auto-playing whatever's focused
  /// (typically the first Continue Watching item).
  ///
  /// [gestureSignal], when supplied and currently `true`, holds suppression
  /// until the signal goes false (one activation per touch, no time
  /// heuristic) with [_selectSuppressionGestureBackstop] as a safety net
  /// against a dropped touch-end event. Without a live gesture (a held-key
  /// carry-over on a non-touch remote, or no signal supplied at all),
  /// suppression clears after the short [_selectSuppressionTimeout] instead.
  void suppressSelectUntilKeyUp({ValueListenable<bool>? gestureSignal}) {
    _longPressTimer?.cancel();
    _isSelectKeyDown = false;
    _longPressTriggered = false;
    _suppressSelectUntilKeyUp = true;
    _selectSuppressionTimer?.cancel();
    _selectSuppressionMaxTimer?.cancel();
    _detachGestureSignalListener();

    if (gestureSignal != null && gestureSignal.value) {
      _activeGestureSignal = gestureSignal;
      _gestureSignalListener = () {
        if (!(_activeGestureSignal?.value ?? false)) _clearSelectSuppression();
      };
      gestureSignal.addListener(_gestureSignalListener!);
      _selectSuppressionMaxTimer = Timer(_selectSuppressionGestureBackstop, _clearSelectSuppression);
    } else {
      _selectSuppressionTimer = Timer(_selectSuppressionTimeout, _clearSelectSuppression);
    }
  }

  void _clearSelectSuppression() {
    _selectSuppressionTimer?.cancel();
    _selectSuppressionTimer = null;
    _selectSuppressionMaxTimer?.cancel();
    _selectSuppressionMaxTimer = null;
    _suppressSelectUntilKeyUp = false;
    _detachGestureSignalListener();
  }

  void _detachGestureSignalListener() {
    final listener = _gestureSignalListener;
    if (listener != null) {
      _activeGestureSignal?.removeListener(listener);
      _gestureSignalListener = null;
    }
    _activeGestureSignal = null;
  }

  /// Focuses this row at [index] (clamped to `itemCount`), requests real
  /// Flutter focus on [focusNode], and calls [onChanged] so the caller can
  /// `setState`/scroll-follow.
  void requestFocusAt(int index, {required int itemCount, required VoidCallback onChanged}) {
    if (itemCount == 0) return;
    final clamped = index.clamp(0, itemCount - 1);
    _focusedIndex = clamped;
    focusNode.requestFocus();
    onChanged();
  }

  /// Focuses this row's first item — how every row is entered
  /// (BACKLOG-AA44: no remembered per-row position).
  void requestFocusAtStart({required int itemCount, required VoidCallback onChanged}) {
    requestFocusAt(0, itemCount: itemCount, onChanged: onChanged);
  }

  /// Moves the focused index back to the first item without requesting
  /// focus — for a row whose screen is coming back into view (BACKLOG-AA44:
  /// Back from a pushed page lands on the first poster too).
  void resetToStart() => _focusedIndex = 0;

  /// Clamps the focused index after the item count shrinks (e.g. a hub's
  /// items list changed under an already-mounted row) — mirrors
  /// [HubSection]'s original `didUpdateWidget` bounds check. Callers should
  /// call this from their own `didUpdateWidget` when item count can change.
  void clampToItemCount(int itemCount) {
    if (itemCount == 0) {
      _focusedIndex = 0;
      return;
    }
    final maxIndex = itemCount - 1;
    if (_focusedIndex > maxIndex) _focusedIndex = maxIndex;
  }

  /// Handles every arrow/select/back/context-menu key for this row. Returns
  /// [KeyEventResult.handled] far more aggressively than typical Flutter
  /// focus handling — that's the entire point of "locked": once this row
  /// has focus, Left/Right/Up/Down are always consumed so focus can't slip
  /// to some other widget mid-row (Left/Up at a boundary calls the matching
  /// callback instead of falling through to Flutter's own traversal).
  KeyEventResult handleKeyEvent(
    KeyEvent event, {
    required int itemCount,
    required VoidCallback onChanged,
    VoidCallback? onActivate,
    VoidCallback? onLongPress,
    VoidCallback? onBack,
    VoidCallback? onNavigateToSidebar,
    bool Function(bool isUp)? onVerticalNavigation,
    VoidCallback? onNavigateUp,
    VoidCallback? onNavigateDown,
    VoidCallback? onContextMenu,
    LockedFocusRowAxis axis = LockedFocusRowAxis.horizontal,
  }) {
    final key = event.logicalKey;

    if (key.isSelectKey) {
      if (_suppressSelectUntilKeyUp) {
        if (event is KeyUpEvent) _clearSelectSuppression();
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent) {
        if (!_isSelectKeyDown) {
          _isSelectKeyDown = true;
          _longPressTriggered = false;
          _longPressTimer?.cancel();
          _longPressTimer = Timer(_longPressDuration, () {
            if (_isSelectKeyDown) {
              _longPressTriggered = true;
              SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
              onLongPress?.call();
            }
          });
        }
        return KeyEventResult.handled;
      } else if (event is KeyRepeatEvent) {
        return KeyEventResult.handled;
      } else if (event is KeyUpEvent) {
        final timerWasActive = _longPressTimer?.isActive ?? false;
        _longPressTimer?.cancel();
        if (!_longPressTriggered && timerWasActive && _isSelectKeyDown) {
          onActivate?.call();
        }
        _isSelectKeyDown = false;
        _longPressTriggered = false;
        return KeyEventResult.handled;
      }
    }

    if (onBack != null) {
      final backResult = handleBackKeyAction(event, onBack);
      if (backResult != KeyEventResult.ignored) return backResult;
    }

    if (!event.isActionable) return KeyEventResult.ignored;
    if (itemCount == 0) return KeyEventResult.ignored;

    if (axis == LockedFocusRowAxis.vertical) {
      // Up/Down move the index here (swapped from horizontal's Left/Right);
      // Left always goes to the sidebar (a vertical list has no horizontal
      // sub-content to move within), Right is consumed as a no-op — same
      // "always handled" locked philosophy, just nothing lives there.
      if (key.isUpKey) {
        if (_focusedIndex > 0) {
          _focusedIndex--;
          onChanged();
        } else {
          onNavigateUp?.call();
        }
        return KeyEventResult.handled;
      }
      if (key.isDownKey) {
        if (_focusedIndex < itemCount - 1) {
          _focusedIndex++;
          onChanged();
        } else {
          onNavigateDown?.call();
        }
        return KeyEventResult.handled;
      }
      if (key.isLeftKey) {
        onNavigateToSidebar?.call();
        return KeyEventResult.handled;
      }
      if (key.isRightKey) {
        return KeyEventResult.handled;
      }
    } else {
      if (key.isLeftKey) {
        if (_focusedIndex > 0) {
          _focusedIndex--;
          onChanged();
        } else {
          onNavigateToSidebar?.call();
        }
        return KeyEventResult.handled;
      }

      if (key.isRightKey) {
        if (_focusedIndex < itemCount - 1) {
          _focusedIndex++;
          onChanged();
        }
        return KeyEventResult.handled;
      }

      if (key.isUpKey) {
        final handled = onVerticalNavigation?.call(true) ?? false;
        if (!handled) onNavigateUp?.call();
        return KeyEventResult.handled;
      }
      if (key.isDownKey) {
        onVerticalNavigation?.call(false);
        return KeyEventResult.handled;
      }
    }

    if (key.isContextMenuKey) {
      onContextMenu?.call();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }
}
