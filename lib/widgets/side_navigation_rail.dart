import 'dart:async';
import '../media/ids.dart';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../focus/dpad_navigator.dart';
import '../focus/focus_memory_tracker.dart';
import '../media/media_library.dart';
import '../mixins/mounted_set_state_mixin.dart';
import '../navigation/navigation_tabs.dart';
import '../providers/hidden_libraries_provider.dart';
import '../providers/libraries_provider.dart';
import '../services/navigation_style.dart';
import '../services/downloads_availability.dart';
import '../services/settings_service.dart';
import '../utils/platform_detector.dart';
import '../utils/scroll_utils.dart';
import '../utils/library_grouping.dart';
import '../providers/multi_server_provider.dart';
import '../providers/scrob_profile_provider.dart';
import '../providers/seerr_provider.dart';
import '../services/fullscreen_state_manager.dart';
import '../theme/mono_tokens.dart';
import 'settings_builder.dart';
import '../widgets/backend_badge.dart';
import '../i18n/strings.g.dart';
import '../focus/hover_builder.dart';

enum _LibraryNavSection { visible, hidden }

sealed class _LibraryNavRow {
  final _LibraryNavSection section;

  const _LibraryNavRow({required this.section});
}

final class _LibraryServerHeaderRow extends _LibraryNavRow {
  final String serverId;
  final String serverName;

  const _LibraryServerHeaderRow({required super.section, required this.serverId, required this.serverName});
}

final class _LibraryItemRow extends _LibraryNavRow {
  final MediaLibrary library;
  final bool showServerName;

  const _LibraryItemRow({required super.section, required this.library, this.showServerName = false});
}

