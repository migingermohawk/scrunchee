import 'package:flutter/material.dart';
import '../../focus/focusable_text_field.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/comments_provider.dart';
import '../../providers/scrob_ratings_provider.dart';
import '../../providers/scrob_recommendations_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../utils/dialogs.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/app_popup.dart';

/// scrob's per-profile base URL / API key / username editors (BACKLOG-Z2),
/// each hidden while the plugin manages it. Shown on the Comments page and
/// on scrob's own tracker page (Feature 41).
class ScrobConnectionSettings extends StatelessWidget {
  const ScrobConnectionSettings({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsGroup(
      children: [
        PluginGatedSetting(
          fieldName: ScrunchManagedField.scrobBaseUrl,
          builder: (context) => _scrobFieldTile(
            context,
            // BACKLOG-Z2: per-profile scrob credentials — each profile
            // gets its own manual editor now, same as it already gets
            // its own plugin-managed value.
            pref: _scrobPrefFor(context, SettingsService.scrobBaseUrl, SettingsService.scrobBaseUrlForProfile),
            icon: Symbols.link_rounded,
            title: t.settings.scrobBaseUrl,
            description: t.settings.scrobBaseUrlDescription,
            hint: 'http://scrob.example.com:7330',
          ),
        ),
        PluginGatedSetting(
          fieldName: ScrunchManagedField.scrobApiKey,
          builder: (context) => _scrobFieldTile(
            context,
            pref: _scrobPrefFor(context, SettingsService.scrobApiKey, SettingsService.scrobApiKeyForProfile),
            icon: Symbols.key_rounded,
            title: t.settings.scrobApiKey,
            description: t.settings.scrobApiKeyDescription,
            obscure: true,
          ),
        ),
        // The username belongs to the connection: when the plugin manages the key it manages this too.
        PluginGatedSetting(
          fieldName: ScrunchManagedField.scrobApiKey,
          builder: (context) => PluginGatedSetting(
            fieldName: ScrunchManagedField.scrobUsername,
            builder: (context) => _scrobFieldTile(
              context,
              pref: _scrobPrefFor(context, SettingsService.scrobUsername, SettingsService.scrobUsernameForProfile),
              icon: Symbols.person_rounded,
              title: t.settings.scrobUsername,
              description: t.settings.scrobUsernameDescription,
            ),
          ),
        ),
      ],
    );
  }

  /// Resolves the active profile's own scrob pref, falling back to the old
  /// global one with no active profile — same convention every other
  /// `*ForProfile` consumer uses (BACKLOG-Z2).
  StringPref _scrobPrefFor(BuildContext context, StringPref global, StringPref Function(String) forProfile) {
    final profileId = context.read<ActiveProfileProvider>().activeId;
    return profileId == null ? global : forProfile(profileId);
  }

  Widget _scrobFieldTile(
    BuildContext context, {
    required StringPref pref,
    required IconData icon,
    required String title,
    required String description,
    String? hint,
    bool obscure = false,
  }) {
    return SettingValueBuilder<String>(
      pref: pref,
      builder: (context, value, _) {
        final displayValue = obscure && value.isNotEmpty ? '•' * 12 : value;
        return ListTile(
          leading: AppIcon(icon, fill: 1),
          title: Text(title),
          subtitle: Text(value.isEmpty ? description : displayValue),
          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
          onTap: () => _showFieldDialog(
            context,
            pref: pref,
            title: title,
            description: description,
            current: value,
            hint: hint,
            obscure: obscure,
          ),
        );
      },
    );
  }

  Future<void> _showFieldDialog(
    BuildContext context, {
    required StringPref pref,
    required String title,
    required String description,
    required String current,
    String? hint,
    bool obscure = false,
  }) async {
    final controller = TextEditingController(text: current);
    final result = await showAppPopup<String>(
      context: context,
      builder: (dialogContext) => AppPopupContent(
        title: Text(title),
        content: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            Text(description),
            const SizedBox(height: 16),
            FocusableTextField(
              controller: controller,
              onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
              onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
              autofocus: true,
              obscureText: obscure,
              decoration: InputDecoration(hintText: hint),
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
      await SettingsService.instance.write(pref, result);
      context.read<CommentsProvider>().onToggleChanged();
      // scrobBaseUrl/scrobApiKey/scrobUsername changes also affect
      // BACKLOG-U8's recommendations row and BACKLOG-U6's ratings row
      // availability, not just comments.
      context.read<ScrobRecommendationsProvider>().onToggleChanged();
      context.read<ScrobRatingsProvider>().onToggleChanged();
    }
  }
}
