import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/comments_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/trackers/tracker.dart';
import '../../services/trackers/tracker_settings.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';

/// The per-tracker capability controls (Feature 41), built from what the
/// tracker declares it can do — so a new tracker's page gets the right
/// controls without any screen changes. Plugin-manageable as one field per
/// tracker ([ScrunchManagedField.trackerCapabilities]).
class TrackerCapabilitySettings extends StatelessWidget {
  final Tracker tracker;

  /// Extra hook after a toggle is written (e.g. Trakt drops an in-flight
  /// scrobble when Scrobble goes off).
  final FutureOr<void> Function(TrackerCapability capability, Object value)? onChanged;

  const TrackerCapabilitySettings({super.key, required this.tracker, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final profileId = context.watch<ActiveProfileProvider>().activeId;
    final service = tracker.service;
    final name = tracker.displayName;
    final capabilities = tracker.capabilities;

    Future<void> afterWrite(TrackerCapability capability, Object value) async {
      if (capability == TrackerCapability.readComments || capability == TrackerCapability.writeComments) {
        context.read<CommentsProvider>().onToggleChanged();
      }
      await onChanged?.call(capability, value);
    }

    Widget toggle(TrackerCapability capability, IconData icon, String title, String subtitle) => SettingSwitchTile(
      pref: TrackerSettings.capabilityPref(service, capability, profileId: profileId),
      icon: icon,
      title: title,
      subtitle: subtitle,
      onAfterWrite: (v) => afterWrite(capability, v),
    );

    String scopeLabel(WatchStateScope scope) => switch (scope) {
      WatchStateScope.off => t.trackers.watchScope.off,
      WatchStateScope.library => t.trackers.watchScope.library,
      WatchStateScope.discovery => t.trackers.watchScope.discovery,
      WatchStateScope.both => t.trackers.watchScope.both,
    };

    return PluginGatedSetting(
      fieldName: ScrunchManagedField.trackerCapabilities(service),
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingsGroup(
            title: t.trackers.capabilitiesHeader(service: name),
            children: [
              if (capabilities.contains(TrackerCapability.scrobble))
                toggle(
                  TrackerCapability.scrobble,
                  Symbols.auto_timer,
                  t.trackers.capability.scrobble,
                  t.trackers.capability.scrobbleDescription(service: name),
                ),
              if (capabilities.contains(TrackerCapability.watchState))
                SettingSelectionTile<WatchStateScope, WatchStateScope>(
                  pref: TrackerSettings.watchScopePref(service, profileId: profileId),
                  icon: Symbols.check_circle_rounded,
                  title: t.trackers.capability.watchState,
                  subtitleBuilder: (scope) =>
                      '${scopeLabel(scope)} · ${t.trackers.capability.watchStateDescription(service: name)}',
                  options: [
                    for (final scope in WatchStateScope.values) DialogOption(value: scope, title: scopeLabel(scope)),
                  ],
                  decode: (v) => v,
                  encode: (v) => v,
                  onAfterWrite: (v) => afterWrite(TrackerCapability.watchState, v),
                ),
              if (capabilities.contains(TrackerCapability.rate))
                toggle(
                  TrackerCapability.rate,
                  Symbols.star_rounded,
                  t.trackers.capability.rate,
                  t.trackers.capability.rateDescription(service: name),
                ),
              if (capabilities.contains(TrackerCapability.readComments))
                toggle(
                  TrackerCapability.readComments,
                  Symbols.comment_rounded,
                  t.trackers.capability.readComments,
                  t.trackers.capability.readCommentsDescription(service: name),
                ),
              if (capabilities.contains(TrackerCapability.writeComments))
                toggle(
                  TrackerCapability.writeComments,
                  Symbols.add_comment_rounded,
                  t.trackers.capability.writeComments,
                  t.trackers.capability.writeCommentsDescription(service: name),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              t.trackers.capabilitiesHint(service: name),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
