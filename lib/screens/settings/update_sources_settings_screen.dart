import 'package:flutter/material.dart';
import '../../focus/focusable_text_field.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../services/credential_vault.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart' as settings;
import '../../services/update_channel.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/app_popup.dart';

/// Where each update channel comes from (BACKLOG-AA79), reached from
/// Settings → Integrations and from Settings → Updates:
///  - Stable: the public Scrunchee GitHub repository (repo and optional token).
///  - Beta (minor releases): the same GitHub repository by default, or the
///    Forgejo server when "Use Forgejo for Beta" is on (also settable by the
///    jf-scrunchee plugin).
///  - Pre-release: always the Forgejo server.
class UpdateSourcesSettingsScreen extends StatelessWidget {
  const UpdateSourcesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Only the sources for the channel in use: Stable reads GitHub, Beta reads GitHub or Forgejo
    // (the switch), Pre-release always reads Forgejo.
    return SettingsBuilder(
      prefs: [settings.SettingsService.updateChannel, settings.SettingsService.betaFromForgejo],
      builder: (context) {
        final channel = context.settingsRead(settings.SettingsService.updateChannel);
        final betaFromForgejo = context.settingsRead(settings.SettingsService.betaFromForgejo);
        final showForgejo = channel == UpdateChannel.prerelease || (channel == UpdateChannel.beta && betaFromForgejo);
        return SettingsPage(
          title: Text(t.settings.updateSources),
          children: [
            if (channel == UpdateChannel.stable)
              SettingsSection(
                title: t.settings.updateSourcesStable,
                children: [
                  _infoTile(Symbols.info_rounded, t.settings.updateSourcesStableNote),
                  _buildGithubRepoTile(),
                  _buildGithubTokenTile(),
                ],
              ),
            if (channel == UpdateChannel.beta)
              SettingsSection(
                title: t.settings.updateSourcesBeta,
                children: [
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.betaFromForgejo,
                    builder: (_) => SettingSwitchTile(
                      pref: settings.SettingsService.betaFromForgejo,
                      icon: Symbols.dns_rounded,
                      title: t.settings.betaFromForgejo,
                      subtitle: t.settings.betaFromForgejoDescription,
                    ),
                  ),
                  if (!betaFromForgejo) ...[_buildGithubRepoTile(), _buildGithubTokenTile()],
                ],
              ),
            if (channel == UpdateChannel.prerelease)
              SettingsSection(
                title: t.settings.updateSourcesPrerelease,
                children: [_infoTile(Symbols.info_rounded, t.settings.updateSourcesPrereleaseNote)],
              ),
            if (showForgejo)
              SettingsSection(
                title: t.settings.updateSourcesForgejo,
                children: [
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.forgejoBaseUrl,
                    builder: (_) => _buildForgejoBaseUrlTile(),
                  ),
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.forgejoApiKey,
                    builder: (_) => _buildForgejoTokenTile(),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _infoTile(IconData icon, String text) =>
      ListTile(leading: AppIcon(icon, fill: 1), title: Text(text), dense: true);

  Widget _buildGithubRepoTile() => SettingValueBuilder<String>(
    pref: settings.SettingsService.githubUpdateRepo,
    builder: (context, value, _) => ListTile(
      leading: const AppIcon(Symbols.dns_rounded, fill: 1),
      title: Text(t.settings.githubRepo),
      subtitle: Text(value.isEmpty ? t.settings.githubRepoDescription : value),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: () => _showGithubRepoDialog(context, current: value),
    ),
  );

  Future<void> _showGithubRepoDialog(BuildContext context, {required String current}) async {
    final controller = TextEditingController(text: current);
    final result = await showAppPopup<String>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.settings.githubRepo),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(t.settings.githubRepoDescription),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: controller,
              onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
              onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
              autofocus: true,
              decoration: InputDecoration(hintText: t.settings.githubRepoHint),
            ),
          ],
        ),
        actions: [
          DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
          DialogActionButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            label: t.common.save,
            isPrimary: true,
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) {
      await settings.SettingsService.instance.write(settings.SettingsService.githubUpdateRepo, result);
    }
  }

