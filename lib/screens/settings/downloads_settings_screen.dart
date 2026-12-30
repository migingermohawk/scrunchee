import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../services/download_storage_service.dart';
import '../../services/file_picker_service.dart';
import '../../services/saf_storage_service.dart';
import '../../services/settings_service.dart' as settings;
import '../../profiles/active_profile_provider.dart';
import '../../services/base_shared_preferences_service.dart';
import '../../services/downloads_availability.dart';
import '../../services/scrunch_sync_service.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../utils/platform_detector.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/app_popup.dart';

/// Extracted from the main Settings screen (BACKLOG-I1) — see
/// `ConnectionsSettingsScreen`'s doc comment for the rationale.
class DownloadsSettingsScreen extends StatefulWidget {
  const DownloadsSettingsScreen({super.key});

  @override
  State<DownloadsSettingsScreen> createState() => _DownloadsSettingsScreenState();
}

class _DownloadsSettingsScreenState extends State<DownloadsSettingsScreen> {
  settings.SettingsService get _settingsService => settings.SettingsService.instance;

  @override
  Widget build(BuildContext context) {
    final profileId = context.watch<ActiveProfileProvider>().activeId;
    final enabledPref = DownloadsAvailability.prefFor(profileId);
    return SettingsBuilder(
      prefs: [enabledPref],
      builder: (context) => _buildPage(context, enabledPref, context.settingsRead(enabledPref)),
    );
  }

  Widget _buildPage(BuildContext context, BoolPref enabledPref, bool downloadsOn) {
    final storageService = DownloadStorageService.instance;
    final isCustom = storageService.isUsingCustomPath();
    return SettingsPage(
      title: Text(t.settings.downloads),
      children: [
        // Feature 65 (BACKLOG-AA93): whether downloading to this device is
        // offered at all; the plugin can set it per kind of device (then this
        // is hidden unless overridden under Managed by plugin).
        PluginGatedSetting(
          fieldName: ScrunchManagedField.downloadsByDevice,
          builder: (context) => SettingsGroup(
            children: [
              SettingSwitchTile(
                pref: enabledPref,
                icon: Symbols.download_rounded,
                title: t.settings.downloadsOnThisDevice,
                subtitle: t.settings.downloadsOnThisDeviceDescription,
              ),
            ],
          ),
        ),
        if (downloadsOn)
          SettingsGroup(
            children: [
              FutureBuilder<String>(
                future: storageService.getCurrentDownloadPathDisplay(),
                builder: (context, snapshot) {
                  final currentPath = snapshot.data ?? '...';
                  return ListTile(
                    leading: const AppIcon(Symbols.folder_rounded, fill: 1),
                    title: Text(isCustom ? t.settings.downloadLocationCustom : t.settings.downloadLocationDefault),
                    subtitle: Text(currentPath, maxLines: 2, overflow: .ellipsis),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => _showDownloadLocationDialog(),
                  );
                },
              ),
              SettingSwitchTile(
                pref: settings.SettingsService.downloadOnWifiOnly,
                icon: Symbols.wifi_rounded,
                title: t.settings.downloadOnWifiOnly,
                subtitle: t.settings.downloadOnWifiOnlyDescription,
              ),
              SettingSwitchTile(
                pref: settings.SettingsService.autoRemoveWatchedDownloads,
                icon: Symbols.delete_sweep_rounded,
                title: t.settings.autoRemoveWatchedDownloads,
                subtitle: t.settings.autoRemoveWatchedDownloadsDescription,
              ),
            ],
          ),
        if (downloadsOn) _chunkedDownloadsSelector(),
      ],
    );
  }

