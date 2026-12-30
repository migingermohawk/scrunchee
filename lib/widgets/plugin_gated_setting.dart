import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../profiles/active_profile_provider.dart';
import '../services/settings_service.dart';
import 'settings_builder.dart';

/// Wraps a manual editor built by [builder] in a per-field plugin-managed
/// check for the active profile (see `ScrunchManagedField` in
/// `scrunch_sync_service.dart` for the field-name vocabulary) — renders
/// nothing at all instead of [builder]'s output when [fieldName] is
/// currently supplied by a plugin sync AND not pinned back to manual via the
/// "Managed by Scrunchee Plugin" page's override toggle (BACKLOG-U10:
/// per-field inline notices on every sub-screen were removed once that page
/// became the single place to see what's managed — a hidden field here just
/// isn't shown, no explanatory row in its place). With no active profile (no
/// per-profile bookkeeping to check against), always falls through to
/// [builder] — same as if nothing were managed.
class PluginGatedSetting extends StatelessWidget {
  final String fieldName;
  final WidgetBuilder builder;

  const PluginGatedSetting({super.key, required this.fieldName, required this.builder});

  /// The three settings that decide whether a field is hidden for [profileId]; whatever draws a
  /// gated row (this widget, or a [SettingsSection] that must drop it) rebuilds when they change.
  static List<Pref<Object?>> watchedPrefs(String profileId) => [
    SettingsService.scrunchManagedFieldsForProfile(profileId),
    SettingsService.scrunchFieldOverridesForProfile(profileId),
    SettingsService.scrunchLockedByAdminForProfile(profileId),
  ];

  /// Whether the plugin currently manages [fieldName] for [profileId], so the manual editor is
  /// hidden. A one-time read; use [watchedPrefs] to react to changes.
  static bool isHiddenFor(String profileId, String fieldName) {
    final svc = SettingsService.instance;
    final managed = svc.read(SettingsService.scrunchManagedFieldsForProfile(profileId));
    // Locked by admin (BACKLOG-AA29): a manual override doesn't count.
    final overridden = SettingsService.effectiveScrunchFieldOverrides(
      locked: svc.read(SettingsService.scrunchLockedByAdminForProfile(profileId)),
      overrides: svc.read(SettingsService.scrunchFieldOverridesForProfile(profileId)),
    );
    return managed.contains(fieldName) && !overridden.contains(fieldName);
  }

  @override
  Widget build(BuildContext context) {
    final profileId = context.read<ActiveProfileProvider>().activeId;
    if (profileId == null) return builder(context);

    return SettingsBuilder(
      prefs: watchedPrefs(profileId),
      builder: (context) => isHiddenFor(profileId, fieldName) ? const SizedBox.shrink() : builder(context),
    );
  }
}