  Widget _buildGithubTokenTile() => SettingValueBuilder<String>(
    pref: settings.SettingsService.githubUpdateToken,
    builder: (context, value, _) => ListTile(
      leading: const AppIcon(Symbols.key_rounded, fill: 1),
      title: Text(t.settings.githubToken),
      subtitle: Text(value.isEmpty ? t.settings.githubTokenDescription : t.settings.githubTokenConfigured),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: () => _showGithubTokenDialog(context, current: value),
    ),
  );

  // Same reveal-on-open / never-shown-plaintext pattern as the Forgejo
  // token tile above — see its comment for the reasoning.
  Future<void> _showGithubTokenDialog(BuildContext context, {required String current}) async {
    final currentPlain = current.isEmpty ? '' : await CredentialVault.reveal(current);
    if (!context.mounted) return;
    final controller = TextEditingController(text: currentPlain);
    final result = await showAppPopup<String>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.settings.githubToken),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(t.settings.githubTokenDescription),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: controller,
              onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
              onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(hintText: t.settings.githubTokenHint),
            ),
          ],
        ),
        actions: [
          DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
          DialogActionButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            label: t.common.save,
            isPrimary: true,
          ),
        ],
      ),
    );
    if (result != null) {
      final protected = result.isEmpty ? '' : await CredentialVault.protect(result);
      await settings.SettingsService.instance.write(settings.SettingsService.githubUpdateToken, protected);
    }
  }

  Widget _buildForgejoBaseUrlTile() => SettingValueBuilder<String>(
    pref: settings.SettingsService.forgejoUpdateBaseUrl,
    builder: (context, value, _) => ListTile(
      leading: const AppIcon(Symbols.dns_rounded, fill: 1),
      title: Text(t.settings.forgejoBaseUrl),
      subtitle: Text(value.isEmpty ? t.settings.forgejoBaseUrlDescription : value),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: () => _showForgejoBaseUrlDialog(context, current: value),
    ),
  );

  Future<void> _showForgejoBaseUrlDialog(BuildContext context, {required String current}) async {
    final controller = TextEditingController(text: current);
    final result = await showAppPopup<String>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.settings.forgejoBaseUrl),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(t.settings.forgejoBaseUrlDescription),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: controller,
              onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
              onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(hintText: t.settings.forgejoBaseUrlHint),
            ),
          ],
        ),
        actions: [
          DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
          DialogActionButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            label: t.common.save,
            isPrimary: true,
          ),
        ],
      ),
    );
    if (result != null) {
      await settings.SettingsService.instance.write(settings.SettingsService.forgejoUpdateBaseUrl, result);
    }
  }

  Widget _buildForgejoTokenTile() => SettingValueBuilder<String>(
    pref: settings.SettingsService.forgejoUpdateToken,
    builder: (context, value, _) => ListTile(
      leading: const AppIcon(Symbols.key_rounded, fill: 1),
      title: Text(t.settings.forgejoToken),
      subtitle: Text(value.isEmpty ? t.settings.forgejoTokenDescription : t.settings.forgejoTokenConfigured),
      trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
      onTap: () => _showForgejoTokenDialog(context, current: value),
    ),
  );

  // Reveals the stored token into the edit field on open (same device/user
  // editing their own credential) but the tile's own subtitle never shows
  // plaintext — see _buildForgejoTokenTile.
  Future<void> _showForgejoTokenDialog(BuildContext context, {required String current}) async {
    final currentPlain = current.isEmpty ? '' : await CredentialVault.reveal(current);
    if (!context.mounted) return;
    final controller = TextEditingController(text: currentPlain);
    final result = await showAppPopup<String>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.settings.forgejoToken),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(t.settings.forgejoTokenDescription),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: controller,
              onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
              onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(hintText: t.settings.forgejoTokenHint),
            ),
          ],
        ),
        actions: [
          DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
          DialogActionButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            label: t.common.save,
            isPrimary: true,
          ),
        ],
      ),
    );
    if (result != null) {
      final protected = result.isEmpty ? '' : await CredentialVault.protect(result);
      await settings.SettingsService.instance.write(settings.SettingsService.forgejoUpdateToken, protected);
    }
  }
}
