import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../mixins/disposable_change_notifier_mixin.dart';
import '../services/settings_service.dart' as settings;
import '../theme/depth_style.dart';
import '../theme/mono_theme.dart';
import '../theme/theme_preset.dart';
import '../widgets/app_icon.dart';

class ThemeProvider extends ChangeNotifier with DisposableChangeNotifierMixin {
  settings.SettingsService? _settingsService;
  ValueNotifier<settings.ThemeMode>? _themeModeListenable;
  settings.ThemeMode _themeMode = settings.ThemeMode.system;
  ValueNotifier<ThemePreset>? _themePresetListenable;
  ThemePreset _themePreset = ThemePreset.mono;
  ValueNotifier<DepthStyle>? _depthStyleListenable;
  DepthStyle _depthStyle = DepthStyle.auto;
  late Brightness _systemBrightness;

  ThemeProvider() {
    _systemBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    // Seed synchronously when settings are already loaded (main() initializes
    // them before runApp) so the first frame paints the persisted theme; the
    // async path below lands a microtask too late for the first build.
    final loaded = settings.SettingsService.instanceOrNull;
    if (loaded != null) {
      _themeMode = loaded.read(settings.SettingsService.themeMode);
      _themePreset = loaded.read(settings.SettingsService.themePreset);
      _depthStyle = loaded.read(settings.SettingsService.depthStyle);
    }
    _initializeSettings();
    WidgetsBinding.instance.platformDispatcher.onPlatformBrightnessChanged = _onBrightnessChanged;
  }

  void _onBrightnessChanged() {
    _systemBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    if (_themeMode == settings.ThemeMode.system) {
      safeNotifyListeners();
    }
  }

  @override
  void dispose() {
    _themeModeListenable?.removeListener(_onThemeModeSettingChanged);
    _themePresetListenable?.removeListener(_onThemePresetSettingChanged);
    _depthStyleListenable?.removeListener(_onDepthStyleSettingChanged);
    if (WidgetsBinding.instance.platformDispatcher.onPlatformBrightnessChanged == _onBrightnessChanged) {
      WidgetsBinding.instance.platformDispatcher.onPlatformBrightnessChanged = null;
    }
    super.dispose();
  }

  Future<void> _initializeSettings() async {
    final service = await settings.SettingsService.getInstance();
    if (_settingsService == service &&
        _themeModeListenable != null &&
        _themePresetListenable != null &&
        _depthStyleListenable != null) {
      _syncThemeMode(service.read(settings.SettingsService.themeMode));
      _syncThemePreset(service.read(settings.SettingsService.themePreset));
      _syncDepthStyle(service.read(settings.SettingsService.depthStyle));
      return;
    }

    _themeModeListenable?.removeListener(_onThemeModeSettingChanged);
    _themePresetListenable?.removeListener(_onThemePresetSettingChanged);
    _depthStyleListenable?.removeListener(_onDepthStyleSettingChanged);
    _settingsService = service;
    _themeModeListenable = service.listenable(settings.SettingsService.themeMode)
      ..addListener(_onThemeModeSettingChanged);
    _themePresetListenable = service.listenable(settings.SettingsService.themePreset)
      ..addListener(_onThemePresetSettingChanged);
    _depthStyleListenable = service.listenable(settings.SettingsService.depthStyle)
      ..addListener(_onDepthStyleSettingChanged);
    _syncThemeMode(_themeModeListenable!.value);
    _syncThemePreset(_themePresetListenable!.value);
    _syncDepthStyle(_depthStyleListenable!.value);
  }

  void _onThemeModeSettingChanged() {
    final listenable = _themeModeListenable;
    if (listenable == null) return;
    _syncThemeMode(listenable.value);
  }

  void _onThemePresetSettingChanged() {
    final listenable = _themePresetListenable;
    if (listenable == null) return;
    _syncThemePreset(listenable.value);
  }

  void _onDepthStyleSettingChanged() {
    final listenable = _depthStyleListenable;
    if (listenable == null) return;
    _syncDepthStyle(listenable.value);
  }

  void _syncThemeMode(settings.ThemeMode mode, {bool forceNotify = false}) {
    final changed = _applyThemeMode(mode);
    if (changed || forceNotify) safeNotifyListeners();
  }

  void _syncThemePreset(ThemePreset preset, {bool forceNotify = false}) {
    final changed = _applyThemePreset(preset);
    if (changed || forceNotify) safeNotifyListeners();
  }

  void _syncDepthStyle(DepthStyle depthStyle, {bool forceNotify = false}) {
    final changed = _applyDepthStyle(depthStyle);
    if (changed || forceNotify) safeNotifyListeners();
  }

  bool _applyThemeMode(settings.ThemeMode mode) {
    final changed = _themeMode != mode;
    _themeMode = mode;
    _updateSplashTheme(mode);
    return changed;
  }

  bool _applyThemePreset(ThemePreset preset) {
    final changed = _themePreset != preset;
    _themePreset = preset;
    // AppIconDefaults is a global static (no BuildContext), so it can't be
    // threaded through ThemeData/MonoTokens like the rest of the preset —
    // update it directly here whenever the preset changes.
    final iconDefaults = iconDefaultsForPreset(preset);
    AppIconDefaults.update(fill: iconDefaults.fill, weight: iconDefaults.weight);
    return changed;
  }

  bool _applyDepthStyle(DepthStyle depthStyle) {
    final changed = _depthStyle != depthStyle;
    _depthStyle = depthStyle;
    return changed;
  }

  settings.ThemeMode get themeMode => _themeMode;
  ThemePreset get themePreset => _themePreset;
  DepthStyle get depthStyle => _depthStyle;

