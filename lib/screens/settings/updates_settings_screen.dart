import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart' as settings;
import '../../services/update_channel.dart';
import '../../services/update_service.dart';
import '../../utils/snackbar_helper.dart';
import '../../utils/update_dialog.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/loading_indicator_box.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'update_sources_settings_screen.dart';
import 'settings_utils.dart';

/// Extracted from the main Settings screen (BACKLOG-I1) — see
/// `ConnectionsSettingsScreen`'s doc comment for the rationale. Only reached
/// when `UpdateService.isUpdateCheckEnabled`, same gate the original inline
/// section used.
class UpdatesSettingsScreen extends StatefulWidget {
  const UpdatesSettingsScreen({super.key});

  @override
  State<UpdatesSettingsScreen> createState() => _UpdatesSettingsScreenState();
}

class _UpdatesSettingsScreenState extends State<UpdatesSettingsScreen> {
  bool _isCheckingForUpdate = false;
  Map<String, dynamic>? _updateInfo;

  Widget _buildAutoCheckUpdatesOnStartupTile() => SettingSwitchTile(
    pref: settings.SettingsService.autoCheckUpdatesOnStartup,
    icon: Symbols.notifications_active_rounded,
    title: t.settings.autoCheckUpdatesOnStartup,
    subtitle: t.settings.autoCheckUpdatesOnStartupDescription,
  );

