import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../focus/dpad_navigator.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/key_event_utils.dart';
import '../services/device_performance.dart';
import '../theme/mono_tokens.dart';
import '../utils/platform_detector.dart';

/// BACKLOG-AA40: how a popup is presented on this device — one rule for
/// every popup in the app (user, 2026-10-17): a bottom sheet on a phone or
/// tablet, a centred panel on TV and desktop.
enum PopupPlacement { sheet, panel }

PopupPlacement get appPopupPlacement =>
    PlatformDetector.isTV() || PlatformDetector.isDesktopOS() ? PopupPlacement.panel : PopupPlacement.sheet;

/// The popup's own surface, shared by [showAppPopup] and `OverlaySheetHost`
/// so both look the same: the theme's surface, frosted under the Glass
/// depth style (BACKLOG-C15).
Widget buildPopupSurface(
  BuildContext context, {
  required BorderRadius borderRadius,
  required Widget child,
  Color? backgroundColor,
  Key? key,
}) {
  final surfaceColor = backgroundColor ?? Theme.of(context).colorScheme.surface;
  // Nullable lookup — a host without monoTheme() (tests) mustn't crash. No frost on the reduced
  // effects tier (a 2 GB TV box), like the focus glow: the blur behind a popup makes menus
  // stutter there (SP-12). Visual effects set to Full brings it back.
  final frosted =
      backgroundColor == null &&
      !DevicePerformance.isReduced &&
      (Theme.of(context).extension<MonoTokens>()?.frostedGlass ?? false);
  final material = Material(
    key: key,
    color: frosted ? surfaceColor.withValues(alpha: 0.72) : surfaceColor,
    borderRadius: borderRadius,
    clipBehavior: Clip.antiAlias,
    child: child,
  );
  if (!frosted) return material;
  return ClipRRect(
    borderRadius: borderRadius,
    child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20), child: material),
  );
}

/// The corner radius of a popup surface for [placement].
BorderRadius popupBorderRadius(PopupPlacement placement) => placement == PopupPlacement.sheet
    ? const BorderRadius.vertical(top: Radius.circular(16))
    : const BorderRadius.all(Radius.circular(16));

/// Shows [builder] as a popup — the one way the app opens a popup
/// (BACKLOG-AA40). A bottom sheet on mobile, a centred panel on TV and
/// desktop ([appPopupPlacement]). The popup is a route on the nearest
/// navigator, so `Navigator.pop(context, result)` inside it closes it with
/// [result]; on the nearest navigator (not the root one, unless
/// [useRootNavigator]), so it goes when the profile session that opened it
/// is replaced.
///
/// The popup owns its focus: D-pad focus starts on [initialFocus] if given,
/// else the first focusable thing inside (an `autofocus` child wins over
/// both), stays inside while it's open, and Back closes it.
Future<T?> showAppPopup<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  FocusNode? initialFocus,
  double maxWidth = 560,
  bool useRootNavigator = false,
}) {
  final placement = appPopupPlacement;
  Widget body(BuildContext popupContext) => _PopupFocusScope(initialFocus: initialFocus, child: builder(popupContext));

  if (placement == PopupPlacement.sheet) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      isScrollControlled: true,
      isDismissible: barrierDismissible,
      enableDrag: barrierDismissible,
      // The sheet's own Material is see-through; buildPopupSurface draws the
      // surface, with the drag handle on it.
      backgroundColor: Colors.transparent,
      elevation: 0,
      constraints: BoxConstraints(maxWidth: 700, maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      builder: (popupContext) => PopScope(
        canPop: barrierDismissible,
        child: buildPopupSurface(
          popupContext,
          borderRadius: popupBorderRadius(placement),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _DragHandle(),
                Flexible(child: body(popupContext)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  return showDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: barrierDismissible,
    builder: (popupContext) => PopScope(
      canPop: barrierDismissible,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(popupContext).height * 0.85),
            child: buildPopupSurface(
              popupContext,
              borderRadius: popupBorderRadius(placement),
              child: body(popupContext),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The M3 drag handle (32x4, 12dp above, 4dp below), as OverlaySheetHost draws it.
class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 4,
    margin: const EdgeInsets.only(top: 12, bottom: 4),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
      borderRadius: const BorderRadius.all(Radius.circular(2)),
    ),
  );
}

/// The popup's own focus handling — see [showAppPopup].
class _PopupFocusScope extends StatefulWidget {
  final FocusNode? initialFocus;
  final Widget child;

  const _PopupFocusScope({required this.initialFocus, required this.child});

  @override
  State<_PopupFocusScope> createState() => _PopupFocusScopeState();
}

class _PopupFocusScopeState extends State<_PopupFocusScope> {
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'app_popup');

  @override
  void initState() {
    super.initState();
    // Two frames, as OverlaySheetHost does: the scope first (so Back is
    // caught straight away), then the first item once lists have laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scope.focusedChild == null) _scope.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final initial = widget.initialFocus;
        if (initial != null && initial.context != null) {
          initial.requestFocus();
        } else if (_scope.focusedChild == null || _scope.focusedChild == _scope) {
          final first = _scope.traversalDescendants.firstOrNull;
          if (first != null && InputModeTracker.isKeyboardMode(context)) first.requestFocus();
        }
        // The press that opened the popup mustn't also press the first
        // button in it — unless the key is still held (a long press).
        if (!HardwareKeyboard.instance.logicalKeysPressed.any((k) => k.isSelectKey)) {
          SelectKeyUpSuppressor.clearSuppression();
        }
      });
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (SelectKeyUpSuppressor.consumeIfSuppressed(event)) return KeyEventResult.handled;
    if (BackKeyUpSuppressor.consumeIfSuppressed(event)) return KeyEventResult.handled;
    if (event.logicalKey.isBackKey) return handleBackKeyAction(event, () => Navigator.maybePop(context));
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(node: _scope, onKeyEvent: _onKey, child: widget.child);
  }
}

/// A popup's body: a title, content and a row of actions — the same three
/// parts `AlertDialog` takes, laid out the same way whether the popup is a
/// sheet or a panel (BACKLOG-AA40). Use inside [showAppPopup].
class AppPopupContent extends StatelessWidget {
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? contentPadding;

  const AppPopupContent({super.key, this.title, this.content, this.actions, this.contentPadding});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSheet = appPopupPlacement == PopupPlacement.sheet;
    final title = this.title;
    final content = this.content;
    final actions = this.actions;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: EdgeInsets.fromLTRB(24, isSheet ? 4 : 24, 24, content == null ? 20 : 12),
            child: DefaultTextStyle.merge(
              style: theme.textTheme.titleLarge ?? const TextStyle(),
              child: Semantics(header: true, child: title),
            ),
          ),
        if (content != null)
          Flexible(
            child: Padding(
              padding: contentPadding ?? EdgeInsets.fromLTRB(24, title == null ? 24 : 0, 24, 16),
              child: DefaultTextStyle.merge(
                style: (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                child: content,
              ),
            ),
          ),
        if (actions != null && actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
          ),
      ],
    );
  }
}