  ThemeData get lightTheme => monoTheme(dark: false, preset: _themePreset, depthStyle: _depthStyle);
  ThemeData get darkTheme {
    if (_themeMode == settings.ThemeMode.oled) {
      return monoTheme(dark: true, oled: true, preset: _themePreset, depthStyle: _depthStyle);
    }
    return monoTheme(dark: true, preset: _themePreset, depthStyle: _depthStyle);
  }

  ThemeMode get materialThemeMode {
    switch (_themeMode) {
      case settings.ThemeMode.light:
        return ThemeMode.light;
      case settings.ThemeMode.dark:
        return ThemeMode.dark;
      case settings.ThemeMode.oled:
        return ThemeMode.dark;
      case settings.ThemeMode.system:
        return ThemeMode.system;
    }
  }

  bool get isDarkMode {
    switch (_themeMode) {
      case settings.ThemeMode.light:
        return false;
      case settings.ThemeMode.dark:
        return true;
      case settings.ThemeMode.oled:
        return true;
      case settings.ThemeMode.system:
        return _systemBrightness == Brightness.dark;
    }
  }

  static const _themeChannel = MethodChannel('com.scrunchee/theme');

  Future<void> setThemeMode(settings.ThemeMode mode) async {
    if (_themeMode == mode) return;
    final service = _settingsService ?? await settings.SettingsService.getInstance();
    await service.write(settings.SettingsService.themeMode, mode);
    if (_themeModeListenable == null) _syncThemeMode(mode);
  }

  Future<void> setThemePreset(ThemePreset preset) async {
    if (_themePreset == preset) return;
    final service = _settingsService ?? await settings.SettingsService.getInstance();
    await service.write(settings.SettingsService.themePreset, preset);
    if (_themePresetListenable == null) _syncThemePreset(preset);
  }

  Future<void> setDepthStyle(DepthStyle depthStyle) async {
    if (_depthStyle == depthStyle) return;
    final service = _settingsService ?? await settings.SettingsService.getInstance();
    await service.write(settings.SettingsService.depthStyle, depthStyle);
    if (_depthStyleListenable == null) _syncDepthStyle(depthStyle);
  }

  Future<void> reload() async {
    await _initializeSettings();
    final service = _settingsService;
    if (service != null) {
      // Apply all three silently, then notify exactly once — matches the
      // pre-existing single-notification contract for a reload, even though
      // independent settings are being re-read.
      _applyThemeMode(service.read(settings.SettingsService.themeMode));
      _applyThemePreset(service.read(settings.SettingsService.themePreset));
      _applyDepthStyle(service.read(settings.SettingsService.depthStyle));
      safeNotifyListeners();
    }
  }

  void _updateSplashTheme(settings.ThemeMode mode) {
    if (!Platform.isAndroid) return;
    final name = switch (mode) {
      settings.ThemeMode.dark => 'dark',
      settings.ThemeMode.oled => 'oled',
      settings.ThemeMode.light => 'light',
      settings.ThemeMode.system => 'system',
    };
    _themeChannel.invokeMethod('setSplashTheme', {'mode': name});
  }

  String get themeModeDisplayName {
    switch (_themeMode) {
      case settings.ThemeMode.light:
        return 'Light';
      case settings.ThemeMode.dark:
        return 'Dark';
      case settings.ThemeMode.oled:
        return 'OLED';
      case settings.ThemeMode.system:
        return 'System';
    }
  }

  IconData get themeModeIcon => themeModeIconFor(_themeMode);

  String get themePresetDisplayName => themePresetLabel(_themePreset);

  IconData get themePresetIcon => themePresetIconFor(_themePreset);

  IconData get depthStyleIcon => depthStyleIconFor(_depthStyle);
}

/// Display labels deliberately avoid the trademarked names (Apple TV,
/// Netflix, Plex) these presets were originally modeled on — named instead
/// for each preset's actual visual identity (frosted-glass material, red
/// accent, gold/amber accent) to avoid implying endorsement/affiliation.
String themePresetLabel(ThemePreset preset) {
  switch (preset) {
    case ThemePreset.mono:
      return 'Mono';
    case ThemePreset.plum:
      return 'Plum';
    case ThemePreset.frost:
      return 'Frost';
    case ThemePreset.crimson:
      return 'Crimson';
    case ThemePreset.amber:
      return 'Amber';
  }
}

/// The icon for each choice on the Theme page; also used for the current choice by
/// [ThemeProvider] (one place, so a row and its option always show the same icon).
IconData themeModeIconFor(settings.ThemeMode mode) {
  switch (mode) {
    case settings.ThemeMode.light:
      return Symbols.light_mode_rounded;
    case settings.ThemeMode.dark:
      return Symbols.dark_mode_rounded;
    case settings.ThemeMode.oled:
      return Symbols.contrast_rounded;
    case settings.ThemeMode.system:
      return Symbols.brightness_auto_rounded;
  }
}

IconData themePresetIconFor(ThemePreset preset) {
  switch (preset) {
    case ThemePreset.mono:
      return Symbols.palette_rounded;
    case ThemePreset.plum:
      return Symbols.local_florist_rounded;
    case ThemePreset.frost:
      return Symbols.blur_on_rounded;
    case ThemePreset.crimson:
      return Symbols.movie_rounded;
    case ThemePreset.amber:
      return Symbols.play_circle_rounded;
  }
}

IconData depthStyleIconFor(DepthStyle style) {
  switch (style) {
    case DepthStyle.auto:
      return Symbols.auto_awesome_rounded;
    case DepthStyle.flat:
      return Symbols.crop_square_rounded;
    case DepthStyle.elevated:
      return Symbols.layers_rounded;
    case DepthStyle.glass:
      return Symbols.blur_on_rounded;
  }
}
