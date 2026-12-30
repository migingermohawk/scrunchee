import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/dpad_navigator.dart';
import '../focus/focus_theme.dart';
import '../focus/focusable_wrapper.dart';
import '../focus/input_mode_tracker.dart';
import '../focus/key_event_utils.dart';
import '../i18n/strings.g.dart';
import '../media/library_tab_type.dart';
import '../services/settings_service.dart';
import '../utils/dialogs.dart';
import '../utils/platform_detector.dart';
import 'app_icon.dart';
import 'overlay_sheet.dart';
import 'app_popup.dart';

/// (masterPref, hiddenIdsPref) for every tab type — all five are
/// user-hideable as of the 2026-10-05 follow-up (`recommended`/`browse`
/// used to be permanently always-on). `_getVisibleTabs`
/// (libraries_screen.dart) falls back to showing Browse if every tab ends
/// up hidden, so this can never produce a totally blank library screen.
({BoolPref masterPref, StringListPref hiddenIdsPref}) _togglePrefsFor(LibraryTabType type) => switch (type) {
  LibraryTabType.recommended => (
    masterPref: SettingsService.showRecommendedTab,
    hiddenIdsPref: SettingsService.hiddenRecommendedTabLibraryIds,
  ),
  LibraryTabType.browse => (
    masterPref: SettingsService.showBrowseTab,
    hiddenIdsPref: SettingsService.hiddenBrowseTabLibraryIds,
  ),
  LibraryTabType.genres => (
    masterPref: SettingsService.showGenreTab,
    hiddenIdsPref: SettingsService.hiddenGenreTabLibraryIds,
  ),
  LibraryTabType.collections => (
    masterPref: SettingsService.showCollectionsTab,
    hiddenIdsPref: SettingsService.hiddenCollectionsTabLibraryIds,
  ),
  LibraryTabType.playlists => (
    masterPref: SettingsService.showPlaylistsTab,
    hiddenIdsPref: SettingsService.hiddenPlaylistsTabLibraryIds,
  ),
  LibraryTabType.watched => (
    masterPref: SettingsService.showWatchedTab,
    hiddenIdsPref: SettingsService.hiddenWatchedTabLibraryIds,
  ),
};

String _labelFor(LibraryTabType type) => switch (type) {
  LibraryTabType.recommended => t.libraries.tabs.recommended,
  LibraryTabType.browse => t.libraries.tabs.browse,
  LibraryTabType.genres => t.libraries.tabs.genres,
  LibraryTabType.collections => t.libraries.tabs.collections,
  LibraryTabType.playlists => t.libraries.tabs.playlists,
  LibraryTabType.watched => t.libraries.tabs.watched,
};

IconData _iconFor(LibraryTabType type) => switch (type) {
  LibraryTabType.recommended => Symbols.recommend_rounded,
  LibraryTabType.browse => Symbols.grid_view_rounded,
  LibraryTabType.genres => Symbols.sell_rounded,
  LibraryTabType.collections => Symbols.collections_rounded,
  LibraryTabType.playlists => Symbols.playlist_play_rounded,
  LibraryTabType.watched => Symbols.visibility_rounded,
};

/// Shows the library-tab order + visibility sheet (dialog on TV, overlay
/// sheet otherwise) — BACKLOG-V1's reorder follow-up. The first tab in the
/// resolved order is what a library opens to by default.
///
/// Two modes, both reached from `showLibraryManagementSheet`
/// (`library_management_sheet.dart`) per explicit request that these
/// settings live inside Manage Libraries:
/// - [libraryGlobalKey] null: edits the **global default order** and the
///   master on/off switches, reached from that sheet's header tune icon.
/// - [libraryGlobalKey] set: edits **that one library's override** (starts
///   from the resolved global order until first reordered or toggled) plus
///   its per-library visibility overrides, reached from that library's own
///   options menu. [libraryTitle] is required in this mode.
Future<void> showLibraryTabOrderSheet(BuildContext context, {String? libraryGlobalKey, String? libraryTitle}) {
  assert(libraryGlobalKey == null || libraryTitle != null);
  Widget buildSheet({required bool isDialog}) =>
      _LibraryTabOrderSheet(isDialog: isDialog, libraryGlobalKey: libraryGlobalKey, libraryTitle: libraryTitle);

  // BACKLOG-AA40: a centred panel on TV and desktop, a sheet on mobile.
  if (appPopupPlacement == PopupPlacement.panel) {
    return showAppPopup<void>(context: context, builder: (context) => buildSheet(isDialog: true));
  }
  // showAdaptive rather than of(context).show: reached from Settings on
  // mobile (a pushed route outside the OverlaySheetHost subtree), matching
  // showLibraryManagementSheet's own reasoning.
  return OverlaySheetController.showAdaptive<void>(
    context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => buildSheet(isDialog: false),
  );
}

