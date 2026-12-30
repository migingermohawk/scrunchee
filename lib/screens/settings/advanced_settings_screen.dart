import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/keyboard_shortcuts_service.dart';
import '../../services/settings_service.dart' as settings;
import '../../utils/dialogs.dart';
import '../../utils/platform_detector.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'about_screen.dart';
import 'backup_settings_screen.dart';
import 'logs_screen.dart';

/// Extracted from the main Settings screen (BACKLOG-I1) — see
/// `ConnectionsSettingsScreen`'s doc comment for the rationale.
class AdvancedSettingsScreen extends StatefulWidget {
  const AdvancedSettingsScreen({super.key});

  @override
  State<AdvancedSettingsScreen> createState() => _AdvancedSettingsScreenState();
}

class _AdvancedSettingsScreenState extends State<AdvancedSettingsScreen> {
  KeyboardShortcutsService? _keyboardService;

  settings.SettingsService get _settingsService => settings.SettingsService.instance;

  @override
  void initState() {
    super.initState();
    if (KeyboardShortcutsService.isPlatformSupported()) {
      KeyboardShortcutsService.getInstance().then((s) {
        if (mounted) _keyboardService = s;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.advanced),
      description: t.settings.areaAdvancedDescription,
      children: [
        SettingsGroup(
          children: [
            SettingSwitchTile(
              pref: settings.SettingsService.enableDebugLogging,
              icon: Symbols.bug_report_rounded,
              title: t.settings.debugLogging,
              subtitle: t.settings.debugLoggingDescription,
            ),
            SettingNavigationTile(
              icon: Symbols.article_rounded,
              title: t.settings.viewLogs,
              subtitle: t.settings.viewLogsDescription,
              destinationBuilder: (context) => const LogsScreen(),
            ),
            ListTile(
              leading: const AppIcon(Symbols.cleaning_services_rounded, fill: 1),
              title: Text(t.settings.clearCache),
              subtitle: Text(t.settings.clearCacheDescription),
              trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
              onTap: () => _showClearCacheDialog(),
            ),
            ListTile(
              leading: const AppIcon(Symbols.restore_rounded, fill: 1),
              title: Text(t.settings.resetSettings),
              subtitle: Text(t.settings.resetSettingsDescription),
              trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
              onTap: () => _showResetSettingsDialog(),
            ),
            // BACKLOG-I4 (2026-09-13): moved off the top-level Settings hub
            // — a settings/data-management concern, natural next to Reset
            // Settings above. Same visibility gate as before (hidden on
            // Android TV/tvOS, which have no document picker; desktop in
            // force-TV mode keeps it since FilePickerService works there).
            if (!PlatformDetector.isTV() || PlatformDetector.isDesktopOS())
              SettingNavigationTile(
                icon: Symbols.upload_rounded,
                title: t.settings.backup,
                subtitle: t.settings.backupHubDescription,
                destinationBuilder: (_) => const BackupSettingsScreen(),
              ),
            SettingNavigationTile(
              icon: Symbols.info_rounded,
              title: t.settings.about,
              subtitle: t.settings.aboutDescription,
              destinationBuilder: (_) => AboutScreen(),
            ),
            if (kDebugMode)
              ListTile(
                leading: const AppIcon(Symbols.timer_rounded, fill: 1),
                title: const Text('Test ANR'),
                subtitle: const Text('Block the main thread for 10 seconds'),
                trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                onTap: () {
                  showSnackBar(context, 'Blocking main thread...');
                  final end = DateTime.now().add(const Duration(seconds: 10));
                  while (DateTime.now().isBefore(end)) {}
                },
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _showClearCacheDialog() async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.settings.clearCache,
      message: t.settings.clearCacheDescription,
      confirmText: t.common.clear,
    );
    if (!confirmed) return;
    await _settingsService.clearCache();
    if (mounted) showSuccessSnackBar(context, t.settings.clearCacheSuccess);
  }

  Future<void> _showResetSettingsDialog() async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.settings.resetSettings,
      message: t.settings.resetSettingsDescription,
      confirmText: t.common.reset,
      isDestructive: true,
    );
    if (!confirmed) return;
    await _settingsService.resetAllSettings();
    await _keyboardService?.resetToDefaults();
    if (mounted) showSuccessSnackBar(context, t.settings.resetSettingsSuccess);
  }
}
