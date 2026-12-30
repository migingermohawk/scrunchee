import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../focus/dpad_navigator.dart';
import '../focus/focus_theme.dart';
import '../focus/focusable_wrapper.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/key_event_utils.dart';
import '../i18n/strings.g.dart';
import '../navigation/navigation_tabs.dart';
import '../profiles/active_profile_provider.dart';
import '../services/scrunch_sync_service.dart';
import '../services/settings_service.dart';
import '../utils/dialogs.dart';
import '../utils/platform_detector.dart';
import 'app_icon.dart';
import 'overlay_sheet.dart';
import 'app_popup.dart';

NavigationTab _tabFor(NavigationTabId id) => allNavigationTabs.firstWhere((tab) => tab.id == id);

/// Shows the main-nav-tab reorder sheet (dialog on TV, overlay sheet
/// otherwise) — BACKLOG-C14. Reorders only [reorderableNavigationTabIds];
/// Home and Settings are fixed anchors and never appear in this list.
/// Modeled on `showLibraryTabOrderSheet` (`library_tab_order_sheet.dart`,
/// BACKLOG-V1) but simpler — a single global order, no per-tab visibility
/// switches (nav tab visibility is already server/platform-driven, not
/// user-toggleable) and no per-library-style override mode.
Future<void> showMainNavTabOrderSheet(BuildContext context) {
  Widget buildSheet({required bool isDialog}) => _MainNavTabOrderSheet(isDialog: isDialog);

  // BACKLOG-AA40: a centred panel on TV and desktop, a sheet on mobile.
  if (appPopupPlacement == PopupPlacement.panel) {
    return showAppPopup<void>(context: context, builder: (context) => buildSheet(isDialog: true));
  }
  return OverlaySheetController.showAdaptive<void>(
    context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => buildSheet(isDialog: false),
  );
}

class _MainNavTabOrderSheet extends StatefulWidget {
  final bool isDialog;

  const _MainNavTabOrderSheet({required this.isDialog});

  @override
  State<_MainNavTabOrderSheet> createState() => _MainNavTabOrderSheetState();
}

class _MainNavTabOrderSheetState extends State<_MainNavTabOrderSheet> {
  late List<NavigationTabId> _order;
  late final String? _profileId;

  // BACKLOG-G1 §3: per-profile once a Jellyfin account is active, so a
  // plugin-synced order (or a local override of one) doesn't leak between
  // profiles sharing one device — falls back to the old global pref
  // otherwise, same idiom used throughout runScrunchSync.
  StringListPref get _orderPref =>
      _profileId == null ? SettingsService.mainNavTabOrder : SettingsService.mainNavTabOrderForProfile(_profileId!);

  int _focusedIndex = 0;
  int? _movingIndex;
  int? _originalIndex;
  List<NavigationTabId>? _originalOrder;
  final FocusNode _listFocusNode = FocusNode();
  bool _backKeyDownSeen = false;

  // Header action buttons — same fix as library_tab_order_sheet.dart's own
  // sheet: real Focus nodes via FocusableWrapper, reached by pressing UP
  // from the first list row, since plain IconButtons here had no D-pad path
  // to them on Android TV.
  final FocusNode _resetButtonFocusNode = FocusNode();
  final FocusNode _closeButtonFocusNode = FocusNode();

  FocusNode get _firstHeaderFocusNode => _hasCustomOrder ? _resetButtonFocusNode : _closeButtonFocusNode;

  @override
  void initState() {
    super.initState();
    _listFocusNode.addListener(_onListFocusChanged);
    _profileId = context.read<ActiveProfileProvider>().activeId;
    _order = resolveMainNavTabOrder(SettingsService.instance.read(_orderPref));
  }