class _LibraryTabOrderSheet extends StatefulWidget {
  final bool isDialog;
  final String? libraryGlobalKey;
  final String? libraryTitle;

  const _LibraryTabOrderSheet({required this.isDialog, this.libraryGlobalKey, this.libraryTitle});

  @override
  State<_LibraryTabOrderSheet> createState() => _LibraryTabOrderSheetState();
}

class _LibraryTabOrderSheetState extends State<_LibraryTabOrderSheet> {
  late List<LibraryTabType> _order;

  int _focusedIndex = 0;
  int _focusedColumn = 0; // 0 = row (drag), 1 = switch (only for toggleable rows)
  int? _movingIndex;
  int? _originalIndex;
  List<LibraryTabType>? _originalOrder;
  final FocusNode _listFocusNode = FocusNode();
  bool _backKeyDownSeen = false;

  // Header action buttons — same fix as library_management_sheet.dart's
  // Manage Libraries sheet: real Focus nodes via FocusableWrapper, reached
  // by pressing UP from the first list row, since plain IconButtons here
  // had no D-pad path to them (found on Android TV).
  final FocusNode _resetButtonFocusNode = FocusNode();
  final FocusNode _closeButtonFocusNode = FocusNode();

  FocusNode get _firstHeaderFocusNode => _hasOverride ? _resetButtonFocusNode : _closeButtonFocusNode;

  bool get _isPerLibrary => widget.libraryGlobalKey != null;

  StringListPref get _orderPref => _isPerLibrary
      ? SettingsService.libraryTabOrderOverridePref(widget.libraryGlobalKey!)
      : SettingsService.libraryTabOrder;

