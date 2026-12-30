import 'dart:async';

import 'package:flutter/material.dart';

import '../services/settings_service.dart';
import '../utils/formatters.dart';
import '../utils/platform_detector.dart';
import 'settings_builder.dart';

/// BACKLOG-AA62: the time in the top-right corner of every screen on TV,
/// above whatever route is showing (the video player included). Settings →
/// Appearance → Navigation, or the jf-scrunchee plugin, turn it on or off and
/// pick 12 or 24 hours; on and 24-hour by default. Never takes focus or taps.
class TvClockOverlay extends StatelessWidget {
  final Widget child;

  /// Whether the video player's controls are showing: null while no player is
  /// open, otherwise the controls' own visibility. The clock follows it, so
  /// it fades with the controls instead of sitting on the picture.
  static final ValueNotifier<bool?> playerControlsVisible = ValueNotifier<bool?>(null);

  /// Overrides TV detection, for tests.
  final bool? showOverride;

  const TvClockOverlay({super.key, required this.child, this.showOverride});

  /// How many [TvClock]s in a top bar are on screen. While any is, this corner clock steps aside,
  /// so the time shows once, in the bar.
  static final ValueNotifier<int> inlineClocksShowing = ValueNotifier<int>(0);

  @override
  Widget build(BuildContext context) {
    if (!(showOverride ?? PlatformDetector.isTV())) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned(
          top: 0,
          right: 0,
          child: SafeArea(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ValueListenableBuilder<bool?>(
                  valueListenable: playerControlsVisible,
                  builder: (context, controlsVisible, child) => AnimatedOpacity(
                    opacity: controlsVisible == false ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: child,
                  ),
                  child: ValueListenableBuilder<int>(
                    valueListenable: inlineClocksShowing,
                    builder: (context, inline, _) => inline > 0 ? const SizedBox.shrink() : const _ClockSetting(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The clock as the last item of a screen's top bar on TV (Feature 75, TV feedback 2026-11-07:
/// the corner clock sat over the bar instead of being part of it, so the buttons slid under it when
/// the sidebar opened). Nothing on other devices. While one is on screen, [TvClockOverlay]'s
/// corner clock is hidden; covered pages and other tabs don't count (their ticker mode is off).
class TvClock extends StatefulWidget {
  /// Space after the time, to the screen edge.
  final double rightPadding;

  /// Overrides TV detection, for tests.
  final bool? showOverride;

  const TvClock({super.key, this.rightPadding = 24, this.showOverride});

  @override
  State<TvClock> createState() => _TvClockState();
}

class _TvClockState extends State<TvClock> {
  bool _counted = false;

  void _setCounted(bool counted) {
    if (counted == _counted) return;
    _counted = counted;
    TvClockOverlay.inlineClocksShowing.value += counted ? 1 : -1;
  }

  @override
  void dispose() {
    // After this frame: the notifier's listeners may be building right now.
    if (_counted) {
      _counted = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => TvClockOverlay.inlineClocksShowing.value -= 1);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTv = widget.showOverride ?? PlatformDetector.isTV();
    final showing = isTv && TickerMode.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _setCounted(showing);
    });
    if (!isTv) return const SizedBox.shrink();
    return _ClockSetting(rightPadding: widget.rightPadding);
  }
}

/// The clock text while the clock setting is on, in the chosen 12 or 24 hours.
class _ClockSetting extends StatelessWidget {
  final double rightPadding;

  const _ClockSetting({this.rightPadding = 24});

  @override
  Widget build(BuildContext context) {
    return SettingValueBuilder<bool>(
      pref: SettingsService.clockEnabled,
      builder: (context, enabled, _) => enabled
          ? SettingValueBuilder<bool>(
              pref: SettingsService.clockUse24Hour,
              builder: (context, use24Hour, _) => _ClockText(use24Hour: use24Hour, rightPadding: rightPadding),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _ClockText extends StatefulWidget {
  final bool use24Hour;
  final double rightPadding;

  const _ClockText({required this.use24Hour, required this.rightPadding});

  @override
  State<_ClockText> createState() => _ClockTextState();
}

class _ClockTextState extends State<_ClockText> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _scheduleTick();
  }

  /// Ticks on the minute, so the clock never shows a stale minute for long.
  void _scheduleTick() {
    final now = DateTime.now();
    final untilNextMinute = Duration(seconds: 60 - now.second, milliseconds: -now.millisecond);
    _timer = Timer(untilNextMinute, () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Feature 75 round 4 (TV feedback, 2026-11-05: the clock "is not in a line with the pills or
    // other icons at the top"): centred on the same line as a standard top bar (kToolbarHeight),
    // which is where the tab pills and top-bar buttons sit.
    return Container(
      height: kToolbarHeight,
      alignment: Alignment.center,
      padding: EdgeInsets.fromLTRB(16, 0, widget.rightPadding, 0),
      child: Text(
        formatClockTime(_now, is24Hour: widget.use24Hour),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
          shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
        ),
      ),
    );
  }
}