  // The focused row's ring shows only while the list itself has focus, not the header buttons.
  void _onListFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _listFocusNode.removeListener(_onListFocusChanged);
    _listFocusNode.dispose();
    _resetButtonFocusNode.dispose();
    _closeButtonFocusNode.dispose();
    super.dispose();
  }

  bool get _hasCustomOrder {
    final stored = SettingsService.instance.read(_orderPref);
    final defaultNames = reorderableNavigationTabIds.map((t) => t.name).toList();
    return !listEquals(resolveMainNavTabOrder(stored).map((t) => t.name).toList(), defaultNames);
  }

  void _persistOrder() {
    unawaited(SettingsService.instance.write(_orderPref, _order.map((t) => t.name).toList()));
  }

  // BACKLOG-G1 §3: resetting means "stop overriding," not "override with
  // the default value" — so this also clears the plugin override flag (if
  // a profile is active), letting a future sync apply the admin's own
  // default again rather than freezing this device on the app's built-in
  // declaration order forever.
  void _resetToDefault() {
    setState(() {
      unawaited(SettingsService.instance.write(_orderPref, const []));
      _order = resolveMainNavTabOrder(const []);
      final profileId = _profileId;
      if (profileId != null) {
        final overridesPref = SettingsService.scrunchFieldOverridesForProfile(profileId);
        final overrides = SettingsService.instance.read(overridesPref).toSet();
        if (overrides.remove(ScrunchManagedField.mainNavTabOrder)) {
          unawaited(SettingsService.instance.write(overridesPref, overrides.toList()));
        }
      }
    });
  }

  /// Back, wherever focus is in the panel (the list or the header buttons): leaves move mode
  /// first, else closes the panel. On TV and desktop the panel is a route above the screen's
  /// sheet host, and Back used to do nothing there, so the panel couldn't be left (AB14).
  KeyEventResult _handleBackKey(FocusNode _, KeyEvent event) {
    if (!event.logicalKey.isBackKey) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _backKeyDownSeen = true;
    } else if (event is KeyUpEvent && !_backKeyDownSeen) {
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) _backKeyDownSeen = false;

    return handleBackKeyAction(event, () {
      if (_movingIndex != null) {
        setState(() {
          if (_originalOrder != null) _order = List.from(_originalOrder!);
          _focusedIndex = _originalIndex ?? 0;
          _movingIndex = null;
          _originalIndex = null;
          _originalOrder = null;
        });
      } else {
        OverlaySheetController.popAdaptive(context);
      }
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    // Back goes up to [_handleBackKey], which also hears it from the header buttons.
    if (key.isBackKey) return KeyEventResult.ignored;

    if (!event.isActionable) return KeyEventResult.ignored;

    if (_movingIndex != null) {
      if (key.isUpKey && _movingIndex! > 0) {
        setState(() {
          final item = _order.removeAt(_movingIndex!);
          _order.insert(_movingIndex! - 1, item);
          _movingIndex = _movingIndex! - 1;
          _focusedIndex = _movingIndex!;
        });
        return KeyEventResult.handled;
      }
      if (key.isDownKey && _movingIndex! < _order.length - 1) {
        setState(() {
          final item = _order.removeAt(_movingIndex!);
          _order.insert(_movingIndex! + 1, item);
          _movingIndex = _movingIndex! + 1;
          _focusedIndex = _movingIndex!;
        });
        return KeyEventResult.handled;
      }
      if (key.isSelectKey) {
        _persistOrder();
        setState(() {
          _movingIndex = null;
          _originalIndex = null;
          _originalOrder = null;
        });
        return KeyEventResult.handled;
      }
    } else {
      if (key.isUpKey) {
        if (_focusedIndex > 0) {
          setState(() => _focusedIndex--);
        } else {
          _firstHeaderFocusNode.requestFocus();
        }
        return KeyEventResult.handled;
      }
      if (key.isDownKey && _focusedIndex < _order.length - 1) {
        setState(() => _focusedIndex++);
        return KeyEventResult.handled;
      }
      if (key.isSelectKey) {
        setState(() {
          _movingIndex = _focusedIndex;
          _originalIndex = _focusedIndex;
          _originalOrder = List.from(_order);
        });
        return KeyEventResult.handled;
      }
    }

    if (key.isDpadDirection) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  List<Widget> _buildHeaderActions(BuildContext context, {required VoidCallback onClose}) {
    return [
      if (_hasCustomOrder)
        FocusableWrapper(
          focusNode: _resetButtonFocusNode,
          onSelect: _resetToDefault,
          onNavigateDown: () => _listFocusNode.requestFocus(),
          onNavigateRight: () => _closeButtonFocusNode.requestFocus(),
          useFocusGlow: true,
          borderRadius: 20,
          child: IconButton(
            icon: const AppIcon(Symbols.restart_alt_rounded, fill: 1),
            tooltip: t.navigation.resetToDefaultOrder,
            onPressed: _resetToDefault,
          ),
        ),
      FocusableWrapper(
        focusNode: _closeButtonFocusNode,
        onSelect: onClose,
        onNavigateDown: () => _listFocusNode.requestFocus(),
        onNavigateLeft: _hasCustomOrder ? () => _resetButtonFocusNode.requestFocus() : null,
        useFocusGlow: true,
        borderRadius: 20,
        child: IconButton(icon: const AppIcon(Symbols.close_rounded, fill: 1), onPressed: onClose),
      ),
    ];
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _order.removeAt(oldIndex);
      _order.insert(newIndex, item);
    });
    _persistOrder();
  }

  @override
  Widget build(BuildContext context) {
    final content = Focus(
      focusNode: _listFocusNode,
      // Always, so Back (Escape) closes a panel opened with the mouse too; the ring only shows
      // in keyboard mode.
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: _buildList(),
    );

    if (widget.isDialog) {
      // BACKLOG-AA40: the shared popup panel (showAppPopup) is the frame.
      return SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: PopScope(
          canPop: false,
          // ignore: no-empty-block - required callback, blocks system back on Android TV
          onPopInvokedWithResult: (didPop, result) {},
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: _handleBackKey,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                title: Row(
                  children: [
                    const AppIcon(Symbols.reorder_rounded, fill: 1),
                    const SizedBox(width: 12),
                    Expanded(child: Text(t.navigation.tabOrderSheetTitle, overflow: TextOverflow.ellipsis)),
                  ],
                ),
                automaticallyImplyLeading: false,
                actions: _buildHeaderActions(context, onClose: () => Navigator.pop(context)),
              ),
              body: content,
            ),
          ),
        ),
      );
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        final column = Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
              ),
              child: Row(
                children: [
                  const AppIcon(Symbols.reorder_rounded, fill: 1),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t.navigation.tabOrderSheetTitle,
                      style: const TextStyle(fontSize: 20, fontWeight: .bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ..._buildHeaderActions(context, onClose: () => OverlaySheetController.popAdaptive(context)),
                ],
              ),
            ),
            Expanded(
              child: Focus(
                focusNode: _listFocusNode,
                autofocus: InputModeTracker.isKeyboardMode(context),
                onKeyEvent: _handleKeyEvent,
                child: _buildList(scrollController: scrollController),
              ),
            ),
          ],
        );
        return Focus(canRequestFocus: false, onKeyEvent: _handleBackKey, child: column);
      },
    );
  }

  Widget _buildList({ScrollController? scrollController}) {
    final isKeyboardMode = InputModeTracker.isKeyboardMode(context);
    return ReorderableListView.builder(
      scrollController: scrollController,
      onReorderItem: _reorder,
      itemCount: _order.length,
      padding: const EdgeInsets.symmetric(vertical: 8),
      buildDefaultDragHandles: false,
      itemBuilder: (context, index) {
        final id = _order[index];
        final isFocused = isKeyboardMode && _listFocusNode.hasFocus && index == _focusedIndex;
        final isMoving = index == _movingIndex;
        return _buildTile(id, index, isFocused: isFocused, isMoving: isMoving);
      },
    );
  }

  Widget _buildTile(NavigationTabId id, int index, {required bool isFocused, required bool isMoving}) {
    final colorScheme = Theme.of(context).colorScheme;
    final tab = _tabFor(id);

    // A row being moved keeps its fill; the focused row gets the shared accent ring, drawn just
    // inside the row since rows touch (was a fill too faint to see on TV, AB14).
    return DecoratedBox(
      key: ValueKey(id),
      position: DecorationPosition.foreground,
      decoration: FocusTheme.focusDecoration(
        context,
        isFocused: isFocused,
        borderStrokeAlign: BorderSide.strokeAlignInside,
      ),
      child: ListTile(
        tileColor: isMoving ? colorScheme.primaryContainer : null,
        leading: Row(
          mainAxisSize: .min,
          children: [
            ReorderableDragStartListener(
              index: index,
              child: AppIcon(
                isMoving ? Symbols.swap_vert_rounded : Symbols.drag_indicator_rounded,
                fill: 1,
                color: isMoving ? colorScheme.primary : IconTheme.of(context).color?.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(width: 8),
            AppIcon(tab.icon, fill: 1),
          ],
        ),
        title: Text(tab.getLabel()),
      ),
    );
  }
}
