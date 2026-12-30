import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../utils/platform_detector.dart';
import 'key_event_utils.dart';

/// Desktop's stand-in for the system Back that Android TV and phones already have: an Escape
/// press that nothing on the page handled pops the top page (Notifications, a profile, a detail
/// page opened with the mouse). It also works when nothing has keyboard focus, which is normal
/// after using the mouse. Pages that handle Back themselves never reach this.
class DesktopEscapeBack extends StatefulWidget {
  const DesktopEscapeBack({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<DesktopEscapeBack> createState() => _DesktopEscapeBackState();
}

class _DesktopEscapeBackState extends State<DesktopEscapeBack> {
  bool get _enabled => PlatformDetector.isDesktopOS() && !PlatformDetector.isTV();

  @override
  void initState() {
    super.initState();
    if (_enabled) FocusManager.instance.addLateKeyEventHandler(_onKey);
  }

  @override
  void dispose() {
    if (_enabled) FocusManager.instance.removeLateKeyEventHandler(_onKey);
    super.dispose();
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    // The nearest navigator to whatever has focus (a nested one first), else the app's own.
    final focused = FocusManager.instance.primaryFocus?.context;
    final navigator = (focused == null ? null : Navigator.maybeOf(focused)) ?? widget.navigatorKey.currentState;
    if (navigator == null || !navigator.canPop()) return KeyEventResult.ignored;
    return handleBackKeyAction(event, () => navigator.maybePop());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
