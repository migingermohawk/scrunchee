import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../focus/key_event_utils.dart';
import '../../media/library_first_character.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/clickable_cursor.dart';
import 'alpha_jump_helper.dart';

/// Vertical strip of letters for jumping through sorted library items.
///
/// Pre-computes a cumulative index map from [firstCharacters] data so that
/// tapping a letter triggers [onJump] with the item index where that letter
/// begins. Alphabet-sized lists stay complete and compact vertically when
/// needed; larger character sets are thinned to the highest-count letters.
/// Supports both touch (tap/drag) and D-pad (up/down/select) input.
class AlphaJumpBar extends StatefulWidget {
  final List<LibraryFirstCharacter> firstCharacters;
  final void Function(int targetIndex) onJump;
  final bool descending;

  /// The letter currently visible at the top of the grid, derived from the
  /// actual item's sort title by the parent widget.
  final String currentLetter;
  final FocusNode? focusNode;
  final VoidCallback? onNavigateLeft;
  final VoidCallback? onBack;

  /// Whether to prepend a "clear filter" entry to the top of this bar's own
  /// list, reachable by the same up/down navigation as the letters. Jellyfin
  /// libraries use this bar as a NameStartsWith filter (no per-letter count
  /// endpoint to scroll-jump against — see library_alpha_bar_strategy.dart),
  /// and a filter-clear affordance living only in the chips row at the top
  /// of the screen was reported as too far from the bar itself to reach
  /// from a remote (#29 follow-up). Ignored (no entry shown) when
  /// [onClearFilter] is null.
  final VoidCallback? onClearFilter;

  const AlphaJumpBar({
    super.key,
    required this.firstCharacters,
    required this.onJump,
    required this.currentLetter,
    this.descending = false,
    this.focusNode,
    this.onNavigateLeft,
    this.onBack,
    this.onClearFilter,
  });

  @override
  State<AlphaJumpBar> createState() => _AlphaJumpBarState();
}

class _AlphaJumpBarState extends State<AlphaJumpBar> {
  late AlphaJumpHelper _helper;

  /// Subset of letters actually rendered, filtered by available height.
  List<String> _displayed = const [];

  /// Currently highlighted entry index (for D-pad navigation) — indexes into
  /// the *effective* entry list, i.e. including the leading clear entry when
  /// [AlphaJumpBar.onClearFilter] is set. Entry 0 is the clear entry in that
  /// case; otherwise entries map 1:1 to [_displayed].
  int _highlightedIndex = 0;

  /// Whether this bar currently has focus (for D-pad mode).
  bool _hasFocus = false;

  /// Debounce timer for keyboard-driven jumps.
  Timer? _debounce;

  /// Minimum vertical space per letter slot.
  static const double _minLetterHeight = 20.0;

  /// Keep canonical alphabet bars complete instead of hiding trailing letters
  /// on shorter TV viewports.
  static const int _maxCompactLetterCount = 27;

  bool get _hasClearEntry => widget.onClearFilter != null;
  int get _entryCount => _displayed.length + (_hasClearEntry ? 1 : 0);

  /// Null return means "the clear entry" — callers branch on that.
  String? _letterForEntry(int entryIndex) {
    if (_hasClearEntry) {
      if (entryIndex == 0) return null;
      return _displayed[entryIndex - 1];
    }
    return _displayed[entryIndex];
  }

  @override
  void initState() {
    super.initState();
    _helper = AlphaJumpHelper(widget.firstCharacters, descending: widget.descending);
    _displayed = _helper.letters;
  }

