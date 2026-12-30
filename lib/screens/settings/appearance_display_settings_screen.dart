import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focus_pop_out_size.dart';
import '../../i18n/strings.g.dart';
import '../../providers/multi_server_provider.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/row_item_limit.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart' hide ThemeMode;
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';

class AppearanceDisplaySettingsScreen extends StatelessWidget {
  const AppearanceDisplaySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Settings-menu audit (2026-09-08): this screen was the largest single
    // "grab bag" found — 11+ unrelated settings in one undifferentiated
    // list, despite SettingsSectionHeader already existing and being used
    // elsewhere (home_row_order_screen.dart). Split into three labeled
    // clusters; no navigation depth added, still one screen.
    return SettingsPage(
      title: Text(t.settings.display),
      children: [
        SettingsSection(
          title: t.settings.displayGroupLanguage,
          description: t.settings.displayGroupLanguageDescription,
          children: [_languageSelector(context)],
        ),
        SettingsSectionHeader(t.settings.displayGroupCardsLayout),
        SettingsGroup(
          children: [
            _densitySelector(),
            _rowDensitySelector(),
            PluginGatedSetting(
              fieldName: ScrunchManagedField.rowItemLimit,
              builder: (context) => _rowItemLimitSelector(context),
            ),
            _viewModeSelector(),
            _episodePosterModeSelector(),
            // 2026-09-19 (user request): hidden from Settings — the
            // full-bleed/square card look read as visually inconsistent with
            // the rest of the app. SettingsService.tvFullCardLayout itself is
            // left in place (defaultValue: false, unreachable to change now)
            // rather than removed outright — it's read from ~12 call sites
            // across TV screens, all of which stay correct reading the
            // always-false default; removing the pref itself would mean
            // touching every one of those for no behavior change.
            // Desktop uses the same focus look as TV (Feature 53), so the switch is
            // offered there too (Windows test feedback, 2026-10-23: no way to turn it off).
            if (PlatformDetector.isTV() || PlatformDetector.isDesktopOS())
              PluginGatedSetting(
                fieldName: ScrunchManagedField.focusGlow,
                builder: (context) => SettingSwitchTile(
                  pref: SettingsService.focusGlow,
                  icon: Symbols.lightbulb_rounded,
                  title: t.settings.focusGlow,
                  subtitle: t.settings.focusGlowDescription,
                ),
              ),
            SettingSwitchTile(
              pref: SettingsService.showEpisodeNumberOnCards,
              icon: Symbols.tag_rounded,
              title: t.settings.showEpisodeNumberOnCards,
              subtitle: t.settings.showEpisodeNumberOnCardsDescription,
            ),
            if (!PlatformDetector.isTV())
              SettingSwitchTile(
                pref: SettingsService.showSeasonPostersOnTabs,
                icon: Symbols.image_rounded,
                title: t.settings.showSeasonPostersOnTabs,
                subtitle: t.settings.showSeasonPostersOnTabsDescription,
              ),
          ],
        ),
        // TV and desktop: the pop-out switch, and how much it grows while it is on (Feature 75; phones
        // only show focus with a keyboard or mouse, and keep Small).
        if (PlatformDetector.isTV() || PlatformDetector.isDesktopOS()) const FocusPopOutSettings(),
        SettingsBuilder(
          prefs: [SettingsService.splashScreenEnabled],
          builder: (context) => SwitchWithOptions(
            title: t.settings.displayGroupStartup,
            description: t.settings.displayGroupStartupDescription,
            switchRow: PluginGatedSetting(
              fieldName: ScrunchManagedField.splashScreen,
              builder: (context) => SettingSwitchTile(
                pref: SettingsService.splashScreenEnabled,
                icon: Symbols.animation_rounded,
                title: t.settings.splashScreen,
                subtitle: t.settings.splashScreenDescription,
              ),
            ),
            optionsVisible: context.settingsRead(SettingsService.splashScreenEnabled),
            optionsTitle: t.settings.splashScreenOptions,
            optionsDescription: t.settings.splashScreenOptionsDescription,
            options: [
              PluginGatedSetting(
                fieldName: ScrunchManagedField.splashScreen,
                builder: (context) => SettingNumberTile(
                  pref: SettingsService.splashScreenDurationSeconds,
                  icon: Symbols.timer_rounded,
                  title: t.settings.splashScreenDuration,
                  subtitleBuilder: (v) => t.settings.splashScreenDurationSeconds(seconds: v),
                  labelText: t.settings.splashScreenDuration,
                  suffixText: 's',
                  min: 0,
                  max: 5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// One row that opens the Theme page (BACKLOG-AA97); its subtitle says what is set now.

  Widget _languageSelector(BuildContext context) {
    return ListTile(
      leading: const AppIcon(Symbols.language_rounded, fill: 1),
      title: Text(t.settings.language),
      subtitle: Text(_getLanguageDisplayName(LocaleSettings.currentLocale)),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: () async {
        final value = await showSelectionDialog<AppLocale>(
          context: context,
          title: t.settings.language,
          options: AppLocale.values
              .map((locale) => DialogOption(value: locale, title: _getLanguageDisplayName(locale)))
              .toList(),
          currentValue: LocaleSettings.currentLocale,
        );
        if (value != null) {
          await SettingsService.instance.write(SettingsService.appLocale, value);
          unawaited(LocaleSettings.setLocale(value));
          if (context.mounted) {
            context.read<MultiServerProvider>().serverManager.updatePlexLanguage(value.languageCode);
          }
          if (context.mounted) restartApp(context);
        }
      },
    );
  }

  // A value row (BACKLOG-AA98): what is set now as the subtitle, the slider only inside the popup.
  Widget _densitySelector() => SettingNumberTile(
    pref: SettingsService.libraryDensity,
    icon: Symbols.grid_view_rounded,
    title: t.settings.libraryDensity,
    description: t.settings.libraryDensityDescription,
    subtitleBuilder: (v) => t.settings.stepValue(value: v, max: 5),
    labelText: t.settings.libraryDensity,
    suffixText: '',
    min: 1,
    max: 5,
    minLabel: t.settings.compact,
    maxLabel: t.settings.comfortable,
  );

  // BACKLOG-AA39: titles per row, for every row in the app (per profile,
  // plugin-managed).
  Widget _rowItemLimitSelector(BuildContext context) {
    final profileId = context.read<ActiveProfileProvider>().activeId;
    String label(int count) => t.settings.rowItemLimitValue(count: count);
    return SettingSelectionTile<int, int>(
      pref: RowItemLimit.prefFor(profileId),
      icon: Symbols.view_week_rounded,
      title: t.settings.rowItemLimit,
      subtitleBuilder: label,
      options: [for (final count in RowItemLimit.choices) DialogOption(value: count, title: label(count))],
      decode: RowItemLimit.normalize,
      encode: (v) => v,
    );
  }

  // BACKLOG-Y33 follow-up (2026-10-04, explicit user direction): separate
  // from [_densitySelector] (grid views only) — this one controls every TV
  // rail's own card count instead. Default (3) deliberately matches the
  // rail's pre-existing fixed size, so leaving this untouched changes
  // nothing — see SettingsService.rowDensity's own doc.
  Widget _rowDensitySelector() => SettingNumberTile(
    pref: SettingsService.rowDensity,
    icon: Symbols.view_carousel_rounded,
    title: t.settings.rowDensity,
    description: t.settings.rowDensityDescription,
    subtitleBuilder: (v) => t.settings.stepValue(value: v, max: 5),
    labelText: t.settings.rowDensity,
    suffixText: '',
    min: 1,
    max: 5,
    minLabel: t.settings.compact,
    maxLabel: t.settings.comfortable,
  );

  Widget _viewModeSelector() => SettingSelectionTile<ViewMode, ViewMode>(
    pref: SettingsService.viewMode,
    icon: Symbols.view_list_rounded,
    title: t.settings.viewMode,
    options: [
      DialogOption(value: ViewMode.grid, title: t.settings.gridView),
      DialogOption(value: ViewMode.list, title: t.settings.listView),
    ],
    decode: (v) => v,
    encode: (v) => v,
  );

  Widget _episodePosterModeSelector() => SettingSelectionTile<EpisodePosterMode, EpisodePosterMode>(
    pref: SettingsService.episodePosterMode,
    icon: Symbols.image_rounded,
    title: t.settings.episodePosterMode,
    options: [
      DialogOption(value: EpisodePosterMode.seriesPoster, title: t.settings.seriesPoster),
      DialogOption(value: EpisodePosterMode.seasonPoster, title: t.settings.seasonPoster),
      DialogOption(value: EpisodePosterMode.episodeThumbnail, title: t.settings.episodeThumbnail),
    ],
    decode: (v) => v,
    encode: (v) => v,
  );

  String _getLanguageDisplayName(AppLocale locale) {
    switch (locale) {
      case AppLocale.en:
        return 'English';
      case AppLocale.sv:
        return 'Svenska';
      case AppLocale.fr:
        return 'Français';
      case AppLocale.it:
        return 'Italiano';
      case AppLocale.nl:
        return 'Nederlands';
      case AppLocale.de:
        return 'Deutsch';
      case AppLocale.zh:
        return '中文';
      case AppLocale.ko:
        return '한국어';
      case AppLocale.es:
        return 'Español';
      case AppLocale.pt:
        return 'Português';
      case AppLocale.ja:
        return '日本語';
      case AppLocale.ru:
        return 'Русский';
      case AppLocale.pl:
        return 'Polski';
      case AppLocale.da:
        return 'Dansk';
      case AppLocale.nb:
        return 'Norsk bokmål';
      case AppLocale.bg:
        return 'Български';
    }
  }
}

/// The name of a Focus pop-out size, as Settings and the Managed by Scrunchee Plugin page show it.
String focusPopOutSizeLabel(FocusPopOutSize size) => switch (size) {
  FocusPopOutSize.small => t.settings.focusPopOutSmall,
  FocusPopOutSize.medium => t.settings.focusPopOutMedium,
  FocusPopOutSize.large => t.settings.focusPopOutLarge,
};

/// Focus pop-out on TV and desktop: the switch, and how much a poster grows while it is on (Feature
/// 75; phones only show focus with a keyboard or mouse, and keep Small).
class FocusPopOutSettings extends StatelessWidget {
  const FocusPopOutSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: [SettingsService.focusPopOut],
      builder: (context) => SwitchWithOptions(
        title: t.settings.focusPopOutSection,
        description: t.settings.focusPopOutSectionDescription,
        switchRow: PluginGatedSetting(
          fieldName: ScrunchManagedField.focusPopOut,
          builder: (context) => SettingSwitchTile(
            pref: SettingsService.focusPopOut,
            icon: Symbols.zoom_in_map_rounded,
            title: t.settings.focusPopOut,
            subtitle: t.settings.focusPopOutDescription,
          ),
        ),
        optionsVisible: context.settingsRead(SettingsService.focusPopOut),
        optionsTitle: t.settings.focusPopOutOptions,
        optionsDescription: t.settings.focusPopOutOptionsDescription,
        options: [
          PluginGatedSetting(
            fieldName: ScrunchManagedField.focusPopOut,
            builder: (context) => SettingSelectionTile<FocusPopOutSize, FocusPopOutSize>(
              pref: SettingsService.focusPopOutSize,
              icon: Symbols.zoom_in_map_rounded,
              title: t.settings.focusPopOutSize,
              subtitleBuilder: focusPopOutSizeLabel,
              options: [
                for (final size in FocusPopOutSize.values) DialogOption(value: size, title: focusPopOutSizeLabel(size)),
              ],
              decode: (v) => v,
              encode: (v) => v,
            ),
          ),
        ],
      ),
    );
  }
}
