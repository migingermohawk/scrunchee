import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../focus/focus_ring.dart';
import '../focus/focus_theme.dart';
import '../focus/input_mode_tracker.dart';
import '../services/device_performance.dart';

/// The one setting a page was opened for (UI-18: Settings search goes to the setting). A page opened
/// through [SettingsTargetHost] scrolls to the row titled [title], rings it and, with a remote or
/// keyboard, focuses it. Without it nothing changes.
class SettingsTarget extends InheritedWidget {
  final String title;

  /// The search for the row has ended, whether or not it was found.
  final bool done;
  final SettingsTargetHostState _host;

  const SettingsTarget._({required this.title, required this.done, required this._host, required super.child});

  /// The row titled [title] was found.
  bool get matched => _host._match != null;

  /// Gives focus to the found row. False when there is none on screen to take it.
  bool focusRow() => _host._match?._focus() ?? false;

  /// How far past the screen a page opened for a setting builds its rows: far enough for every row
  /// of a settings page, so the wanted one is there on the first frame and nothing has to be
  /// scrolled through to find it.
  static const ScrollCacheExtent buildAll = ScrollCacheExtent.pixels(100000);

  static SettingsTarget? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SettingsTarget>();

  @override
  bool updateShouldNotify(SettingsTarget oldWidget) => done != oldWidget.done || title != oldWidget.title;
}

/// Wraps a settings page that was opened for one of its rows, and finds that row.
class SettingsTargetHost extends StatefulWidget {
  final String title;
  final Widget child;

  const SettingsTargetHost({super.key, required this.title, required this.child});

  /// [builder]'s page, opened for the row titled [title].
  static WidgetBuilder wrap(String title, WidgetBuilder builder) =>
      (_) => SettingsTargetHost(
        title: title,
        child: Builder(builder: builder),
      );

  @override
  State<SettingsTargetHost> createState() => SettingsTargetHostState();
}

class SettingsTargetHostState extends State<SettingsTargetHost> {
  final _rows = <_TargetRowState>[];
  _TargetRowState? _match;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    // Every row is built by the first frame ([SettingsTarget.buildAll]).
    WidgetsBinding.instance.addPostFrameCallback(_look);
  }

  /// A row the page does not show (its switch is off) is simply not found: the page stays at the top.
  void _look(Duration _) {
    if (!mounted) return;
    _finish(_rows.where((row) => row._shows(widget.title)).firstOrNull);
  }

  void _finish(_TargetRowState? row) {
    setState(() {
      _match = row;
      _done = true;
    });
    row?._reveal();
  }

  @override
  Widget build(BuildContext context) =>
      SettingsTarget._(title: widget.title, done: _done, host: this, child: widget.child);
}

/// Marks one settings row so a [SettingsTarget] can find it. `SettingsGroup` puts one around every
/// row; without a target it is just [child].
class SettingsTargetMarker extends StatelessWidget {
  final BorderRadius borderRadius;
  final Widget child;

  const SettingsTargetMarker({super.key, required this.borderRadius, required this.child});

  @override
  Widget build(BuildContext context) {
    final target = SettingsTarget.maybeOf(context);
    if (target == null) return child;
    return _TargetRow(host: target._host, borderRadius: borderRadius, child: child);
  }
}

class _TargetRow extends StatefulWidget {
  final SettingsTargetHostState host;
  final BorderRadius borderRadius;
  final Widget child;

  const _TargetRow({required this.host, required this.borderRadius, required this.child});

  @override
  State<_TargetRow> createState() => _TargetRowState();
}

class _TargetRowState extends State<_TargetRow> with SingleTickerProviderStateMixin {
  static const _pulseDuration = Duration(milliseconds: 1500);

  /// Where the row is put: about a third of the way down, which also clears the pinned header.
  static const _alignment = 0.33;

  final _node = FocusNode(debugLabel: 'SettingsTargetRow');

  /// Set only for a row with nothing focusable in it (a disabled one), so it can hold focus itself.
  bool _takesFocus = false;
  // Kept at its full length with system animations off, where the ring is still but must be seen.
  late final _pulse = AnimationController(
    vsync: this,
    duration: _pulseDuration,
    animationBehavior: AnimationBehavior.preserve,
  );

  bool get _still => DevicePerformance.isReduced || MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    widget.host._rows.add(this);
  }

  @override
  void dispose() {
    widget.host._rows.remove(this);
    if (widget.host._match == this) widget.host._match = null;
    _node.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// Whether any text in this row is exactly [title].
  bool _shows(String title) {
    var found = false;
    void visit(Element element) {
      if (found) return;
      final widget = element.widget;
      if (widget is Text && widget.data == title) {
        found = true;
        return;
      }
      element.visitChildren(visit);
    }

    if (mounted) context.visitChildElements(visit);
    return found;
  }

  void _reveal() {
    Scrollable.ensureVisible(
      context,
      alignment: _alignment,
      duration: _still ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
    if (InputModeTracker.isKeyboardMode(context)) _focus();
    _pulse.forward(from: 0);
  }

  bool _focus() {
    if (!mounted) return false;
    final inRow = _node.traversalDescendants.where((n) => n.canRequestFocus).firstOrNull;
    if (inRow != null) {
      inRow.requestFocus();
    } else {
      setState(() => _takesFocus = true);
      _node
        ..canRequestFocus = true
        ..requestFocus();
    }
    return true;
  }

  /// The ring at this point of the pulse: two beats of a wider ring, fading at the end. With reduced
  /// motion it is a plain ring that disappears.
  Decoration _ring(Color color, bool still) {
    final t = _pulse.value;
    final running = t > 0 && t < 1;
    final beat = still ? 0.0 : (1 - math.cos(t * 4 * math.pi)) / 2;
    final fade = still ? 1.0 : ((1 - t) / 0.2).clamp(0.0, 1.0);
    final width = FocusTheme.focusBorderWidth * (1 + 1.4 * beat);
    return FocusRingDecoration(
      color: color,
      borderRadius: widget.borderRadius,
      visible: running ? fade : 0,
      width: width,
      // Inside the row's edge, like the focus ring of a settings row.
      gap: -(width + 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = FocusTheme.getFocusBorderColor(context);
    final still = _still;
    return Focus(
      focusNode: _node,
      canRequestFocus: _takesFocus,
      skipTraversal: !_takesFocus,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) =>
            DecoratedBox(position: DecorationPosition.foreground, decoration: _ring(color, still), child: child),
        child: widget.child,
      ),
    );
  }
}