  @override
  void didUpdateWidget(AlphaJumpBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.firstCharacters != widget.firstCharacters || oldWidget.descending != widget.descending) {
      _helper = AlphaJumpHelper(widget.firstCharacters, descending: widget.descending);
      _clampHighlight();
    }
    final hadClearEntry = oldWidget.onClearFilter != null;
    if (hadClearEntry != _hasClearEntry) {
      // Keep pointing at the same letter across the clear-entry appearing/
      // disappearing (e.g. selecting a letter from this bar just applied
      // the filter, which adds the leading clear entry on this same
      // rebuild) rather than snapping back to the top.
      if (_hasClearEntry && !hadClearEntry) {
        _highlightedIndex += 1;
      } else if (!_hasClearEntry && hadClearEntry) {
        _highlightedIndex = (_highlightedIndex - 1).clamp(0, _entryCount - 1);
      }
      _clampHighlight();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _clampHighlight() {
    if (_entryCount > 0) {
      _highlightedIndex = _highlightedIndex.clamp(0, _entryCount - 1);
    } else {
      _highlightedIndex = 0;
    }
  }

  /// Recompute [_displayed] if the available letter count changed.
  void _updateDisplayed(double availableHeight) {
    final maxLetters = (availableHeight / _minLetterHeight).floor();
    _displayed = _helper.letters.length <= _maxCompactLetterCount
        ? _helper.letters
        : _helper.displayLetters(maxLetters);
    _clampHighlight();
  }

  /// Find the nearest displayed letter at or before [letter] in the full list.
  /// Returns an empty string when [letter] is empty so callers can render an
  /// "unhighlighted" state — important for the Jellyfin filter UX where no
  /// letter is selected by default.
  String _nearestDisplayed(String letter) {
    if (letter.isEmpty) return '';
    if (_displayed.isEmpty) return letter;
    if (_displayed.contains(letter)) return letter;
    final pos = _helper.letters.indexOf(letter);
    if (pos < 0) return _displayed.first;
    String result = _displayed.first;
    for (final dl in _displayed) {
      final dlPos = _helper.letters.indexOf(dl);
      if (dlPos <= pos) result = dl;
    }
    return result;
  }

  void _activateEntry(int entryIndex) {
    if (entryIndex < 0 || entryIndex >= _entryCount) return;
    final letter = _letterForEntry(entryIndex);
    if (letter == null) {
      widget.onClearFilter?.call();
      return;
    }
    final index = _helper.indexForLetter(letter);
    if (index != null) widget.onJump(index);
  }

  /// Schedule a debounced jump to the currently highlighted entry.
  void _debouncedJump() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () => _activateEntry(_highlightedIndex));
  }

  /// Resolves a vertical drag position to an effective-entry index.
  int _entryIndexFromDy(double dy, double totalHeight) {
    if (_entryCount == 0) return 0;
    final index = (dy / totalHeight * _entryCount).floor();
    return index.clamp(0, _entryCount - 1);
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    final selectResult = handleOneShotSelect(event, () => _activateEntry(_highlightedIndex));
    if (selectResult != KeyEventResult.ignored) return selectResult;

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_highlightedIndex > 0) {
        setState(() => _highlightedIndex--);
        _debouncedJump();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (_highlightedIndex < _entryCount - 1) {
        setState(() => _highlightedIndex++);
        _debouncedJump();
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      widget.onNavigateLeft?.call();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.goBack ||
        event.logicalKey == LogicalKeyboardKey.gameButtonB) {
      widget.onBack?.call();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // TV: everything on this bar is legible at 10-foot viewing distance and
    // the focused letter grows, matching Plex's TV alphabet-jump treatment
    // — the previous sizing (a 20px-wide bar, 7-10px font) was carried over
    // unchanged from touch/desktop and was reported unreadable on TV.
    final isTv = PlatformDetector.isTV();
    final barWidth = isTv ? 64.0 : 20.0;
    final barRadius = isTv ? 32.0 : 10.0;

    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _handleKeyEvent,
      onFocusChange: (hasFocus) {
        setState(() {
          _hasFocus = hasFocus;
          if (hasFocus) {
            final displayed = _nearestDisplayed(widget.currentLetter);
            final idx = _displayed.indexOf(displayed);
            if (idx >= 0) _highlightedIndex = idx + (_hasClearEntry ? 1 : 0);
          }
        });
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          _updateDisplayed(constraints.maxHeight);

          if (_entryCount == 0) return const SizedBox.shrink();

          final currentLetter = _nearestDisplayed(widget.currentLetter);
          final entrySlotHeight = constraints.maxHeight / _entryCount;
          // Still read as "too small" after the first bump — the real
          // ceiling was markerSize (the box FittedBox scales the glyph
          // into), not fontSize: once fontSize exceeded what the box could
          // hold, raising it further did nothing. Raising both together
          // this time (#29 follow-up).
          final markerSize = isTv
              ? (entrySlotHeight - 2).clamp(26.0, 42.0).toDouble()
              : (entrySlotHeight - 2).clamp(10.0, 18.0).toDouble();
          final fontSize = isTv
              ? (entrySlotHeight * 0.75).clamp(24.0, 34.0).toDouble()
              : (entrySlotHeight * 0.58).clamp(7.0, 10.0).toDouble();
          // TV only: the focused entry grows in place — a floating bubble
          // off to the side was tried and explicitly rejected ("expand in
          // line not off to the side... a small hover effect", #29
          // follow-up). A plain SizedBox(height: entrySlotHeight) per row
          // (the original design) hard-clamps growth to that row's own
          // slice of the available height, which is what made every earlier
          // "just make the marker bigger" attempt invisible — dividing by
          // ~27 letters leaves each row only ~25-30px tall. Using Expanded
          // with a taller flex share for the highlighted row instead grows
          // that row's actual height (borrowing evenly from every other
          // row, so the column still exactly fills the available space, no
          // overflow) rather than just requesting a bigger child inside an
          // unchanged slot.
          const highlightedMarkerSize = 56.0;
          final highlightFlex = (highlightedMarkerSize / markerSize * 100).round();

          return ClickableCursor(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                final idx = _entryIndexFromDy(details.localPosition.dy, constraints.maxHeight);
                setState(() => _highlightedIndex = idx);
                _activateEntry(idx);
              },
              onVerticalDragUpdate: (details) {
                final idx = _entryIndexFromDy(details.localPosition.dy, constraints.maxHeight);
                if (idx != _highlightedIndex) {
                  setState(() => _highlightedIndex = idx);
                  _activateEntry(idx);
                }
              },
              child: Container(
                width: barWidth,
                decoration: BoxDecoration(
                  color: colorScheme.surface.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.all(Radius.circular(barRadius)),
                ),
                child: Column(
                  children: List.generate(_entryCount, (i) {
                    final letter = _letterForEntry(i);
                    final isClearEntry = letter == null;
                    final isCurrent = !isClearEntry && letter == currentLetter && !_hasFocus;
                    final isHighlighted = _hasFocus && i == _highlightedIndex;

                    BoxDecoration? decoration;
                    if (isHighlighted) {
                      decoration = BoxDecoration(color: colorScheme.primary, shape: BoxShape.circle);
                    } else if (isCurrent) {
                      decoration = BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.3),
                        shape: BoxShape.circle,
                      );
                    } else if (isClearEntry) {
                      decoration = BoxDecoration(
                        color: colorScheme.error.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      );
                    }

                    Color letterColor;
                    if (isHighlighted) {
                      letterColor = colorScheme.onPrimary;
                    } else if (isCurrent) {
                      letterColor = colorScheme.primary;
                    } else if (isClearEntry) {
                      letterColor = colorScheme.error;
                    } else {
                      letterColor = colorScheme.onSurface;
                    }

                    final grow = isTv && isHighlighted;
                    final effectiveMarkerSize = grow ? highlightedMarkerSize : markerSize;
                    final effectiveFontSize = grow ? fontSize * (highlightedMarkerSize / markerSize) : fontSize;

                    final markerChild = isClearEntry
                        ? AppIcon(Symbols.filter_alt_off_rounded, fill: 1, size: effectiveFontSize, color: letterColor)
                        : Text(
                            letter,
                            style: TextStyle(
                              fontSize: effectiveFontSize,
                              fontWeight: (isCurrent || isHighlighted) ? FontWeight.bold : FontWeight.normal,
                              color: letterColor,
                            ),
                          );

                    return Expanded(
                      flex: grow ? highlightFlex : 100,
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          curve: Curves.easeOut,
                          width: effectiveMarkerSize,
                          height: effectiveMarkerSize,
                          decoration: decoration,
                          alignment: .center,
                          padding: const EdgeInsets.all(2),
                          // FittedBox: on a real TV, the Expanded flex split
                          // can end up giving a row slightly less height than
                          // effectiveMarkerSize wants (rounding across ~27
                          // flexed rows) — without this, the glyph overflows
                          // its box and reads as clipped/wrong letters
                          // (reported live: E looked like F, L looked like I,
                          // B/Q looked like R — all consistent with the
                          // bottom of the glyph being cut off). Scaling down
                          // to fit is the safe guarantee regardless of exact
                          // per-row pixel math (#29 follow-up).
                          child: FittedBox(fit: BoxFit.scaleDown, child: markerChild),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
