import 'package:flutter/material.dart';

import '../../i18n/strings.g.dart';
import '../../providers/theme_provider.dart';
import '../../services/settings_service.dart' hide ThemeMode;
import '../../services/settings_service.dart' as settings show ThemeMode;
import '../../theme/depth_style.dart';
import '../../theme/theme_preset.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';

/// The one Theme page (BACKLOG-AA97): three sections, one choice in each, applied at once.
/// Base Style (light or dark), Colour Style (the accent and tint), Depth Style (how raised
/// cards and panels look). The defaults are System, Plum and Auto.
class ThemeSettingsScreen extends StatelessWidget {
  const ThemeSettingsScreen({super.key});

  /// "System · Plum · Auto": what is set now, for the row that opens this page.
  static String summary(settings.ThemeMode mode, ThemePreset preset, DepthStyle depth) =>
      '${baseStyleLabel(mode)} · ${themePresetLabel(preset)} · ${depthStyleLabel(depth)}';

  static String baseStyleLabel(settings.ThemeMode mode) => switch (mode) {
    settings.ThemeMode.system => t.settings.systemTheme,
    settings.ThemeMode.light => t.settings.lightTheme,
    settings.ThemeMode.dark => t.settings.darkTheme,
    settings.ThemeMode.oled => t.settings.oledTheme,
  };

  static String depthStyleLabel(DepthStyle style) => switch (style) {
    DepthStyle.auto => t.settings.depthStyleAuto,
    DepthStyle.flat => t.settings.depthStyleFlat,
    DepthStyle.elevated => t.settings.depthStyleElevated,
    DepthStyle.glass => t.settings.depthStyleGlass,
  };

  static String _baseStyleDescription(settings.ThemeMode mode) => switch (mode) {
    settings.ThemeMode.system => t.settings.baseStyleSystemDescription,
    settings.ThemeMode.light => t.settings.baseStyleLightDescription,
    settings.ThemeMode.dark => t.settings.baseStyleDarkDescription,
    settings.ThemeMode.oled => t.settings.baseStyleOledDescription,
  };

  static String _colourStyleDescription(ThemePreset preset) => switch (preset) {
    ThemePreset.mono => t.settings.colourStyleMonoDescription,
    ThemePreset.plum => t.settings.colourStylePlumDescription,
    ThemePreset.frost => t.settings.colourStyleFrostDescription,
    ThemePreset.crimson => t.settings.colourStyleCrimsonDescription,
    ThemePreset.amber => t.settings.colourStyleAmberDescription,
  };

  static String _depthStyleDescription(DepthStyle style) => switch (style) {
    DepthStyle.auto => t.settings.depthStyleAutoHint,
    DepthStyle.flat => t.settings.depthStyleFlatDescription,
    DepthStyle.elevated => t.settings.depthStyleElevatedDescription,
    DepthStyle.glass => t.settings.depthStyleGlassDescription,
  };

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.theme),
      description: t.settings.themePageDescription,
      children: [
        SettingChoiceSection<settings.ThemeMode, settings.ThemeMode>(
          pref: SettingsService.themeMode,
          title: t.settings.baseStyle,
          description: t.settings.baseStyleDescription,
          options: [
            for (final mode in settings.ThemeMode.values)
              SettingChoiceOption(
                value: mode,
                title: baseStyleLabel(mode),
                description: _baseStyleDescription(mode),
                icon: themeModeIconFor(mode),
              ),
          ],
          decode: (v) => v,
          encode: (v) => v,
        ),
        SettingChoiceSection<ThemePreset, ThemePreset>(
          pref: SettingsService.themePreset,
          title: t.settings.colourStyle,
          description: t.settings.colourStyleDescription,
          options: [
            for (final preset in ThemePreset.values)
              SettingChoiceOption(
                value: preset,
                title: themePresetLabel(preset),
                description: _colourStyleDescription(preset),
                icon: themePresetIconFor(preset),
              ),
          ],
          decode: (v) => v,
          encode: (v) => v,
        ),
        SettingChoiceSection<DepthStyle, DepthStyle>(
          pref: SettingsService.depthStyle,
          title: t.settings.depthStyle,
          description: t.settings.depthStyleDescription,
          options: [
            for (final style in DepthStyle.values)
              SettingChoiceOption(
                value: style,
                title: depthStyleLabel(style),
                description: _depthStyleDescription(style),
                icon: depthStyleIconFor(style),
              ),
          ],
          decode: (v) => v,
          encode: (v) => v,
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}