  @override
  Widget build(BuildContext context) {
    // BACKLOG-H2, 2026-09-05: the channel picker must always render, even
    // in the native-updater branch below - it used to `return` early there,
    // permanently hiding the only control that lets a Windows user ever
    // leave the (default) Stable channel in the first place, a real
    // self-locking bug once useNativeUpdater started depending on the
    // channel instead of being a blanket Platform.isWindows check. Wrapped
    // in SettingsBuilder (keyed on updateChannel) so switching channels
    // swaps the top section live, without needing to leave and re-enter
    // this screen - useNativeUpdater is a pure function of that same pref.
    return SettingsBuilder(
      prefs: [settings.SettingsService.updateChannel],
      builder: (context) {
        if (UpdateService.useNativeUpdater) {
          return SettingsPage(
            title: Text(t.settings.updates),
            children: [
              SettingsSection(
                children: [
                  ListTile(
                    leading: const AppIcon(Symbols.system_update_rounded, fill: 1),
                    title: Text(t.settings.checkForUpdates),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => UpdateService.checkForUpdatesNative(inBackground: false),
                  ),
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.autoCheckUpdates,
                    builder: (_) => _buildAutoCheckUpdatesOnStartupTile(),
                  ),
                ],
              ),
              _buildChannelGroup(),
            ],
          );
        }

        final hasUpdate = _updateInfo != null && _updateInfo!['hasUpdate'] == true;

        return SettingsPage(
          title: Text(t.settings.updates),
          children: [
            SettingsSection(
              children: [
                ListTile(
                  leading: AppIcon(
                    hasUpdate ? Symbols.system_update_rounded : Symbols.check_circle_rounded,
                    fill: 1,
                    color: hasUpdate ? Colors.orange : null,
                  ),
                  title: Text(hasUpdate ? t.settings.updateAvailable : t.settings.checkForUpdates),
                  subtitle: hasUpdate ? Text(t.update.versionAvailable(version: _updateInfo!['latestVersion'])) : null,
                  trailing: _isCheckingForUpdate
                      ? const LoadingIndicatorBox(size: 24)
                      : const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                  onTap: _isCheckingForUpdate
                      ? null
                      : () {
                          if (hasUpdate) {
                            _showUpdateDialog();
                          } else {
                            _checkForUpdates();
                          }
                        },
                ),
                PluginGatedSetting(
                  fieldName: ScrunchManagedField.autoCheckUpdates,
                  builder: (_) => _buildAutoCheckUpdatesOnStartupTile(),
                ),
              ],
            ),
            _buildChannelGroup(),
          ],
        );
      },
    );
  }

  /// Channel picker + a pointer to the update sources. Rebuilt as a whole via
  /// [SettingsBuilder] rather than embedding a
  /// conditional `SizedBox.shrink()` tile — [SettingsGroup] computes corner
  /// radii from list index/length, so a hidden-but-present child corrupts
  /// its shape (see that widget's doc comment).
  Widget _buildChannelGroup() {
    final profileId = context.read<ActiveProfileProvider?>()?.activeId;
    final prereleasePref = profileId == null
        ? settings.SettingsService.allowPrereleaseUpdates
        : settings.SettingsService.allowPrereleaseUpdatesForProfile(profileId);
    final betaFromForgejoPref = settings.SettingsService.betaFromForgejo;
    return SettingsBuilder(
      prefs: [
        settings.SettingsService.updateChannel,
        prereleasePref,
        betaFromForgejoPref,
        if (profileId != null) ...PluginGatedSetting.watchedPrefs(profileId),
      ],
      builder: (context) {
        final channel = context.settingsRead(settings.SettingsService.updateChannel);
        final betaFromForgejo = context.settingsRead(betaFromForgejoPref);
        // The sources page has nothing to show when the plugin manages every field on it for the
        // channel in use (Stable always has the GitHub details).
        bool managed(String field) => profileId != null && PluginGatedSetting.isHiddenFor(profileId, field);
        final forgejoManaged =
            managed(ScrunchManagedField.forgejoBaseUrl) && managed(ScrunchManagedField.forgejoApiKey);
        final sourcesEmpty = switch (channel) {
          UpdateChannel.stable => false,
          UpdateChannel.beta =>
            managed(ScrunchManagedField.betaFromForgejo) && (!betaFromForgejo ? false : forgejoManaged),
          UpdateChannel.prerelease => forgejoManaged,
        };
        return SettingsSection(
          children: [
            PluginGatedSetting(
              fieldName: ScrunchManagedField.updateChannel,
              builder: (_) => _buildUpdateChannelTile(allowPrerelease: context.settingsRead(prereleasePref)),
            ),
            if (!sourcesEmpty)
              SettingNavigationTile(
                icon: Symbols.cloud_download_rounded,
                title: t.settings.updateSources,
                subtitle: t.settings.updateSourcesDescription,
                destinationBuilder: (_) => const UpdateSourcesSettingsScreen(),
              ),
          ],
        );
      },
    );
  }

  /// [allowPrerelease]: the Scrunchee Sync plugin's per-user allow list
  /// (2026-10-12) - Pre-release is only offered to users the admin ticked.
  Widget _buildUpdateChannelTile({required bool allowPrerelease}) => SettingSelectionTile<UpdateChannel, UpdateChannel>(
    pref: settings.SettingsService.updateChannel,
    icon: Symbols.alt_route_rounded,
    title: t.settings.updateChannel,
    description: t.settings.updateChannelDescription,
    options: [
      DialogOption(value: UpdateChannel.stable, title: t.settings.updateChannelStable),
      DialogOption(value: UpdateChannel.beta, title: t.settings.updateChannelBeta),
      if (allowPrerelease) DialogOption(value: UpdateChannel.prerelease, title: t.settings.updateChannelPrerelease),
    ],
    // Until the next sync moves a non-allowed device off Pre-release, show it
    // as Beta rather than selecting a segment that isn't offered.
    decode: (v) => !allowPrerelease && v == UpdateChannel.prerelease ? UpdateChannel.beta : v,
    encode: (v) => v,
  );

  Future<void> _checkForUpdates() async {
    setState(() => _isCheckingForUpdate = true);

    try {
      final updateInfo = await UpdateService.checkForUpdates();

      if (mounted) {
        setState(() {
          _updateInfo = updateInfo;
          _isCheckingForUpdate = false;
        });

        if (updateInfo == null || updateInfo['hasUpdate'] != true) {
          showAppSnackBar(context, t.update.latestVersion);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isCheckingForUpdate = false);
        showErrorSnackBar(context, t.update.checkFailed);
      }
    }
  }

  void _showUpdateDialog() {
    final updateInfo = _updateInfo;
    if (updateInfo == null) return;
    unawaited(
      showUpdateAvailableDialog(context, updateInfo, title: t.settings.updateAvailable, dismissLabel: t.common.close),
    );
  }
}