  // The switch in its own section, and the number of chunks in a second one while it is on. Jellyfin-only
  // (BACKLOG-K1); Plex always downloads with a single connection regardless of these settings.
  Widget _chunkedDownloadsSelector() {
    return SettingsBuilder(
      prefs: [
        settings.SettingsService.jellyfinChunkedDownloadsEnabled,
        settings.SettingsService.jellyfinDownloadChunks,
      ],
      builder: (context) => SwitchWithOptions(
        title: t.settings.downloadsChunkedTitle,
        description: t.settings.downloadsChunkedDescription,
        switchRow: SettingSwitchTile(
          pref: settings.SettingsService.jellyfinChunkedDownloadsEnabled,
          icon: Symbols.speed_rounded,
          title: t.settings.jellyfinChunkedDownloads,
          subtitle: t.settings.jellyfinChunkedDownloadsDescription,
        ),
        optionsVisible: context.settingsRead(settings.SettingsService.jellyfinChunkedDownloadsEnabled),
        optionsTitle: t.settings.downloadsChunkedOptions,
        optionsDescription: t.settings.downloadsChunkedOptionsDescription,
        options: [
          SettingNumberTile(
            pref: settings.SettingsService.jellyfinDownloadChunks,
            icon: Symbols.splitscreen_rounded,
            title: t.settings.jellyfinDownloadChunksLabel,
            subtitleBuilder: (v) => t.settings.jellyfinDownloadChunksValue(chunks: v),
            labelText: t.settings.jellyfinDownloadChunksLabel,
            suffixText: '',
            min: 0,
            max: 8,
          ),
        ],
      ),
    );
  }

  Future<void> _showDownloadLocationDialog() async {
    final storageService = DownloadStorageService.instance;
    final isCustom = storageService.isUsingCustomPath();

    await showAppPopup<void>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.settings.downloads),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(t.settings.downloadLocationDescription),
            const SizedBox(height: 16),
            FutureBuilder<String>(
              future: storageService.getCurrentDownloadPathDisplay(),
              builder: (context, snapshot) {
                return Text(
                  t.settings.currentPath(path: snapshot.data ?? '...'),
                  style: Theme.of(context).textTheme.bodySmall,
                );
              },
            ),
          ],
        ),
        actions: [
          if (isCustom)
            DialogActionButton(
              onPressed: () async {
                // Run the async work first, then pop — popping first leaves
                // setState inside _resetDownloadLocation racing against the
                // already-dismissed dialog (and any re-opened instance).
                await _resetDownloadLocation();
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              label: t.settings.resetToDefault,
            ),
          DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
          DialogActionButton(
            onPressed: () async {
              await _selectDownloadLocation();
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            label: t.settings.selectFolder,
            isPrimary: true,
          ),
        ],
      ),
    );
  }

  Future<void> _selectDownloadLocation() async {
    try {
      String? selectedPath;
      String pathType = 'file';

      if (Platform.isAndroid) {
        final safService = SafStorageService.instance;
        selectedPath = await safService.pickDirectory();
        if (selectedPath != null) {
          pathType = 'saf';
        } else if (PlatformDetector.isTV()) {
          if (mounted) {
            showErrorSnackBar(context, t.settings.downloadLocationSelectError);
          }
          return;
        }
      } else {
        final result = await FilePickerService.instance.getDirectoryPath(dialogTitle: t.settings.selectFolder);
        selectedPath = result;
      }

      if (selectedPath != null) {
        if (pathType == 'file') {
          final dir = Directory(selectedPath);
          final isWritable = await DownloadStorageService.instance.isDirectoryWritable(dir);
          if (!isWritable) {
            if (mounted) {
              showErrorSnackBar(context, t.settings.downloadLocationInvalid);
            }
            return;
          }
        }

        await _settingsService.write(settings.SettingsService.customDownloadPath, selectedPath);
        await _settingsService.write(settings.SettingsService.customDownloadPathType, pathType);
        await DownloadStorageService.instance.refreshCustomPath();

        if (mounted) {
          // ignore: no-empty-block - setState triggers rebuild to reflect new download path
          setState(() {});
          showSuccessSnackBar(context, t.settings.downloadLocationChanged);
        }
      }
    } catch (e) {
      if (mounted) {
        showErrorSnackBar(context, t.settings.downloadLocationSelectError);
      }
    }
  }

  Future<void> _resetDownloadLocation() async {
    await _settingsService.write(settings.SettingsService.customDownloadPath, null);
    await _settingsService.write(settings.SettingsService.customDownloadPathType, null);
    await DownloadStorageService.instance.refreshCustomPath();

    if (mounted) {
      // ignore: no-empty-block - setState triggers rebuild to reflect reset path
      setState(() {});
      showAppSnackBar(context, t.settings.downloadLocationReset);
    }
  }
}
