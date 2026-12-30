import 'package:flutter/material.dart';
import '../../focus/focusable_text_field.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/comments_provider.dart';
import '../../services/base_shared_preferences_service.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';
import '../../widgets/app_popup.dart';

/// Third-party service connections (Seerr, Trakt/Simkl) — previously two
/// separate top-level Settings tiles, grouped here since both are "connect an
/// external account/server" concerns (#29).
class IntegrationsSettingsScreen extends StatelessWidget {
  const IntegrationsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.apiKeys),
      description: t.settings.apiKeysScreenDescription,
      children: [
        SettingsSection(
          title: t.settings.apiKeysTmdb,
          description: t.settings.apiKeysTmdbDescription,
          children: [
            PluginGatedSetting(
              fieldName: ScrunchManagedField.tmdbApiKey,
              builder: (context) => _tmdbApiKeyTile(context),
            ),
          ],
        ),
        _trackerAppsGroup(context),
      ],
    );
  }

  /// Trakt and Simkl app credentials (BACKLOG-AA79). Only offered for a service
  /// that is switched on for this profile (Settings → Trackers, or the plugin's
  /// "show Trakt / Simkl"): when a service is hidden, so are its keys, and
  /// nothing of it shows anywhere. Rebuilt as a whole group so the corner radii
  /// of [SettingsGroup] stay correct when tiles come and go.
  Widget _trackerAppsGroup(BuildContext context) {
    return Consumer<ActiveProfileProvider>(
      builder: (context, activeProfile, _) {
        final profileId = activeProfile.activeId;
        final showTraktPref = profileId == null
            ? SettingsService.showTraktIntegration
            : SettingsService.showTraktIntegrationForProfile(profileId);
        final showSimklPref = profileId == null
            ? SettingsService.showSimklIntegration
            : SettingsService.showSimklIntegrationForProfile(profileId);
        return SettingsBuilder(
          prefs: [showTraktPref, showSimklPref],
          builder: (context) {
            final showTrakt = context.settingsRead(showTraktPref);
            final showSimkl = context.settingsRead(showSimklPref);
            if (!showTrakt && !showSimkl) return const SizedBox.shrink();
            return SettingsSection(
              title: t.settings.trackerApps,
              description: t.settings.trackerAppsDescription,
              children: [
                if (showTrakt)
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.traktClientId,
                    builder: (context) => _trackerKeyTile(
                      context,
                      pref: SettingsService.traktClientId,
                      title: t.settings.traktClientId,
                      description: t.settings.traktClientIdDescription,
                      hint: t.settings.traktClientIdHint,
                    ),
                  ),
                if (showTrakt)
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.traktClientSecret,
                    builder: (context) => _trackerKeyTile(
                      context,
                      pref: SettingsService.traktClientSecret,
                      title: t.settings.traktClientSecret,
                      description: t.settings.traktClientSecretDescription,
                      hint: t.settings.traktClientSecretHint,
                      maskValue: true,
                    ),
                  ),
                if (showSimkl)
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.simklClientId,
                    builder: (context) => _trackerKeyTile(
                      context,
                      pref: SettingsService.simklClientId,
                      title: t.settings.simklClientId,
                      description: t.settings.simklClientIdDescription,
                      hint: t.settings.simklClientIdHint,
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  /// A text-valued API credential entered by the user (or supplied by the plugin).
  Widget _trackerKeyTile(
    BuildContext context, {
    required StringPref pref,
    required String title,
    required String description,
    required String hint,
    bool maskValue = false,
  }) {
    return SettingValueBuilder<String>(
      pref: pref,
      builder: (context, value, _) {
        return ListTile(
          leading: const AppIcon(Symbols.key_rounded, fill: 1),
          title: Text(title),
          subtitle: Text(value.isEmpty ? description : (maskValue ? '•' * 12 : value)),
          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
          onTap: () => showTextValueDialog(
            context,
            pref: pref,
            title: title,
            description: description,
            hint: hint,
            current: value,
          ),
        );
      },
    );
  }

  Widget _tmdbApiKeyTile(BuildContext context) {
    return SettingValueBuilder<String>(
      pref: SettingsService.tmdbApiKey,
      builder: (context, value, _) {
        return ListTile(
          leading: const AppIcon(Symbols.key_rounded, fill: 1),
          title: Text(t.settings.tmdbApiKey),
          subtitle: Text(value.isEmpty ? t.settings.tmdbApiKeyDescription : value),
          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
          onTap: () => _showTmdbApiKeyDialog(context, current: value),
        );
      },
    );
  }

  Future<void> _showTmdbApiKeyDialog(BuildContext context, {required String current}) async {
    final controller = TextEditingController(text: current);
    final result = await showAppPopup<String>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(t.settings.tmdbApiKey),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(t.settings.tmdbApiKeyDescription),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: controller,
              onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
              onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
              autofocus: true,
              decoration: InputDecoration(hintText: t.settings.tmdbApiKeyHint),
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
    if (result != null && context.mounted) {
      await SettingsService.instance.write(SettingsService.tmdbApiKey, result);
      context.read<CommentsProvider>().onToggleChanged();
    }
  }
}