  @override
  void initState() {
    super.initState();
    _listFocusNode.addListener(_onListFocusChanged);
    final settings = SettingsService.instance;
    final override = _isPerLibrary ? settings.read(_orderPref) : const <String>[];
    final stored = override.isNotEmpty ? override : settings.read(SettingsService.libraryTabOrder);
    _order = resolveTabOrderList(stored);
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

  bool get _hasOverride => _isPerLibrary && SettingsService.instance.read(_orderPref).isNotEmpty;

  void _persistOrder() {
    unawaited(SettingsService.instance.write(_orderPref, _order.map((t) => t.name).toList()));
  }

  void _resetToGlobal() {
    setState(() {
      unawaited(SettingsService.instance.write(_orderPref, const []));
      _order = resolveTabOrderList(SettingsService.instance.read(SettingsService.libraryTabOrder));
    });
  }

  /// Whether [type]'s tab is currently shown, for the switch at [index].
  /// Global mode: the master switch itself. Per-library mode: master AND
  /// not individually excluded — greyed out (can't toggle on) when the
  /// master itself is off, since an override can only turn a library off,
  /// never on, when the concept is off everywhere.
  bool _isOn(LibraryTabType type) {
    final toggle = _togglePrefsFor(type);
    final settings = SettingsService.instance;
    if (!settings.read(toggle.masterPref)) return false;
    if (!_isPerLibrary) return true;
    return !settings.read(toggle.hiddenIdsPref).contains(widget.libraryGlobalKey);
  }

  /// Every tab type has a checkbox now (2026-10-05 follow-up) — kept as its
  /// own function since call sites still read as "does this row have a
  /// checkbox," not "is `true`."
  bool _isToggleable(LibraryTabType type) => true;

  bool _isSwitchEnabled(LibraryTabType type) {
    final toggle = _togglePrefsFor(type);
    if (!_isPerLibrary) return true;
    return SettingsService.instance.read(toggle.masterPref);
  }

  void _toggle(LibraryTabType type) {
    final toggle = _togglePrefsFor(type);
    final settings = SettingsService.instance;
    if (!_isPerLibrary) {
      unawaited(settings.write(toggle.masterPref, !settings.read(toggle.masterPref)));
      setState(() {});
      return;
    }
    if (!settings.read(toggle.masterPref)) return; // disabled — see _isSwitchEnabled
    final key = widget.libraryGlobalKey!;
    final hidden = settings.read(toggle.hiddenIdsPref).toList();
    if (hidden.contains(key)) {
      hidden.remove(key);
    } else {
      hidden.add(key);
    }
    unawaited(settings.write(toggle.hiddenIdsPref, hidden));
    setState(() {});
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
          setState(() {
            _focusedIndex--;
            _focusedColumn = 0;
          });
        } else {
          _firstHeaderFocusNode.requestFocus();
        }
        return KeyEventResult.handled;
      }
      if (key.isDownKey && _focusedIndex < _order.length - 1) {
        setState(() {
          _focusedIndex++;
          _focusedColumn = 0;
        });
        return KeyEventResult.handled;
      }
      final canFocusSwitch = _isToggleable(_order[_focusedIndex]);
      if (key.isRightKey && canFocusSwitch && _focusedColumn == 0) {
        setState(() => _focusedColumn = 1);
        return KeyEventResult.handled;
      }
      if (key.isLeftKey && _focusedColumn == 1) {
        setState(() => _focusedColumn = 0);
        return KeyEventResult.handled;
      }
      if (key.isSelectKey) {
        if (_focusedColumn == 0) {
          setState(() {
            _movingIndex = _focusedIndex;
            _originalIndex = _focusedIndex;
            _originalOrder = List.from(_order);
          });
        } else if (_focusedColumn == 1 && canFocusSwitch && _isSwitchEnabled(_order[_focusedIndex])) {
          _toggle(_order[_focusedIndex]);
        }
        return KeyEventResult.handled;
      }
    }

    if (key.isDpadDirection) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  /// Header action buttons as real D-pad-focusable widgets — see the
  /// matching fix/comment in library_management_sheet.dart. The reset
  /// button only exists when [_hasOverride], so [_firstHeaderFocusNode]
  /// (used by the list's UP-at-top escape) tracks whichever is actually
  /// first at the time.
  List<Widget> _buildHeaderActions(BuildContext context, {required VoidCallback onClose}) {
    return [
      if (_hasOverride)
        FocusableWrapper(
          focusNode: _resetButtonFocusNode,
          onSelect: _resetToGlobal,
          onNavigateDown: () => _listFocusNode.requestFocus(),
          onNavigateRight: () => _closeButtonFocusNode.requestFocus(),
          useFocusGlow: true,
          borderRadius: 20,
          child: IconButton(
            icon: const AppIcon(Symbols.restart_alt_rounded, fill: 1),
            tooltip: t.libraries.resetToGlobalOrder,
            onPressed: _resetToGlobal,
          ),
        ),
      FocusableWrapper(
        focusNode: _closeButtonFocusNode,
        onSelect: onClose,
        onNavigateDown: () => _listFocusNode.requestFocus(),
        onNavigateLeft: _hasOverride ? () => _resetButtonFocusNode.requestFocus() : null,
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
    final title = widget.isPerLibraryTitle;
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
                    Expanded(child: Text(title, overflow: TextOverflow.ellipsis)),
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
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.95,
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
                      title,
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
        final type = _order[index];
        final isFocused = isKeyboardMode && _listFocusNode.hasFocus && index == _focusedIndex;
        final isMoving = index == _movingIndex;
        return _buildTile(type, index, isFocused: isFocused, isMoving: isMoving);
      },
    );
  }

  Widget _buildTile(LibraryTabType type, int index, {required bool isFocused, required bool isMoving}) {
    final colorScheme = Theme.of(context).colorScheme;
    final toggleable = _isToggleable(type);

    // A row being moved keeps its fill; the focused row (column 0) gets the shared accent ring,
    // drawn just inside the row since rows touch (was a fill too faint to see on TV, AB14).
    final tileColor = isMoving ? colorScheme.primaryContainer : null;

    final isSwitchFocused = isFocused && _focusedColumn == 1;
    final switchEnabled = toggleable && _isSwitchEnabled(type);

    return Opacity(
      key: ValueKey(type),
      opacity: toggleable && !_isOn(type) ? 0.5 : 1.0,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: FocusTheme.focusDecoration(
          context,
          isFocused: isFocused && _focusedColumn == 0,
          borderStrokeAlign: BorderSide.strokeAlignInside,
        ),
        child: ListTile(
          tileColor: tileColor,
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
              AppIcon(_iconFor(type), fill: 1),
            ],
          ),
          title: Text(_labelFor(type)),
          subtitle: toggleable && _isPerLibrary && !SettingsService.instance.read(_togglePrefsFor(type).masterPref)
              ? Text(t.libraries.tabOffGlobally)
              : null,
          trailing: toggleable
              ? Container(
                  decoration: FocusTheme.focusBackgroundDecoration(
                    context,
                    isFocused: isSwitchFocused,
                    borderRadius: 20,
                  ),
                  child: Switch(value: _isOn(type), onChanged: switchEnabled ? (_) => _toggle(type) : null),
                )
              : null,
        ),
      ),
    );
  }
}

extension on _LibraryTabOrderSheet {
  String get isPerLibraryTitle =>
      libraryGlobalKey != null ? t.libraries.tabOrderForLibrary(title: libraryTitle!) : t.libraries.libraryTabSettings;
}
