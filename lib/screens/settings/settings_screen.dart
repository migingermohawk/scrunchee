import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../focus/focus_memory_tracker.dart';
import '../../focus/input_mode_tracker.dart';
import '../../utils/platform_detector.dart';
import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../main_screen.dart';
import '../../mixins/mounted_set_state_mixin.dart';
import '../../mixins/refreshable.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/settings_service.dart';
import '../../widgets/centred_sliver.dart';
import '../../widgets/desktop_app_bar.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/settings_target.dart';
import 'settings_area_screen.dart';
import 'settings_registry.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with FocusableTab, MountedSetStateMixin {
  late final FocusMemoryTracker _focusTracker;

  final _searchController = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'settings_search');
  String _query = '';

  @override
  void initState() {
    super.initState();
    _focusTracker = FocusMemoryTracker(
      onFocusChanged: () {
        // ignore: no-empty-block - setState triggers rebuild to update focus styling
        setStateIfMounted(() {});
      },
      debugLabelPrefix: 'settings',
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _focusTracker.dispose();
    super.dispose();
  }

  @override
  void focusActiveTabIfReady() {
    if (InputModeTracker.isKeyboardMode(context)) {
      _focusTracker.restoreFocus(fallbackKey: settingsAreas.first.id);
    } else if (PlatformDetector.isDesktopOS()) {
      // Opened with the mouse: the search box takes focus, as in Windows' own Settings, so typing
      // searches and Down moves into the list. Nothing had focus before, so the arrow keys did
      // nothing and no focus showed (Windows feedback, 2026-11-08).
      _searchFocus.requestFocus();
    }
  }

  void _navigateToSidebar() {
    MainScreenFocusScope.of(context, listen: false)?.focusSidebar();
  }

  KeyEventResult _handleKeyEvent(FocusNode _, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _navigateToSidebar();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// UI-12: a centred column at most [settingsMaxContentWidth] wide on a wide
  /// desktop window, like every settings page; TVs keep the full width.
  Widget _centred(Widget sliver) =>
      PlatformDetector.isTV() ? sliver : CentredSliver(maxWidth: settingsMaxContentWidth, sliver: sliver);

  @override
  Widget build(BuildContext context) {
    // BACKLOG-AA98: eight areas, named for what a person is trying to do, plus a search box.
    // An area with nothing to show on this device or for this person is left out.
    final profileId = context.read<ActiveProfileProvider>().activeId;
    return Scaffold(
      body: Focus(
        onKeyEvent: _handleKeyEvent,
        child: CustomScrollView(
          primary: false,
          slivers: [
            _centred(ExcludeFocus(child: CustomAppBar(title: Text(t.settings.title), pinned: true))),
            _centred(
              SliverList(
                delegate: SliverChildListDelegate([
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    // The TV-aware field: Down and Up leave it with the remote (a plain text field
                    // kept them for the cursor, so only Back got out), Left goes to the sidebar.
                    child: FocusableTextField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      onNavigateDown: () => _searchFocus.focusInDirection(TraversalDirection.down),
                      onNavigateLeft: _navigateToSidebar,
                      decoration: InputDecoration(
                        hintText: t.settings.settingsSearchHint,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              ),
                      ),
                      onChanged: (v) => setState(() => _query = v.trim()),
                    ),
                  ),
                  if (_query.isNotEmpty) _results(context) else _areas(context, profileId),
                  const SizedBox(height: 24),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _areas(BuildContext context, String? profileId) {
    Widget group(BuildContext context) {
      final areas = settingsAreas.where((a) => a.isAvailable(context)).toList();
      return SettingsGroup(
        children: [
          for (final area in areas)
            SettingNavigationTile(
              focusNode: _focusTracker.get(area.id),
              icon: area.icon,
              title: area.title(),
              subtitle: area.description(),
              destinationBuilder: (_) =>
                  area.direct != null ? area.direct!.builder(context) : SettingsAreaScreen(area: area),
            ),
        ],
      );
    }

    if (profileId == null) return group(context);
    return SettingsBuilder(prefs: [SettingsService.scrunchManagedFieldsForProfile(profileId)], builder: group);
  }

  Widget _results(BuildContext context) {
    final hits = searchSettings(context, _query);
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(t.settings.settingsSearchNone(query: _query)),
      );
    }
    return SettingsGroup(
      children: [
        for (final hit in hits)
          if (hit.row case final row?)
            SettingNavigationTile(
              icon: hit.destination.icon,
              title: row.title(),
              subtitle: t.settings.settingsSearchResultIn(
                area: {hit.area.title(), hit.destination.title(), ?row.pageTitle?.call()}.join(' › '),
              ),
              // Opens the page at this setting (UI-18).
              destinationBuilder: SettingsTargetHost.wrap(row.title(), row.page ?? hit.destination.builder),
            )
          else
            SettingNavigationTile(
              icon: hit.destination.icon,
              title: hit.destination.title(),
              subtitle: t.settings.settingsSearchResultIn(area: hit.area.title()),
              destinationBuilder: hit.destination.builder,
            ),
      ],
    );
  }
}