/// Reusable navigation rail item widget that handles focus, selection, and interaction
class NavigationRailItem extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final Widget label;
  final bool isSelected;
  final bool isFocused;
  final bool isCollapsed;
  final bool useSimpleLayout;
  final VoidCallback onTap;
  final FocusNode focusNode;
  final bool autofocus;
  final BorderRadius borderRadius;
  final double iconSize;
  final double horizontalPadding;

  /// Called when RIGHT arrow is pressed to navigate to content area.
  final VoidCallback? onNavigateRight;

  /// The remote/keyboard is somewhere in the sidebar. The current page then shows as a soft tint,
  /// so the one solid fill is where the remote is.
  final bool railHasFocus;

  const NavigationRailItem({
    super.key,
    required this.icon,
    this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.isFocused,
    this.isCollapsed = false,
    this.useSimpleLayout = false,
    required this.onTap,
    required this.focusNode,
    this.autofocus = false,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.iconSize = 22,
    this.horizontalPadding = 17,
    this.onNavigateRight,
    this.railHasFocus = false,
  });

  @override
  Widget build(BuildContext context) => HoverBuilder(builder: _build);

  Widget _build(BuildContext context, bool hovering) {
    final t = tokens(context);
    // Was suppressed whenever the sidebar itself had focus (i.e. whenever
    // the user was actively navigating it) — meaning the "you are here"
    // accent was invisible during the exact moment it mattered most.
    // Predates the focused+selected colour composition below, which already
    // renders both states cleanly without needing to hide either one
    // (#29 follow-up: "when I expand it out... there is no bold tint on the
    // current library").
    // Feature 75 round 4 (TV feedback, 2026-11-05: "I would prefer the same way the pills do it"):
    // where the remote is gets the solid accent fill, like a pill; the current page keeps the fill
    // while the remote is elsewhere and drops to a soft tint while it moves through the sidebar.
    final showSelectedBackground = isSelected && !railHasFocus;
    // A mouse over an item fills it like the remote or keyboard does, as on TV (Windows feedback,
    // 2026-11-08: it was Material's faint hover wash).
    final filled = isFocused || hovering || showSelectedBackground;
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    // Text on the accent fill takes the colour that reads on it.
    final shownLabel = filled && label is Text
        ? Text(
            (label as Text).data ?? '',
            style: ((label as Text).style ?? const TextStyle()).copyWith(color: onAccent),
            overflow: (label as Text).overflow,
            maxLines: (label as Text).maxLines,
          )
        : label;

    return Focus(
      focusNode: focusNode,
      autofocus: autofocus,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey.isSelectKey) {
          onTap();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowRight && onNavigateRight != null) {
          onNavigateRight!();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          hoverColor: Colors.transparent,
          borderRadius: borderRadius,
          child: Container(
            decoration: BoxDecoration(
              color: () {
                if (isCollapsed) return isSelected || isFocused || hovering ? t.accent : null;
                // Was: a plain neutral-grey wash for hover, only the
                // persistent "you are here" state got the theme accent —
                // reported as not reading as "the current accent colour" at
                // all when just hovering (#29 follow-up). All three states
                // now use the same accent colour, just as clearly distinct
                // *intensities* of it, so hover/selected/both read as one
                // coherent family instead of one neutral + one coloured.
                //
                // 0.14/0.28 -> 0.22/0.40 (2026-09-12): flagged as "too dim"
                // next to a poster's full-opacity border + glow — a flat
                // tint alone can't match that, but it needed to be
                // unmistakable on its own rather than needing the border
                // below to carry the whole signal.
                if (filled) return t.accent;
                if (isSelected) return t.accent.withValues(alpha: 0.22);
                return null;
              }(),
              borderRadius: borderRadius,
            ),
            clipBehavior: Clip.hardEdge,
            child: UnconstrainedBox(
              alignment: .centerLeft,
              constrainedAxis: Axis.vertical,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: SideNavigationRailState.expandedWidth - 24,
                child: Padding(
                  // BACKLOG-C11 (Feature 31): per-preset row density —
                  // Crimson denser/tighter, Frost more spacious/airier,
                  // everything else matches today's unchanged default (12).
                  padding: EdgeInsets.symmetric(vertical: t.navItemVerticalPadding, horizontal: horizontalPadding),
                  child: Row(
                    children: [
                      AppIcon(
                        isSelected && selectedIcon != null ? selectedIcon! : icon,
                        fill: 1,
                        size: iconSize,
                        // BACKLOG-Y33 follow-up (2026-10-04, real-device
                        // report): collapsed, a selected item had no accent
                        // anywhere on it except a focus-only background —
                        // "you are here" was invisible once focus moved
                        // elsewhere. The icon itself now tints with the
                        // theme accent when selected+collapsed; expanded
                        // keeps the existing plain-text-color treatment
                        // (the label + background wash already carry that
                        // signal there).
                        color: filled ? onAccent : (isSelected ? t.text : t.textMuted),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: () {
                          if (useSimpleLayout) return shownLabel;
                          final opacity = isCollapsed ? 0.0 : 1.0;
                          return AnimatedOpacity(opacity: opacity, duration: t.fast, child: shownLabel);
                        }(),
                      ),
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
}

/// Side navigation rail for Desktop and Android TV platforms
class SideNavigationRail extends StatefulWidget {
  final NavigationTabId selectedTab;
  final String? selectedLibraryKey;
  final bool isOfflineMode;
  final bool isSidebarFocused;
  final bool alwaysExpanded;
  final bool isReconnecting;
  final ValueChanged<NavigationTabId> onDestinationSelected;
  final ValueChanged<String> onLibrarySelected;

  /// Called when RIGHT arrow is pressed to navigate to content without selecting.
  final VoidCallback? onNavigateToContent;

  /// Called when hover/touch expansion changes, so the shell can reserve width.
  final ValueChanged<bool>? onInteractionExpandedChanged;

  /// Called when the user taps the reconnect button in offline mode.
  final VoidCallback? onReconnect;

  const SideNavigationRail({
    super.key,
    required this.selectedTab,
    this.selectedLibraryKey,
    this.isOfflineMode = false,
    this.isSidebarFocused = false,
    this.alwaysExpanded = false,
    this.isReconnecting = false,
    required this.onDestinationSelected,
    required this.onLibrarySelected,
    this.onNavigateToContent,
    this.onInteractionExpandedChanged,
    this.onReconnect,
  });

  @override
  State<SideNavigationRail> createState() => SideNavigationRailState();
}

class SideNavigationRailState extends State<SideNavigationRail> with MountedSetStateMixin {
  bool _librariesExpanded = true;

  /// When flat library navigation is on, the "Libraries" disclosure header is
  /// hidden entirely and its rows always render as top-level siblings — so
  /// everywhere `_librariesExpanded` previously gated "are library rows
  /// visible", flat mode should behave as if it's always true.
  bool get _flatLibraryNavigation => SettingsService.instance.read(SettingsService.flatLibraryNavigation);
  bool get _librariesEffectivelyExpanded => _flatLibraryNavigation || _librariesExpanded;

  bool _isHovered = false;
  bool _isTouchExpanded = false;
  bool _lastReportedInteractionExpanded = false;
  Timer? _collapseTimer;
  static const double collapsedWidth = 80.0;
  static const double tvCollapsedWidth = 48.0;
  static const double expandedWidth = 220.0;
  static const double _horizontalPadding = 12.0;
  static const double _itemHorizontalPadding = 17.0;
  static const double _defaultIconSize = 22.0;
  static const Duration _collapseDelay = Duration(milliseconds: 150);

  static double collapsedWidthForContext(BuildContext _) => PlatformDetector.isTV() ? tvCollapsedWidth : collapsedWidth;

  // BACKLOG-Y22 follow-up (2026-09-25, real device report): `iconSize`
  // defaults to `_defaultIconSize` (22, what every fixed nav item uses),
  // but library rows render at a smaller 18px icon
  // (`_buildLibraryItem`'s own `iconSize: 18`). Centering math has to use
  // the icon actually being centered, not a hardcoded 22 — otherwise a
  // smaller icon gets the *bigger* icon's left padding and ends up visibly
  // left-of-center in the collapsed 48px column, which is exactly what
  // shipped in the first pass at this fix (checked against the same
  // left-padding constant fixed items use, without accounting for the
  // library row's smaller icon).
  static double itemHorizontalPaddingForContext(
    BuildContext context, {
    required bool isCollapsed,
    double iconSize = _defaultIconSize,
  }) {
    if (isCollapsed && PlatformDetector.isTV()) {
      return ((tvCollapsedWidth - iconSize) / 2).clamp(0.0, _itemHorizontalPadding).toDouble();
    }
    return _itemHorizontalPadding;
  }

  static double horizontalPaddingForContext(BuildContext context, {required bool isCollapsed}) {
    if (!isCollapsed) return _horizontalPadding;
    final centeredPadding =
        ((collapsedWidthForContext(context) - _defaultIconSize) / 2) -
        itemHorizontalPaddingForContext(context, isCollapsed: isCollapsed);
    return centeredPadding.clamp(0.0, _horizontalPadding).toDouble();
  }

  static const _kHome = 'home';
  static const _kDiscovery = 'discovery';
  static const _kSocial = 'social';
  static const _kLibraries = 'libraries';
  static const _kSearch = 'search';
  static const _kDownloads = 'downloads';
  static const _kSettings = 'settings';
  static const _kReconnect = 'reconnect';
  static const _kFullscreen = 'fullscreen';
  static const _kHiddenLibraries = 'hiddenLibraries';
  static const _kServerHeaderPrefix = 'serverHeader';
  static const _kLibraryItemPrefix = 'library';

  bool _hiddenLibrariesExpanded = false;
  final Set<String> _collapsedServerGroupKeys = {};

  // Unified focus state tracker for all nav items (main + libraries)
  late final FocusMemoryTracker _focusTracker;

  /// Whether the sidebar should be expanded (always, hover, or focus)
  bool get _shouldExpand => widget.alwaysExpanded || _isHovered || _isTouchExpanded || widget.isSidebarFocused;

  bool get _interactionExpanded => _isHovered || _isTouchExpanded;

  // Feature 65: off for this device hides it, except offline.
  bool get _showDownloads => DownloadsAvailability.showInNavigation(isOffline: widget.isOfflineMode);

  /// Mobile/TV have no OS fullscreen toggle.
  bool get _showFullscreenToggle => Platform.isWindows || Platform.isLinux;

  @override
  void initState() {
    super.initState();
    _focusTracker = FocusMemoryTracker(
      onFocusChanged: () {
        // ignore: no-empty-block - setState triggers rebuild to update focus styling
        setStateIfMounted(() {});
      },
      debugLabelPrefix: 'nav',
    );
  }

  @override
  void dispose() {
    _collapseTimer?.cancel();
    _focusTracker.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SideNavigationRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Auto-collapse after navigation (selection changed)
    if (oldWidget.selectedTab != widget.selectedTab || oldWidget.selectedLibraryKey != widget.selectedLibraryKey) {
      final wasInteractionExpanded = _interactionExpanded;
      _isTouchExpanded = false;
      if (wasInteractionExpanded != _interactionExpanded) {
        _scheduleInteractionExpandedNotification();
      }
    }
  }

  void _scheduleInteractionExpandedNotification() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notifyInteractionExpandedIfNeeded();
    });
  }

  void _notifyInteractionExpandedIfNeeded() {
    final expanded = _interactionExpanded;
    if (_lastReportedInteractionExpanded == expanded) return;
    _lastReportedInteractionExpanded = expanded;
    widget.onInteractionExpandedChanged?.call(expanded);
  }

  void _onHoverEnter() {
    _collapseTimer?.cancel();
    if (_isHovered && !_isTouchExpanded) return;
    setState(() {
      _isTouchExpanded = false; // Mouse takes over
      _isHovered = true;
    });
    _notifyInteractionExpandedIfNeeded();
  }

  void _onHoverExit() {
    _collapseTimer?.cancel();
    _collapseTimer = Timer(_collapseDelay, () {
      if (mounted && _isHovered) {
        setState(() => _isHovered = false);
        _notifyInteractionExpandedIfNeeded();
      }
    });
  }

  void _expandForTouch() {
    if (_isTouchExpanded) return;
    setState(() => _isTouchExpanded = true);
    _notifyInteractionExpandedIfNeeded();
  }

  /// The key of the last focused sidebar item (for pre-capture before focus shifts).
  String? get lastFocusedKey => _focusTracker.lastFocusedKey;

  /// Focus the last focused nav item, or Home as fallback.
  /// If [targetKey] is provided, try it first (used when the caller captured
  /// the intended target before a focus-scope switch overwrote it).
  void focusActiveItem({String? targetKey}) {
    final node = _resolveFocusNode(targetKey) ?? _mountedFocusNodeFor(_kHome);
    if (node == null) return;
    _requestFocusAndReveal(node);
  }

  /// Focus the entry for the page on screen (UI-27: entering the sidebar from
  /// a page lands on that page's own entry, scrolled into view), falling back
  /// to [focusActiveItem]'s order with [fallbackKey].
  void focusSelectedItem({String? fallbackKey}) {
    final node =
        _mountedFocusNodeFor(_resolveSelectedFocusKey()) ??
        _resolveFocusNode(fallbackKey) ??
        _mountedFocusNodeFor(_kHome);
    if (node == null) return;
    _requestFocusAndReveal(node);
  }

  /// Focus the Home nav item (Back returning to the home tab).
  void focusHomeItem() {
    final node = _mountedFocusNodeFor(_kHome);
    if (node == null) return;
    _requestFocusAndReveal(node);
  }

  /// Resolve the best mounted focus node in priority order:
  /// 1. Explicit [targetKey] (captured before scope switch)
  /// 2. Last focused key still in the tracker
  /// 3. Currently selected navigation item (tab / library)
  /// 4. Home fallback
  FocusNode? _resolveFocusNode(String? targetKey) {
    return _mountedFocusNodeFor(targetKey) ??
        _mountedFocusNodeFor(_focusTracker.lastFocusedKey) ??
        _mountedFocusNodeFor(_resolveSelectedFocusKey());
  }

  FocusNode? _mountedFocusNodeFor(String? key) {
    if (key == null) return null;
    final node = _focusTracker.nodeFor(key);
    return node?.context == null ? null : node;
  }

  /// Derive a focus key from the current selection state (tab + library).
  /// Returns null if no meaningful selected item exists.
  String? _resolveSelectedFocusKey() {
    switch (widget.selectedTab) {
      case NavigationTabId.discover:
        return _kHome;
      case NavigationTabId.discovery:
        return _kDiscovery;
      case NavigationTabId.social:
        return _kSocial;
      case NavigationTabId.libraries:
        final libKey = widget.selectedLibraryKey;
        if (libKey != null && _librariesEffectivelyExpanded) {
          final visibleKey = '$_kLibraryItemPrefix:${_LibraryNavSection.visible.name}:$libKey';
          if (_mountedFocusNodeFor(visibleKey) != null) return visibleKey;
          if (_hiddenLibrariesExpanded) {
            final hiddenKey = '$_kLibraryItemPrefix:${_LibraryNavSection.hidden.name}:$libKey';
            if (_mountedFocusNodeFor(hiddenKey) != null) return hiddenKey;
          }
        }
        return _kLibraries;
      case NavigationTabId.search:
        return _kSearch;
      case NavigationTabId.downloads:
        return _showDownloads ? _kDownloads : null;
      case NavigationTabId.settings:
        return _kSettings;
      case NavigationTabId.liveTv:
        return 'liveTv';
    }
  }

  /// Request focus on [node] and scroll it into view after the next frame.
  void _requestFocusAndReveal(FocusNode node) {
    node.requestFocus();
    scrollContextToCenter(node.context);
  }

  String _serverHeaderFocusKey(_LibraryNavSection section, ServerId serverId) =>
      '$_kServerHeaderPrefix:${section.name}:$serverId';

  String _libraryItemFocusKey(_LibraryNavSection section, MediaLibrary library) =>
      '$_kLibraryItemPrefix:${section.name}:${library.globalKey}';

  String _serverGroupStateKey(_LibraryNavSection section, ServerId serverId) => '${section.name}:$serverId';

  String _focusKeyForLibraryRow(_LibraryNavRow row) => switch (row) {
    _LibraryServerHeaderRow(:final section, :final serverId) => _serverHeaderFocusKey(section, ServerId(serverId)),
    _LibraryItemRow(:final section, :final library) => _libraryItemFocusKey(section, library),
  };

  Iterable<String> _focusKeysForLibraryRows(List<_LibraryNavRow> rows) => rows.map(_focusKeyForLibraryRow);

  /// Build the set of valid focus keys (main nav + currently rendered library rows).
  Set<String> _buildValidFocusKeys({
    required List<_LibraryNavRow> visibleRows,
    required List<_LibraryNavRow> hiddenRows,
    required bool hasHiddenLibraries,
    required bool hasLiveTv,
    required bool hasSeerr,
    required bool hasSocial,
  }) {
    return {
      _kHome,
      if (hasSeerr) _kDiscovery,
      if (hasSocial) _kSocial,
      if (!_flatLibraryNavigation) _kLibraries,
      _kSearch,
      if (_showDownloads) _kDownloads,
      _kSettings,
      _kReconnect,
      if (hasHiddenLibraries) _kHiddenLibraries,
      if (_showFullscreenToggle) _kFullscreen,
      if (hasLiveTv) 'liveTv',
      ..._focusKeysForLibraryRows(visibleRows),
      if (_hiddenLibrariesExpanded) ..._focusKeysForLibraryRows(hiddenRows),
    };
  }

  /// Build rendered rows inside one library section. This is the single source
  /// of truth for both widget rendering and D-pad focus ordering.
  List<_LibraryNavRow> _buildLibraryRows(
    List<MediaLibrary> libs, {
    required _LibraryNavSection section,
    required bool showServerHeaders,
  }) {
    if (!showServerHeaders) {
      final nonUniqueNames = _getNonUniqueLibraryNames(libs);
      return libs.map((lib) {
        return _LibraryItemRow(
          section: section,
          library: lib,
          showServerName: nonUniqueNames.contains(lib.title) && lib.serverName != null,
        );
      }).toList();
    }
    final grouped = groupLibrariesByFirstAppearance(libs);
    final result = <_LibraryNavRow>[];
    for (final serverKey in grouped.serverOrder) {
      final bucket = grouped.byServer[serverKey]!;
      if (serverKey.isNotEmpty) {
        result.add(
          _LibraryServerHeaderRow(
            section: section,
            serverId: serverKey,
            serverName: bucket.first.serverName ?? serverKey,
          ),
        );
      }
      if (serverKey.isEmpty ||
          !_collapsedServerGroupKeys.contains(_serverGroupStateKey(section, ServerId(serverKey)))) {
        for (final lib in bucket) {
          result.add(_LibraryItemRow(section: section, library: lib));
        }
      }
    }
    return result;
  }

  Set<String> _buildServerGroupStateKeys(
    List<MediaLibrary> visibleLibraries,
    List<MediaLibrary> hiddenLibraries, {
    required bool showServerHeaders,
  }) {
    if (!showServerHeaders) return {};

    return {
      for (final lib in visibleLibraries)
        if (lib.serverId != null) _serverGroupStateKey(_LibraryNavSection.visible, ServerId(lib.serverId!)),
      for (final lib in hiddenLibraries)
        if (lib.serverId != null) _serverGroupStateKey(_LibraryNavSection.hidden, ServerId(lib.serverId!)),
    };
  }

  /// Ordered list of focusable keys matching visual top-to-bottom order.
  List<String> _buildFocusOrder(
    List<_LibraryNavRow> visibleRows,
    List<_LibraryNavRow> hiddenRows, {
    required bool hasHiddenLibraries,
    required bool hasLiveTv,
    required bool hasSeerr,
    required bool hasSocial,
  }) {
    return [
      if (widget.isOfflineMode && widget.onReconnect != null) _kReconnect,
      if (!widget.isOfflineMode) ...[
        _kHome,
        if (!_flatLibraryNavigation) _kLibraries,
        if (_librariesEffectivelyExpanded) ...[
          ..._focusKeysForLibraryRows(visibleRows),
          if (hasHiddenLibraries) ...[
            _kHiddenLibraries,
            if (_hiddenLibrariesExpanded) ..._focusKeysForLibraryRows(hiddenRows),
          ],
        ],
        if (hasLiveTv) 'liveTv',
        if (hasSeerr) _kDiscovery,
        if (hasSocial) _kSocial,
        _kSearch,
      ],
      if (_showDownloads) _kDownloads,
      _kSettings,
      if (_showFullscreenToggle) _kFullscreen,
    ];
  }

  void _debugAssertUniqueFocusOrder(List<String> focusOrder) {
    assert(() {
      final seen = <String>{};
      for (final key in focusOrder) {
        if (!seen.add(key)) {
          throw FlutterError('SideNavigationRail focus order contains duplicate key: $key');
        }
      }
      return true;
    }());
  }

  /// Handle D-pad UP/DOWN by explicitly moving focus to the next/previous item.
  KeyEventResult _handleVerticalNavigation(FocusNode _, KeyEvent event, List<String> focusOrder) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final isDown = event.logicalKey == LogicalKeyboardKey.arrowDown;
    final isUp = event.logicalKey == LogicalKeyboardKey.arrowUp;
    if (!isDown && !isUp) return KeyEventResult.ignored;

    final currentKey = _focusTracker.lastFocusedKey;
    if (currentKey == null) return KeyEventResult.ignored;

    final currentIndex = focusOrder.indexOf(currentKey);
    if (currentIndex == -1) return KeyEventResult.ignored;

    final nextIndex = isDown ? currentIndex + 1 : currentIndex - 1;
    if (nextIndex < 0 || nextIndex >= focusOrder.length) return KeyEventResult.handled;

    final nextNode = _focusTracker.nodeFor(focusOrder[nextIndex]);
    if (nextNode == null) return KeyEventResult.ignored;

    _requestFocusAndReveal(nextNode);
    return KeyEventResult.handled;
  }

  /// Collapse the sidebar (resets touch-expand state).
  void collapse() {
    if (_isTouchExpanded) {
      setState(() => _isTouchExpanded = false);
      _notifyInteractionExpandedIfNeeded();
    }
  }

  /// Reload libraries (called when servers change or profile switches)
  void reloadLibraries() {
    final librariesProvider = context.read<LibrariesProvider>();
    librariesProvider.refresh();
  }

  IconData _getLibraryIcon(String type) {
    switch (type.toLowerCase()) {
      case 'movie':
        return Symbols.movie_rounded;
      case 'show':
        return Symbols.tv_rounded;
      case 'artist':
        return Symbols.music_note_rounded;
      case 'photo':
        return Symbols.photo_rounded;
      case 'mixed':
        return Symbols.share_rounded;
      default:
        return Symbols.folder_rounded;
    }
  }

  double _getTopPadding(BuildContext context) => MediaQuery.paddingOf(context).top + 16;

  @override
  Widget build(BuildContext context) {
    final t = tokens(context);
    final librariesProvider = context.watch<LibrariesProvider>();
    final hiddenLibrariesProvider = context.watch<HiddenLibrariesProvider>();
    final hiddenKeys = hiddenLibrariesProvider.hiddenLibraryKeys;

    final allLibraries = librariesProvider.libraries;
    final serverIds = <String>{
      for (final lib in allLibraries)
        if (lib.serverId != null) lib.serverId!,
    };

    final isCollapsed = !_shouldExpand;
    final effectiveCollapsedWidth = collapsedWidthForContext(context);
    final horizontalPadding = horizontalPaddingForContext(context, isCollapsed: isCollapsed);
    final itemHorizontalPadding = itemHorizontalPaddingForContext(context, isCollapsed: isCollapsed);
    final hasLiveTv = context.select<MultiServerProvider, bool>((p) => p.hasLiveTv);
    final hasSeerr = context.select<SeerrProvider, bool>((p) => p.isConfigured);
    final hasSocial = context.select<ScrobProfileProvider?, bool>((p) => p?.isAvailable ?? false);

    // Listen to fullscreen + groupLibrariesByServer + flatLibraryNavigation +
    // showHiddenLibrariesSection settings so the rail rebuilds when the user
    // toggles them in Appearance.
    return ListenableBuilder(
      listenable: Listenable.merge([
        FullscreenStateManager(),
        SettingsService.instance.listenable(SettingsService.groupLibrariesByServer),
        SettingsService.instance.listenable(SettingsService.flatLibraryNavigation),
        SettingsService.instance.listenable(SettingsService.showHiddenLibrariesSection),
      ]),
      builder: (context, _) {
        final visibleLibraries = <MediaLibrary>[];
        final hiddenLibraries = <MediaLibrary>[];
        for (final lib in allLibraries) {
          if (hiddenKeys.contains(lib.globalKey)) {
            hiddenLibraries.add(lib);
          } else {
            visibleLibraries.add(lib);
          }
        }

        // Whether the "Hidden libraries (N)" section itself is shown at all —
        // separate from which libraries are hidden. Off means hidden libraries
        // stay hidden with no UI affordance for them whatsoever (no header, no
        // count, not reachable by D-pad), rather than unhiding them.
        final showHiddenSection =
            hiddenLibraries.isNotEmpty && SettingsService.instance.read(SettingsService.showHiddenLibrariesSection);

        // Server grouping: only when multi-server AND the user-facing toggle is on.
        final groupByServerSetting = SettingsService.instance.read(SettingsService.groupLibrariesByServer);
        final showServerHeaders = serverIds.length > 1 && groupByServerSetting;
        _collapsedServerGroupKeys.retainAll(
          _buildServerGroupStateKeys(visibleLibraries, hiddenLibraries, showServerHeaders: showServerHeaders),
        );
        final visibleRows = _buildLibraryRows(
          visibleLibraries,
          section: _LibraryNavSection.visible,
          showServerHeaders: showServerHeaders,
        );
        final hiddenRows = _buildLibraryRows(
          hiddenLibraries,
          section: _LibraryNavSection.hidden,
          showServerHeaders: showServerHeaders,
        );
        _focusTracker.pruneExcept(
          _buildValidFocusKeys(
            visibleRows: visibleRows,
            hiddenRows: hiddenRows,
            hasHiddenLibraries: showHiddenSection,
            hasLiveTv: hasLiveTv,
            hasSeerr: hasSeerr,
            hasSocial: hasSocial,
          ),
        );
        final focusOrder = _buildFocusOrder(
          visibleRows,
          hiddenRows,
          hasHiddenLibraries: showHiddenSection,
          hasSeerr: hasSeerr,
          hasSocial: hasSocial,
          hasLiveTv: hasLiveTv,
        );
        _debugAssertUniqueFocusOrder(focusOrder);
        return TapRegion(
          onTapOutside: (_) {
            if (_isTouchExpanded) {
              setState(() => _isTouchExpanded = false);
              _notifyInteractionExpandedIfNeeded();
            }
          },
          child: MouseRegion(
            cursor: isCollapsed ? SystemMouseCursors.click : MouseCursor.defer,
            onEnter: (_) => _onHoverEnter(),
            onExit: (_) => _onHoverExit(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: isCollapsed ? _expandForTouch : null,
              child: AnimatedContainer(
                duration: t.normal,
                curve: Curves.easeOutCubic,
                width: isCollapsed ? effectiveCollapsedWidth : expandedWidth,
                clipBehavior: Clip.hardEdge,
                decoration: const BoxDecoration(),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SettingValueBuilder<NavigationStyle>(
                        pref: NavigationStyles.activePref,
                        builder: (context, style, _) => AnimatedOpacity(
                          opacity: style == NavigationStyle.faded ? 0.0 : 1.0,
                          duration: t.normal,
                          curve: Curves.easeOutCubic,
                          // Solid is a panel you can see: a touch lighter than the page,
                          // with a thin edge line. (It used to be the page's own colour,
                          // so Solid and Faded looked the same on a flat page.)
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(t.text.withValues(alpha: 0.06), t.surface),
                              border: Border(right: BorderSide(color: t.text.withValues(alpha: 0.12))),
                            ),
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      ignoring: isCollapsed,
                      child: Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onKeyEvent: (node, event) => _handleVerticalNavigation(node, event, focusOrder),
                        child: Column(
                          children: [
                            SizedBox(height: _getTopPadding(context)),
                            Expanded(
                              child: ListView(
                                padding: .symmetric(horizontal: horizontalPadding),
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  if (widget.isOfflineMode && widget.onReconnect != null) ...[
                                    _buildReconnectItem(isCollapsed: isCollapsed),
                                    const SizedBox(height: 8),
                                  ],
                                  if (!widget.isOfflineMode) ...[
                                    _buildNavItem(
                                      icon: Symbols.home_rounded,
                                      selectedIcon: Symbols.home_rounded,
                                      label: Translations.of(context).common.home,
                                      isSelected: widget.selectedTab == NavigationTabId.discover,
                                      isFocused: _focusTracker.isFocused(_kHome),
                                      onTap: () => widget.onDestinationSelected(NavigationTabId.discover),
                                      focusNode: _focusTracker.get(_kHome),
                                      isCollapsed: isCollapsed,
                                    ),
                                    const SizedBox(height: 8),
                                    if (_flatLibraryNavigation)
                                      _buildFlatLibraryRows(
                                        visibleRows,
                                        hiddenRows,
                                        hiddenLibraries.length,
                                        t,
                                        isCollapsed: isCollapsed,
                                        showHiddenSection: showHiddenSection,
                                      )
                                    else
                                      _buildLibrariesSection(
                                        visibleRows,
                                        hiddenRows,
                                        hiddenLibraries.length,
                                        t,
                                        isCollapsed: isCollapsed,
                                        itemHorizontalPadding: itemHorizontalPadding,
                                        showHiddenSection: showHiddenSection,
                                      ),
                                    const SizedBox(height: 8),
                                    if (context.select<MultiServerProvider, bool>((p) => p.hasLiveTv)) ...[
                                      _buildNavItem(
                                        icon: Symbols.live_tv_rounded,
                                        selectedIcon: Symbols.live_tv_rounded,
                                        label: Translations.of(context).navigation.liveTv,
                                        isSelected: widget.selectedTab == NavigationTabId.liveTv,
                                        isFocused: _focusTracker.isFocused('liveTv'),
                                        onTap: () => widget.onDestinationSelected(NavigationTabId.liveTv),
                                        focusNode: _focusTracker.get('liveTv'),
                                        isCollapsed: isCollapsed,
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    if (hasSeerr) ...[
                                      _buildNavItem(
                                        icon: Symbols.explore_rounded,
                                        selectedIcon: Symbols.explore_rounded,
                                        label: Translations.of(context).navigation.discovery,
                                        isSelected: widget.selectedTab == NavigationTabId.discovery,
                                        isFocused: _focusTracker.isFocused(_kDiscovery),
                                        onTap: () => widget.onDestinationSelected(NavigationTabId.discovery),
                                        focusNode: _focusTracker.get(_kDiscovery),
                                        isCollapsed: isCollapsed,
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    if (hasSocial) ...[
                                      _buildNavItem(
                                        icon: Symbols.group_rounded,
                                        selectedIcon: Symbols.group_rounded,
                                        label: Translations.of(context).navigation.social,
                                        isSelected: widget.selectedTab == NavigationTabId.social,
                                        isFocused: _focusTracker.isFocused(_kSocial),
                                        onTap: () => widget.onDestinationSelected(NavigationTabId.social),
                                        focusNode: _focusTracker.get(_kSocial),
                                        isCollapsed: isCollapsed,
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    _buildNavItem(
                                      icon: Symbols.search_rounded,
                                      selectedIcon: Symbols.search_rounded,
                                      label: Translations.of(context).common.search,
                                      isSelected: widget.selectedTab == NavigationTabId.search,
                                      isFocused: _focusTracker.isFocused(_kSearch),
                                      onTap: () => widget.onDestinationSelected(NavigationTabId.search),
                                      focusNode: _focusTracker.get(_kSearch),
                                      isCollapsed: isCollapsed,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  // Downloads (hidden on Apple TV — no user
                                  // file storage)
                                  if (_showDownloads) ...[
                                    _buildNavItem(
                                      icon: Symbols.download_rounded,
                                      selectedIcon: Symbols.download_rounded,
                                      label: Translations.of(context).navigation.downloads,
                                      isSelected: widget.selectedTab == NavigationTabId.downloads,
                                      isFocused: _focusTracker.isFocused(_kDownloads),
                                      onTap: () => widget.onDestinationSelected(NavigationTabId.downloads),
                                      focusNode: _focusTracker.get(_kDownloads),
                                      isCollapsed: isCollapsed,
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  _buildNavItem(
                                    icon: Symbols.settings_rounded,
                                    selectedIcon: Symbols.settings_rounded,
                                    label: Translations.of(context).common.settings,
                                    isSelected: widget.selectedTab == NavigationTabId.settings,
                                    isFocused: _focusTracker.isFocused(_kSettings),
                                    onTap: () => widget.onDestinationSelected(NavigationTabId.settings),
                                    focusNode: _focusTracker.get(_kSettings),
                                    isCollapsed: isCollapsed,
                                  ),
                                ],
                              ),
                            ),
                            if (_showFullscreenToggle)
                              Padding(
                                padding: .fromLTRB(horizontalPadding, 0, horizontalPadding, 12),
                                child: _buildFullscreenItem(isCollapsed: isCollapsed),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavItem({
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required bool isSelected,
    required bool isFocused,
    required VoidCallback onTap,
    required FocusNode focusNode,
    required bool isCollapsed,
    bool autofocus = false,
  }) {
    final t = tokens(context);
    // BACKLOG-Y28 follow-up (2026-09-26, real device report): TV nav icons
    // reduced by a quarter — TV-only (desktop keeps `_defaultIconSize`
    // unchanged). `itemHorizontalPaddingForContext` must center for this
    // same size, not the constant, or the icon lands off-center (same bug
    // already found and fixed once for the library items' own smaller
    // icon — see that follow-up's own doc comment).
    // BACKLOG-Y33 follow-up (2026-10-04, real-device report): "increase
    // the icons a little more" — nudged up again from 0.85.
    // BACKLOG-Y37 follow-up (2026-10-04, real-device report on `+256`):
    // "increase all the size again by a quarter" — 0.95 * 1.25.
    final iconSize = PlatformDetector.isTV() ? _defaultIconSize * 1.1875 : _defaultIconSize;
    final itemHorizontalPadding = itemHorizontalPaddingForContext(
      context,
      isCollapsed: isCollapsed,
      iconSize: iconSize,
    );

    return NavigationRailItem(
      icon: icon,
      selectedIcon: selectedIcon,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          // BACKLOG-C11 (Feature 31): Crimson bolder, Frost lighter,
          // everything else matches today's unchanged default (w600).
          fontWeight: isSelected ? t.navItemSelectedWeight : FontWeight.w400,
          color: isSelected ? t.text : t.textMuted,
        ),
        overflow: .ellipsis,
        maxLines: 1,
      ),
      isSelected: isSelected,
      isFocused: isFocused,
      isCollapsed: isCollapsed,
      onTap: onTap,
      focusNode: focusNode,
      autofocus: autofocus,
      horizontalPadding: itemHorizontalPadding,
      iconSize: iconSize,
      onNavigateRight: widget.onNavigateToContent,
      railHasFocus: widget.isSidebarFocused || _isHovered,
    );
  }

  Widget _buildReconnectItem({required bool isCollapsed}) {
    final t = tokens(context);
    final isFocused = _focusTracker.isFocused(_kReconnect);
    final itemHorizontalPadding = itemHorizontalPaddingForContext(context, isCollapsed: isCollapsed);

    return NavigationRailItem(
      icon: widget.isReconnecting ? Symbols.sync_rounded : Symbols.wifi_rounded,
      label: widget.isReconnecting
          ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: t.text))
          : Text(
              Translations.of(context).common.reconnect,
              style: TextStyle(fontSize: 14, fontWeight: .w400, color: t.textMuted),
              overflow: .ellipsis,
              maxLines: 1,
            ),
      isSelected: false,
      isFocused: isFocused,
      isCollapsed: isCollapsed,
      // ignore: no-empty-block - no-op tap handler while reconnecting
      onTap: widget.isReconnecting ? () {} : () => widget.onReconnect?.call(),
      focusNode: _focusTracker.get(_kReconnect),
      horizontalPadding: itemHorizontalPadding,
      onNavigateRight: widget.onNavigateToContent,
      railHasFocus: widget.isSidebarFocused || _isHovered,
    );
  }

  Widget _buildFullscreenItem({required bool isCollapsed}) {
    final t = tokens(context);
    final isFullscreen = FullscreenStateManager().isFullscreen;
    final isFocused = _focusTracker.isFocused(_kFullscreen);
    final itemHorizontalPadding = itemHorizontalPaddingForContext(context, isCollapsed: isCollapsed);

    return NavigationRailItem(
      icon: isFullscreen ? Symbols.fullscreen_exit_rounded : Symbols.fullscreen_rounded,
      label: Text(
        isFullscreen ? Translations.of(context).common.exitFullscreen : Translations.of(context).common.fullscreen,
        style: TextStyle(fontSize: 14, fontWeight: .w400, color: t.textMuted),
        overflow: .ellipsis,
        maxLines: 1,
      ),
      isSelected: false,
      isFocused: isFocused,
      isCollapsed: isCollapsed,
      onTap: () => unawaited(FullscreenStateManager().toggleFullscreen()),
      focusNode: _focusTracker.get(_kFullscreen),
      horizontalPadding: itemHorizontalPadding,
      onNavigateRight: widget.onNavigateToContent,
      railHasFocus: widget.isSidebarFocused || _isHovered,
    );
  }

  Widget _buildLibrariesSection(
    List<_LibraryNavRow> visibleRows,
    List<_LibraryNavRow> hiddenRows,
    int hiddenLibraryCount,
    dynamic t, {
    bool isCollapsed = false,
    required double itemHorizontalPadding,
    required bool showHiddenSection,
  }) {
    final librariesProvider = context.watch<LibrariesProvider>();
    final isLoading = librariesProvider.isLoading;
    final isLibrariesSelected = widget.selectedTab == NavigationTabId.libraries && widget.selectedLibraryKey == null;
    final isLibrariesFocused = _focusTracker.isFocused(_kLibraries);
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    final allEmpty = visibleRows.isEmpty && hiddenLibraryCount == 0;

    return Column(
      crossAxisAlignment: .start,
      children: [
        Focus(
          focusNode: _focusTracker.get(_kLibraries),
          onKeyEvent: (node, event) {
            if (event is! KeyDownEvent) return KeyEventResult.ignored;
            if (event.logicalKey.isSelectKey) {
              setState(() {
                _librariesExpanded = !_librariesExpanded;
              });
              return KeyEventResult.handled;
            }
            // RIGHT arrow navigates to content area
            if (event.logicalKey == LogicalKeyboardKey.arrowRight && widget.onNavigateToContent != null) {
              widget.onNavigateToContent!();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              canRequestFocus: false,
              onTap: () {
                setState(() {
                  _librariesExpanded = !_librariesExpanded;
                });
              },
              borderRadius: BorderRadius.circular(tokens(context).radiusMd),
              child: Container(
                decoration: BoxDecoration(
                  // Was gated by !widget.isSidebarFocused, so the "you are
                  // here" accent vanished the moment the sidebar was
                  // actually being navigated — same bug as the top-level
                  // nav items and library rows below (#29 follow-up).
                  // Feature 75 round 4: focus is the solid accent fill, like the nav items; the light
                  // tint only marks that a library inside the group is the current page.
                  color: isLibrariesFocused
                      ? t.accent
                      : (!isCollapsed && isLibrariesSelected ? t.accent.withValues(alpha: 0.18) : null),
                  borderRadius: BorderRadius.circular(tokens(context).radiusMd),
                ),
                clipBehavior: Clip.hardEdge,
                child: UnconstrainedBox(
                  alignment: .centerLeft,
                  constrainedAxis: Axis.vertical,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: expandedWidth - 24,
                    child: Padding(
                      padding: .symmetric(vertical: 12, horizontal: itemHorizontalPadding),
                      child: Row(
                        children: [
                          AppIcon(
                            Symbols.video_library_rounded,
                            fill: 1,
                            size: 22,
                            color: isLibrariesFocused
                                ? onAccent
                                : (widget.selectedTab == NavigationTabId.libraries ? t.text : t.textMuted),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: AnimatedOpacity(
                              opacity: isCollapsed ? 0.0 : 1.0,
                              duration: tokens(context).fast,
                              child: Text(
                                Translations.of(context).navigation.libraries,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: widget.selectedTab == NavigationTabId.libraries
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isLibrariesFocused
                                      ? onAccent
                                      : (widget.selectedTab == NavigationTabId.libraries ? t.text : t.textMuted),
                                ),
                              ),
                            ),
                          ),
                          AnimatedOpacity(
                            opacity: isCollapsed ? 0.0 : 1.0,
                            duration: tokens(context).fast,
                            child: AppIcon(
                              _librariesExpanded ? Symbols.expand_less_rounded : Symbols.expand_more_rounded,
                              fill: 1,
                              size: 20,
                              color: isLibrariesFocused ? onAccent : t.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),

        TweenAnimationBuilder<double>(
          tween: Tween(end: (_librariesExpanded && !isCollapsed) ? 1.0 : 0.0),
          duration: tokens(context).normal,
          curve: Curves.easeOutCubic,
          builder: (context, value, child) {
            return ClipRect(
              child: Align(alignment: .topCenter, heightFactor: value, child: child),
            );
          },
          child: ExcludeFocus(
            excluding: !_librariesExpanded || isCollapsed,
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              children: [
                const SizedBox(height: 4),
                if (isLoading)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: t.textMuted),
                      ),
                    ),
                  )
                else if (allEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      Translations.of(context).libraries.noLibrariesFound,
                      style: TextStyle(fontSize: 12, color: t.textMuted),
                    ),
                  )
                else ...[
                  if (visibleRows.isNotEmpty) _buildLibraryGroupedColumn(visibleRows, t, isCollapsed: isCollapsed),
                  if (showHiddenSection) ...[
                    _buildHiddenLibrariesHeader(hiddenLibraryCount, t),
                    if (_hiddenLibrariesExpanded) _buildLibraryGroupedColumn(hiddenRows, t, isCollapsed: isCollapsed),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Flat-mode equivalent of [_buildLibrariesSection]: no "Libraries"
  /// disclosure header — visible library rows render directly as top-level
  /// siblings of Home/Search/etc. Hidden libraries keep their own
  /// always-available collapsible header, same as in the non-flat layout.
  Widget _buildFlatLibraryRows(
    List<_LibraryNavRow> visibleRows,
    List<_LibraryNavRow> hiddenRows,
    int hiddenLibraryCount,
    dynamic t, {
    required bool isCollapsed,
    required bool showHiddenSection,
  }) {
    final librariesProvider = context.watch<LibrariesProvider>();
    final isLoading = librariesProvider.isLoading;
    final allEmpty = visibleRows.isEmpty && hiddenLibraryCount == 0;

    if (isLoading) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: t.textMuted)),
        ),
      );
    }
    if (allEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          Translations.of(context).libraries.noLibrariesFound,
          style: TextStyle(fontSize: 12, color: t.textMuted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: .start,
      children: [
        // indent: false — these are top-level siblings of Home/Search now, not
        // nested under a "Libraries" header, so they shouldn't be indented
        // relative to it. The hidden-libraries header is a top-level item too
        // in flat mode, but the rows nested under *it* keep their indent.
        if (visibleRows.isNotEmpty) _buildLibraryGroupedColumn(visibleRows, t, indent: false, isCollapsed: isCollapsed),
        if (showHiddenSection) ...[
          _buildHiddenLibrariesHeader(hiddenLibraryCount, t, indent: false),
          if (_hiddenLibrariesExpanded) _buildLibraryGroupedColumn(hiddenRows, t, isCollapsed: isCollapsed),
        ],
      ],
    );
  }

  /// Get set of library names that appear more than once (not globally unique)
  Set<String> _getNonUniqueLibraryNames(List<MediaLibrary> libraries) {
    final nameCounts = <String, int>{};
    for (final lib in libraries) {
      nameCounts[lib.title] = (nameCounts[lib.title] ?? 0) + 1;
    }
    return nameCounts.entries.where((e) => e.value > 1).map((e) => e.key).toSet();
  }

  Widget _buildLibraryGroupedColumn(
    List<_LibraryNavRow> rows,
    dynamic t, {
    bool indent = true,
    required bool isCollapsed,
  }) {
    return Column(
      crossAxisAlignment: .start,
      children: rows.map((row) {
        return switch (row) {
          _LibraryServerHeaderRow(:final section, :final serverId, :final serverName) => _buildServerHeader(
            section,
            ServerId(serverId),
            serverName,
            t,
            indent: indent,
          ),
          _LibraryItemRow(:final section, :final library, :final showServerName) => _buildLibraryItem(
            section,
            library,
            t,
            showServerName: showServerName,
            indent: indent,
            isCollapsed: isCollapsed,
          ),
        };
      }).toList(),
    );
  }

  Widget _buildServerHeader(
    _LibraryNavSection section,
    ServerId serverId,
    String serverName,
    dynamic t, {
    bool indent = true,
  }) {
    // Resolve backend per server so the badge matches the brand. Falls back
    // to the generic `dns` icon if the client isn't registered yet (rare —
    // can happen during a profile switch before the manager rehydrates).
    final backend = context.read<MultiServerProvider>().serverManager.getClient(serverId)?.backend;
    return _buildCollapsibleHeader(
      focusKey: _serverHeaderFocusKey(section, serverId),
      icon: Symbols.dns_rounded,
      iconSize: 14,
      leading: backend == null ? null : BackendBadge(backend: backend, size: 14, color: t.textMuted),
      label: serverName,
      labelStyle: TextStyle(fontSize: 11, fontWeight: .w600, letterSpacing: 0.4, color: t.textMuted),
      verticalPadding: 6,
      isExpanded: !_collapsedServerGroupKeys.contains(_serverGroupStateKey(section, serverId)),
      onToggle: () => _toggleServerCollapse(section, serverId),
      t: t,
      indent: indent,
    );
  }

  void _toggleServerCollapse(_LibraryNavSection section, ServerId serverId) {
    final groupKey = _serverGroupStateKey(section, serverId);
    setState(() {
      if (!_collapsedServerGroupKeys.add(groupKey)) {
        _collapsedServerGroupKeys.remove(groupKey);
      }
    });
  }

  Widget _buildHiddenLibrariesHeader(int count, dynamic t, {bool indent = true}) {
    return _buildCollapsibleHeader(
      focusKey: _kHiddenLibraries,
      icon: Symbols.visibility_off_rounded,
      iconSize: 16,
      label: Translations.of(context).libraries.hiddenLibrariesCount(count: count),
      labelStyle: TextStyle(fontSize: 12, fontWeight: .w500, color: t.textMuted),
      verticalPadding: 8,
      isExpanded: _hiddenLibrariesExpanded,
      onToggle: () => setState(() => _hiddenLibrariesExpanded = !_hiddenLibrariesExpanded),
      t: t,
      indent: indent,
    );
  }

  Widget _buildCollapsibleHeader({
    required String focusKey,
    required IconData icon,
    required double iconSize,
    Widget? leading,
    required String label,
    required TextStyle labelStyle,
    required double verticalPadding,
    required bool isExpanded,
    required VoidCallback onToggle,
    required dynamic t,
    bool indent = true,
  }) {
    final isFocused = _focusTracker.isFocused(focusKey);
    final onAccent = Theme.of(context).colorScheme.onPrimary;
    final radius = BorderRadius.circular(tokens(context).radiusSm);
    // Match library-item indent: outer Padding(left: 12) + inner horizontal 17.
    // indent: false aligns this with top-level items (Home/Search) instead,
    // used when this header is itself a top-level row (flat library nav).
    return Padding(
      padding: EdgeInsets.only(left: indent ? 12 : 0),
      child: Focus(
        focusNode: _focusTracker.get(focusKey),
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey.isSelectKey) {
            onToggle();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowRight && widget.onNavigateToContent != null) {
            widget.onNavigateToContent!();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            canRequestFocus: false,
            onTap: onToggle,
            borderRadius: radius,
            child: Container(
              decoration: BoxDecoration(color: isFocused ? t.accent : null, borderRadius: radius),
              clipBehavior: Clip.hardEdge,
              child: UnconstrainedBox(
                alignment: .centerLeft,
                constrainedAxis: Axis.vertical,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: expandedWidth - 24,
                  child: Padding(
                    padding: .symmetric(vertical: verticalPadding, horizontal: 17),
                    child: Row(
                      children: [
                        leading ?? AppIcon(icon, fill: 1, size: iconSize, color: isFocused ? onAccent : t.textMuted),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            label,
                            style: isFocused ? labelStyle.copyWith(color: onAccent) : labelStyle,
                            overflow: .ellipsis,
                          ),
                        ),
                        AppIcon(
                          isExpanded ? Symbols.expand_less_rounded : Symbols.expand_more_rounded,
                          fill: 1,
                          size: 16,
                          color: isFocused ? onAccent : t.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLibraryItem(
    _LibraryNavSection section,
    MediaLibrary library,
    dynamic t, {
    bool showServerName = false,
    bool indent = true,
    required bool isCollapsed,
  }) {
    final isSelected =
        widget.selectedTab == NavigationTabId.libraries && widget.selectedLibraryKey == library.globalKey;
    final focusKey = _libraryItemFocusKey(section, library);
    final isFocused = _focusTracker.isFocused(focusKey);
    final focusNode = _focusTracker.get(focusKey);
    // BACKLOG-Y22 (2026-09-25, real device report): while collapsed on TV,
    // this row must line up with the fixed nav items above it (Home,
    // Discovery, Search, Downloads, Settings), which centre their icon via
    // `itemHorizontalPaddingForContext` and drop the outer indent entirely.
    // This row previously always used the un-collapsed padding/indent, so
    // it sat visibly to the right of every other icon while collapsed.
    //
    // Follow-up (same day, second real device report): this row's icon is
    // 18px (below), not the 22px `itemHorizontalPaddingForContext` assumes
    // by default — passing that fixed items' padding straight through
    // centred a *22px* icon's worth of space around an 18px one, landing it
    // visibly left-of-center. `iconSize: 18` here has to match the
    // `iconSize: 18` passed to `NavigationRailItem` below.
    //
    // Follow-up (2026-09-26, real device report): reduced by a quarter on
    // TV specifically (18 -> 13.5), matching the fixed nav items' own
    // quarter reduction — desktop keeps 18 unchanged.
    // Follow-up (2026-10-04, real-device report): fixed items' own TV
    // factor has since moved to 1.1875 (see `_buildNavItem` above) but this
    // constant was never updated to track it, leaving Library rows visibly
    // smaller than Home/Discovery/Search. Derive from the same factor.
    final libraryIconSize = PlatformDetector.isTV() ? 18.0 * 1.1875 : 18.0;
    final itemHorizontalPadding = itemHorizontalPaddingForContext(
      context,
      isCollapsed: isCollapsed,
      iconSize: libraryIconSize,
    );

    return Padding(
      padding: EdgeInsets.only(left: isCollapsed ? 0 : (indent ? 12 : 0)),
      child: NavigationRailItem(
        icon: _getLibraryIcon(library.kind.id),
        selectedIcon: _getLibraryIcon(library.kind.id),
        label: Column(
          crossAxisAlignment: .start,
          mainAxisSize: .min,
          children: [
            Text(
              library.title,
              style: TextStyle(
                fontSize: 13,
                // BACKLOG-C11 (Feature 31): same per-preset weight as the
                // top-level nav items above.
                fontWeight: isSelected ? t.navItemSelectedWeight as FontWeight : FontWeight.w400,
                color: isSelected ? t.text : t.textMuted,
              ),
              overflow: .ellipsis,
            ),
            if (showServerName)
              Text(
                library.serverName!,
                style: TextStyle(fontSize: 9, color: t.textMuted.withValues(alpha: 0.4)),
                overflow: .ellipsis,
              ),
          ],
        ),
        isSelected: isSelected,
        isFocused: isFocused,
        isCollapsed: isCollapsed,
        onTap: () => widget.onLibrarySelected(library.globalKey),
        focusNode: focusNode,
        borderRadius: BorderRadius.circular(tokens(context).radiusSm),
        iconSize: libraryIconSize,
        horizontalPadding: itemHorizontalPadding,
        onNavigateRight: widget.onNavigateToContent,
        railHasFocus: widget.isSidebarFocused || _isHovered,
      ),
    );
  }
}
