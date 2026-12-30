import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../navigation/content_pages.dart';
import '../../navigation/navigation_tabs.dart';
import '../../providers/libraries_provider.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/navigation_style.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/search/search_page_settings.dart';
import '../../services/settings_service.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/library_management_sheet.dart';
import '../../widgets/library_tab_order_sheet.dart';
import '../../widgets/main_nav_tab_order_sheet.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';

/// AB30: the name of a choice of rows for the empty Search page.
String emptySearchRowsLabel(EmptySearchRows rows) => switch (rows) {
  EmptySearchRows.both => t.settings.emptySearchRowsBoth,
  EmptySearchRows.library => t.settings.emptySearchRowsLibrary,
  EmptySearchRows.trending => t.settings.emptySearchRowsTrending,
  EmptySearchRows.none => t.settings.emptySearchRowsNone,
};

class AppearanceNavigationSettingsScreen extends StatelessWidget {
  const AppearanceNavigationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hasLibraries = context.select<LibrariesProvider, bool>((p) => p.libraries.isNotEmpty);
    return SettingsPage(
      title: Text(t.settings.navigation),
      children: [
        SettingsGroup(
          children: [
            _startupSectionSelector(),
            // BACKLOG-C14: reorder Libraries/Live TV/Discovery/Search/
            // Downloads — Home and Settings are fixed anchors and never
            // appear in this sheet.
            PluginGatedSetting(
              fieldName: ScrunchManagedField.mainNavTabOrder,
              builder: (context) => SettingNavigationTile(
                icon: Symbols.reorder_rounded,
                title: t.settings.reorderNavTabs,
                subtitle: t.settings.reorderNavTabsDescription,
                onTap: () => showMainNavTabOrderSheet(context),
              ),
            ),
            if (Platform.isAndroid || PlatformDetector.isDesktopOS())
              SettingSwitchTile(
                pref: SettingsService.forceTvMode,
                icon: Symbols.tv_rounded,
                title: t.settings.forceTvMode,
                subtitle: t.settings.forceTvModeDescription,
                onAfterWrite: (value) {
                  TvDetectionService.setForceTVSync(value);
                  restartApp(context);
                },
              ),
            PluginGatedSetting(
              fieldName: ScrunchManagedField.keepNavOnContentPages,
              builder: (context) => SettingSwitchTile(
                pref: ContentPagesInTab.prefFor(context.read<ActiveProfileProvider>().activeId),
                icon: Symbols.view_sidebar_rounded,
                title: t.settings.keepNavOnContentPages,
                subtitle: t.settings.keepNavOnContentPagesDescription,
              ),
            ),
            if (PlatformDetector.shouldUseSideNavigation(context))
              SettingSwitchTile(
                pref: SettingsService.alwaysKeepSidebarOpen,
                icon: Symbols.dock_to_left_rounded,
                title: t.settings.alwaysKeepSidebarOpen,
                subtitle: t.settings.alwaysKeepSidebarOpenDescription,
              ),
            if (PlatformDetector.shouldUseSideNavigation(context))
              PluginGatedSetting(
                fieldName: ScrunchManagedField.navigationStyle,
                builder: (context) => _navigationStyleSelector(context),
              ),
            if (PlatformDetector.shouldUseSideNavigation(context))
              SettingSwitchTile(
                pref: SettingsService.groupLibrariesByServer,
                icon: Symbols.dns_rounded,
                title: t.settings.groupLibrariesByServer,
                subtitle: t.settings.groupLibrariesByServerDescription,
              ),
            SettingSwitchTile(
              pref: SettingsService.flatLibraryNavigation,
              icon: Symbols.view_list_rounded,
              title: t.settings.flatLibraryNavigation,
              subtitle: t.settings.flatLibraryNavigationDescription,
            ),
            // BACKLOG-I4 (2026-09-13): moved off the top-level Settings hub
            // into here — thematically a navigation/browsing concern, and
            // sits naturally next to the Library Tab Settings tile below
            // (that tile's own doc explains the sheet this opens).
            if (hasLibraries)
              SettingNavigationTile(
                icon: Symbols.video_library_rounded,
                title: t.libraries.manageLibraries,
                subtitle: t.settings.manageLibrariesDescription,
                onTap: () => showLibraryManagementSheet(context),
              ),
            // Settings-menu audit (2026-09-08): previously only reachable
            // via an icon-only tune button buried inside the Manage
            // Libraries bottom sheet — a completely different interaction
            // model from every other setting in the app, with no path
            // through the normal Settings tree at all. This tile opens the
            // exact same sheet (global mode — no libraryGlobalKey), just
            // reachable from where a user would actually look.
            // BACKLOG-Y38: the General default/per-user order this gates
            // only ever feeds the global `libraryTabOrder` pref/this
            // profile's own synced override — a per-library override set
            // directly in this sheet always wins regardless, so this tile
            // itself stays reachable (and the sheet itself stays
            // ungated) even while the plugin manages the synced layer
            // beneath it.
            PluginGatedSetting(
              fieldName: ScrunchManagedField.libraryTabOrder,
              builder: (context) => SettingNavigationTile(
                icon: Symbols.tune_rounded,
                title: t.libraries.libraryTabSettings,
                subtitle: t.settings.libraryTabSettingsDescription,
                onTap: () => showLibraryTabOrderSheet(context),
              ),
            ),
            if (PlatformDetector.shouldUseSideNavigation(context))
              SettingSwitchTile(
                pref: SettingsService.showHiddenLibrariesSection,
                icon: Symbols.visibility_rounded,
                title: t.settings.showHiddenLibrariesSection,
                subtitle: t.settings.showHiddenLibrariesSectionDescription,
              ),
            if (!PlatformDetector.shouldUseSideNavigation(context))
              SettingSwitchTile(
                pref: SettingsService.showNavBarLabels,
                icon: Symbols.label_rounded,
                title: t.settings.showNavBarLabels,
                subtitle: t.settings.showNavBarLabelsDescription,
              ),
            SettingSwitchTile(
              pref: SettingsService.showUnwatchedCount,
              icon: Symbols.counter_1_rounded,
              title: t.settings.showUnwatchedCount,
              subtitle: t.settings.showUnwatchedCountDescription,
            ),
          ],
        ),
        SettingsGroup(
          title: t.common.search,
          children: [
            PluginGatedSetting(
              fieldName: ScrunchManagedField.searchRows,
              builder: (context) => SettingSelectionTile<EmptySearchRows, EmptySearchRows>(
                pref: SearchPageSettings.rowsPref(context.read<ActiveProfileProvider>().activeId),
                icon: Symbols.search_rounded,
                title: t.settings.emptySearchRows,
                subtitleBuilder: emptySearchRowsLabel,
                options: [
                  for (final rows in EmptySearchRows.values)
                    DialogOption(value: rows, title: emptySearchRowsLabel(rows)),
                ],
                decode: (v) => v,
                encode: (v) => v,
              ),
            ),
            PluginGatedSetting(
              fieldName: ScrunchManagedField.recentSearches,
              builder: (context) {
                final profileId = context.read<ActiveProfileProvider>().activeId;
                return SettingSwitchTile(
                  pref: SearchPageSettings.recentPref(profileId),
                  icon: Symbols.history_rounded,
                  title: t.settings.keepRecentSearches,
                  subtitle: t.settings.keepRecentSearchesDescription,
                  onAfterWrite: (on) => on ? null : SearchPageSettings.clearRecent(profileId),
                );
              },
            ),
          ],
        ),
        // TV only: the clock switch in its own section, and its 24-hour option in a second one while it is on.
        if (PlatformDetector.isTV())
          SettingsBuilder(
            prefs: [SettingsService.clockEnabled],
            builder: (context) => SwitchWithOptions(
              title: t.settings.clockSection,
              description: t.settings.clockSectionDescription,
              switchRow: PluginGatedSetting(
                fieldName: ScrunchManagedField.clock,
                builder: (context) => SettingSwitchTile(
                  pref: SettingsService.clockEnabled,
                  icon: Symbols.schedule_rounded,
                  title: t.settings.clock,
                  subtitle: t.settings.clockDescription,
                ),
              ),
              optionsVisible: context.settingsRead(SettingsService.clockEnabled),
              optionsTitle: t.settings.clockOptions,
              optionsDescription: t.settings.clockOptionsDescription,
              options: [
                PluginGatedSetting(
                  fieldName: ScrunchManagedField.clock,
                  builder: (context) => SettingSwitchTile(
                    pref: SettingsService.clockUse24Hour,
                    icon: Symbols.schedule_rounded,
                    title: t.settings.clock24Hour,
                    subtitle: t.settings.clock24HourDescription,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // Sections offered as a startup destination, in display order. Live TV is
  // always listed; if no server provides it, startup falls back to Home.
  static const _startupSectionOptions = [
    NavigationTabId.discover,
    NavigationTabId.discovery,
    NavigationTabId.libraries,
    NavigationTabId.liveTv,
    NavigationTabId.search,
  ];

  String _startupSectionLabel(NavigationTabId id) => allNavigationTabs.firstWhere((t) => t.id == id).getLabel();

  Widget _startupSectionSelector() => SettingSelectionTile<NavigationTabId, NavigationTabId>(
    pref: SettingsService.startupSection,
    icon: Symbols.start_rounded,
    title: t.settings.startupSection,
    subtitleBuilder: _startupSectionLabel,
    options: _startupSectionOptions.map((id) => DialogOption(value: id, title: _startupSectionLabel(id))).toList(),
    decode: (v) => v,
    encode: (v) => v,
  );

  // BACKLOG-AA53: the desktop/TV sidebar's look (per profile, plugin-managed).
  Widget _navigationStyleSelector(BuildContext context) {
    final profileId = context.read<ActiveProfileProvider>().activeId;
    String label(NavigationStyle style) => switch (style) {
      NavigationStyle.faded => t.settings.navigationStyleFaded,
      NavigationStyle.solid => t.settings.navigationStyleSolid,
    };
    return SettingSelectionTile<NavigationStyle, NavigationStyle>(
      pref: NavigationStyles.prefFor(profileId),
      icon: Symbols.gradient_rounded,
      title: t.settings.navigationStyle,
      subtitleBuilder: label,
      options: [for (final style in NavigationStyle.values) DialogOption(value: style, title: label(style))],
      decode: (v) => v,
      encode: (v) => v,
    );
  }
}
