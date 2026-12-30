import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/dpad_navigator.dart';
import '../focus/focusable_tile_mixin.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/key_event_utils.dart';
import '../theme/mono_tokens.dart';
import '../utils/focus_utils.dart';
import 'app_icon.dart';
import 'clickable_cursor.dart';
import 'overlay_sheet.dart';

typedef AppMenuEntryBuilder<T> = List<AppMenuEntry<T>> Function(BuildContext context);

abstract class AppMenuEntry<T> {
  const AppMenuEntry();
}

class AppMenuItem<T> extends AppMenuEntry<T> {
  final T value;
  final String? label;
  final Widget? child;
  final String? subtitle;
  final Widget? subtitleWidget;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final bool enabled;
  final bool selected;
  final bool destructive;
  final Color? foregroundColor;
  final Color? stateLayerColor;
  final String? semanticLabel;

  const AppMenuItem({
    required this.value,
    this.label,
    this.child,
    this.subtitle,
    this.subtitleWidget,
    this.icon,
    this.leading,
    this.trailing,
    this.enabled = true,
    this.selected = false,
    this.destructive = false,
    this.foregroundColor,
    this.stateLayerColor,
    this.semanticLabel,
  }) : assert(label != null || child != null, 'AppMenuItem requires either label or child'),
       assert(subtitle == null || subtitleWidget == null, 'Provide subtitle or subtitleWidget, not both'),
       assert(icon == null || leading == null, 'Provide icon or leading, not both');
}

class AppMenuDivider<T> extends AppMenuEntry<T> {
  const AppMenuDivider();
}

class AppMenuHeader<T> extends AppMenuEntry<T> {
  final String? label;
  final Widget? child;

  const AppMenuHeader({this.label, this.child})
    : assert(label != null || child != null, 'AppMenuHeader requires either label or child');
}

/// Shows [entries] as a pick-one menu — BACKLOG-AA40: the app's one popup
/// style, a bottom sheet on mobile and a centred panel on TV and desktop
/// (it used to be a small popup anchored where it was opened). [title] is
/// shown above the entries.
Future<T?> showAppMenu<T>(
  BuildContext context, {
  required List<AppMenuEntry<T>> entries,
  String? title,
  bool focusFirstItem = false,
}) {
  return OverlaySheetController.showAdaptive<T>(
    context,
    showDragHandle: true,
    builder: (context) => AppMenuSheet<T>(title: title, entries: entries, focusFirstItem: focusFirstItem),
  );
}

class AppMenuButton<T> extends StatefulWidget {
  final Widget? icon;
  final Widget? child;
  final String? tooltip;
  final bool enabled;
  final AppMenuEntryBuilder<T> entriesBuilder;
  final ValueChanged<T>? onSelected;
  final EdgeInsetsGeometry? childPadding;

  /// Optional title shown above the entries.
  final String? sheetTitle;

  const AppMenuButton({
    super.key,
    this.icon,
    this.child,
    this.tooltip,
    this.enabled = true,
    required this.entriesBuilder,
    this.onSelected,
    this.childPadding,
    this.sheetTitle,
  }) : assert(icon != null || child != null, 'AppMenuButton requires icon or child');

  @override
  State<AppMenuButton<T>> createState() => AppMenuButtonState<T>();
}

class AppMenuButtonState<T> extends State<AppMenuButton<T>> {
  Future<T?> showButtonMenu({bool focusFirstItem = true}) async {
    if (!widget.enabled) return null;

    final entries = widget.entriesBuilder(context);
    final selected = await showAppMenu<T>(
      context,
      entries: entries,
      title: widget.sheetTitle,
      focusFirstItem: focusFirstItem,
    );
    if (!mounted || selected == null) return selected;
    widget.onSelected?.call(selected);
    return selected;
  }

  Future<void> _handlePressed() async {
    await showButtonMenu(focusFirstItem: InputModeTracker.isKeyboardMode(context));
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    if (child != null) {
      final content = Padding(padding: widget.childPadding ?? EdgeInsets.zero, child: child);
      final button = ClickableCursor(
        enabled: widget.enabled,
        child: InkWell(
          onTap: widget.enabled ? _handlePressed : null,
          borderRadius: BorderRadius.circular(tokens(context).radiusSm),
          child: content,
        ),
      );
      final tooltip = widget.tooltip;
      return tooltip == null ? button : Tooltip(message: tooltip, child: button);
    }

    return IconButton(icon: widget.icon!, tooltip: widget.tooltip, onPressed: widget.enabled ? _handlePressed : null);
  }
}

class AppMenuSheet<T> extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final List<AppMenuEntry<T>> entries;
  final bool focusFirstItem;
  final ValueChanged<T>? onSelected;
  final bool closeOnSelected;

  const AppMenuSheet({
    super.key,
    this.title,
    this.titleWidget,
    required this.entries,
    this.focusFirstItem = false,
    this.onSelected,
    this.closeOnSelected = true,
  }) : assert(title == null || titleWidget == null, 'Provide title or titleWidget, not both');

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (titleWidget != null || title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child:
                titleWidget ??
                Text(
                  title!,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          ),
        Flexible(
          child: SingleChildScrollView(
            child: AppMenuList<T>(
              entries: entries,
              focusFirstItem: focusFirstItem,
              onSelected: (value) {
                if (closeOnSelected) OverlaySheetController.closeAdaptive(context, value);
                onSelected?.call(value);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class AppMenuList<T> extends StatefulWidget {
  final List<AppMenuEntry<T>> entries;
  final bool focusFirstItem;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry padding;

  const AppMenuList({
    super.key,
    required this.entries,
    required this.onSelected,
    this.focusFirstItem = false,
    this.padding = const EdgeInsets.symmetric(vertical: 5),
  });

  @override
  State<AppMenuList<T>> createState() => _AppMenuListState<T>();
}

class _AppMenuListState<T> extends State<AppMenuList<T>> {
  late final FocusNode _initialFocusNode;

  @override
  void initState() {
    super.initState();
    _initialFocusNode = FocusNode(debugLabel: 'AppMenuInitialFocus');
    if (widget.focusFirstItem) {
      FocusUtils.requestFocusAfterBuild(this, _initialFocusNode);
    }
  }

  @override
  void dispose() {
    _initialFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var initialFocusAssigned = false;
    return Padding(
      padding: widget.padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in widget.entries)
            switch (entry) {
              AppMenuItem<T>() => _buildItem(
                entry,
                initialFocusAssigned: () {
                  if (initialFocusAssigned || !entry.enabled) return false;
                  initialFocusAssigned = true;
                  return widget.focusFirstItem;
                }(),
              ),
              AppMenuDivider<T>() => const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Divider()),
              AppMenuHeader<T>() => _AppMenuHeaderTile(entry: entry),
              _ => const SizedBox.shrink(),
            },
        ],
      ),
    );
  }

  Widget _buildItem(AppMenuItem<T> item, {required bool initialFocusAssigned}) {
    return AppMenuItemTile<T>(
      item: item,
      focusNode: initialFocusAssigned ? _initialFocusNode : null,
      onPressed: item.enabled ? () => widget.onSelected(item.value) : null,
    );
  }
}

class AppMenuItemTile<T> extends StatefulWidget {
  final AppMenuItem<T> item;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  const AppMenuItemTile({super.key, required this.item, this.onPressed, this.focusNode});

  @override
  State<AppMenuItemTile<T>> createState() => _AppMenuItemTileState<T>();
}

class _AppMenuItemTileState<T> extends State<AppMenuItemTile<T>> with FocusableTileStateMixin<AppMenuItemTile<T>> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  FocusNode? get widgetFocusNode => widget.focusNode;

  @override
  void initState() {
    super.initState();
    initFocusNode();
    effectiveFocusNode.addListener(_updateFocusedState);
  }

  @override
  void didUpdateWidget(AppMenuItemTile<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      effectiveFocusNode.removeListener(_updateFocusedState);
      updateFocusNode(oldWidget.focusNode);
      effectiveFocusNode.addListener(_updateFocusedState);
      _isFocused = effectiveFocusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    effectiveFocusNode.removeListener(_updateFocusedState);
    disposeFocusNode();
    super.dispose();
  }

  void _updateFocusedState() {
    final focused = effectiveFocusNode.hasFocus;
    if (_isFocused != focused) setState(() => _isFocused = focused);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final enabled = item.enabled && widget.onPressed != null;
    final active = enabled && (_isFocused || _isHovered);
    final foreground = _foregroundColor(context, active: active);
    final subtitleColor = foreground.withValues(alpha: active && item.stateLayerColor != null ? 0.86 : 0.68);
    final background = _backgroundColor(context, active: active);

    final leading = item.leading ?? (item.icon != null ? AppIcon(item.icon!, fill: 1, size: 20) : null);
    final trailing = item.trailing ?? (item.selected ? AppIcon(Symbols.check_rounded, size: 18) : null);
    final subtitle = item.subtitleWidget ?? (item.subtitle != null ? Text(item.subtitle!) : null);

    return Semantics(
      button: true,
      enabled: enabled,
      selected: item.selected,
      label: item.semanticLabel,
      child: Focus(
        focusNode: effectiveFocusNode,
        canRequestFocus: enabled,
        onKeyEvent: (node, event) {
          if (SelectKeyUpSuppressor.consumeIfSuppressed(event)) return KeyEventResult.handled;
          return dpadKeyHandler(onSelect: enabled ? widget.onPressed : null, trapHorizontalEdges: true)(node, event);
        },
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: enabled ? (_) => setState(() => _isHovered = true) : null,
          onExit: enabled ? (_) => setState(() => _isHovered = false) : null,
          child: ClickableCursor(
            enabled: enabled,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? widget.onPressed : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                child: AnimatedContainer(
                  duration: tokens(context).fast,
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(tokens(context).radiusSm),
                  ),
                  constraints: BoxConstraints(minHeight: subtitle == null ? 40 : 52),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      if (leading != null) ...[
                        SizedBox(
                          width: 24,
                          child: IconTheme.merge(
                            data: IconThemeData(color: foreground),
                            child: leading,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DefaultTextStyle.merge(
                              style: textTheme.bodyMedium?.copyWith(
                                color: enabled ? foreground : colorScheme.onSurface.withValues(alpha: 0.38),
                                fontWeight: item.selected ? FontWeight.w600 : null,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              child: item.child ?? Text(item.label!),
                            ),
                            if (subtitle != null)
                              DefaultTextStyle.merge(
                                style: textTheme.labelSmall?.copyWith(
                                  color: enabled ? subtitleColor : colorScheme.onSurface.withValues(alpha: 0.38),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                child: subtitle,
                              ),
                          ],
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: 12),
                        IconTheme.merge(
                          data: IconThemeData(color: foreground),
                          child: trailing,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _foregroundColor(BuildContext context, {required bool active}) {
    final item = widget.item;
    final colorScheme = Theme.of(context).colorScheme;
    if (active && item.stateLayerColor != null) return colorScheme.onError;
    if (item.foregroundColor != null) return item.foregroundColor!;
    if (item.destructive) return _destructiveMenuForeground(context);
    if (item.selected) return colorScheme.primary;
    return colorScheme.onSurface;
  }

  Color _backgroundColor(BuildContext context, {required bool active}) {
    final item = widget.item;
    final colorScheme = Theme.of(context).colorScheme;
    if (active && item.stateLayerColor != null) return item.stateLayerColor!;
    if (active) return colorScheme.onSurface.withValues(alpha: 0.08);
    if (item.selected) return colorScheme.primary.withValues(alpha: 0.12);
    return Colors.transparent;
  }
}

class _AppMenuHeaderTile<T> extends StatelessWidget {
  final AppMenuHeader<T> entry;

  const _AppMenuHeaderTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: DefaultTextStyle.merge(
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: entry.child ?? Text(entry.label!),
      ),
    );
  }
}

Color _destructiveMenuForeground(BuildContext context) {
  return Theme.of(context).colorScheme.brightness == Brightness.dark
      ? const Color(0xFFFF453A)
      : const Color(0xFFFF3B30);
}
