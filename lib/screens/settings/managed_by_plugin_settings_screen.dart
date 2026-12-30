import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/trackers/default_tracker.dart';
import '../../services/trackers/tracker_constants.dart';
import '../../services/trackers/tracker_registry.dart';
import '../../services/jellyfin_client.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../services/tagged_collection_filter.dart';
import '../../services/companion_remote/companion_remote_visibility.dart';
import '../../services/navigation_style.dart';
import '../../services/downloads_availability.dart';
import '../../services/request_labels.dart';
import '../../services/tag_rules.dart';
import '../../services/row_item_limit.dart';
import '../../services/search/search_page_settings.dart';
import '../../utils/provider_extensions.dart';
import '../../utils/scrunch_sync_failure_text.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/loading_indicator_box.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'appearance_display_settings_screen.dart' show focusPopOutSizeLabel;
import 'appearance_navigation_settings_screen.dart' show emptySearchRowsLabel;
import '../../navigation/content_pages.dart';

/// BACKLOG-U10 (2026-09-10): single consolidated place to see — and, per
/// field, opt out of — everything a Scrunchee Sync Jellyfin plugin
/// (BACKLOG-G1) is currently managing for the active profile, plus the sole
/// remaining "Sync Now" action (previously duplicated across Comments
/// settings and Updates settings, itself the root cause of prior drift bugs
/// — see `runScrunchSync`'s own doc). User's own framing: "I don't want to
/// see that manual override... only want to see the manual override if the
/// plugin does not exist for that particular user."
///
/// A field's row lists whenever the plugin currently supplies it OR the user
/// has it pinned to manual via that row's own override switch — the union,
/// not just the current sync's managed set, so the switch stays reachable to
/// turn back off even right after turning it on (which immediately excludes
/// the field from the "currently managed" set on its own, before any resync
/// happens).
class ManagedByPluginSettingsScreen extends StatefulWidget {
  const ManagedByPluginSettingsScreen({super.key});

  @override
  State<ManagedByPluginSettingsScreen> createState() => _ManagedByPluginSettingsScreenState();
}

class _ManagedByPluginSettingsScreenState extends State<ManagedByPluginSettingsScreen> {
  bool _syncing = false;

  Future<void> _syncNow(String? profileId) async {
    final mediaClient = context.tryGetMediaClientWithFallback(null);
    if (mediaClient is! JellyfinClient) {
      showErrorSnackBar(context, t.settings.scrunchSyncNoJellyfin);
      return;
    }
    setState(() => _syncing = true);
    try {
      final outcome = await runScrunchSync(context, jellyfinClient: mediaClient, profileId: profileId);
      if (!mounted) return;
      switch (outcome) {
        case ScrunchSyncNotFound() || ScrunchSyncFoundNothingManaged():
          showErrorSnackBar(context, t.settings.scrunchSyncNothingFound);
        case ScrunchSyncUnreachable(:final failure, :final status):
          showErrorSnackBar(context, scrunchSyncUnreachableText(failure, status: status));
        case ScrunchSyncFoundManaging():
          showSuccessSnackBar(context, t.settings.scrunchSyncSuccess);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Widget _syncNowTile(String? profileId) => ListTile(
    leading: const AppIcon(Symbols.sync_rounded, fill: 1),
    title: Text(t.settings.scrunchSyncNow),
    subtitle: Text(t.settings.scrunchSyncNowDescription),
    trailing: _syncing ? const LoadingIndicatorBox(size: 24) : null,
    onTap: _syncing ? null : () => _syncNow(profileId),
  );

  Future<void> _setOverride(String profileId, String field, bool value) async {
    final pref = SettingsService.scrunchFieldOverridesForProfile(profileId);
    final current = SettingsService.instance.read(pref).toSet();
    if (value) {
      current.add(field);
    } else {
      current.remove(field);
    }
    await SettingsService.instance.write(pref, current.toList());
  }

  /// The master switch: on hands every field back to the plugin (no overrides), off takes every
  /// field over (all overridden). Mixed, when only some are overridden, shows as off with a note.
  Future<void> _setAll(String profileId, Set<String> fields, bool pluginManaged) async {
    await SettingsService.instance.write(
      SettingsService.scrunchFieldOverridesForProfile(profileId),
      pluginManaged ? <String>[] : fields.toList(),
    );
  }

  Widget _masterRow(String profileId, Set<String> fields, Set<String> overrides) {
    final overriddenCount = fields.where(overrides.contains).length;
    final allPlugin = overriddenCount == 0;
    final mixed = overriddenCount > 0 && overriddenCount < fields.length;
    return SwitchListTile(
      secondary: const AppIcon(Symbols.admin_panel_settings_rounded, fill: 1),
      title: Text(t.settings.managedByPluginAll),
      subtitle: Text(mixed ? t.settings.managedByPluginAllMixed : t.settings.managedByPluginAllDescription),
      value: allPlugin,
      onChanged: (v) => _setAll(profileId, fields, v),
    );
  }

  (IconData, String) _labelFor(String field) => switch (field) {
    ScrunchManagedField.scrobApiKey => (Symbols.key_rounded, t.settings.scrobApiKey),
    ScrunchManagedField.scrobUsername => (Symbols.person_rounded, t.settings.scrobUsername),
    ScrunchManagedField.scrobBaseUrl => (Symbols.link_rounded, t.settings.scrobBaseUrl),
    ScrunchManagedField.tmdbApiKey => (Symbols.key_rounded, t.settings.tmdbApiKey),
    ScrunchManagedField.traktClientId => (Symbols.key_rounded, t.settings.traktClientId),
    ScrunchManagedField.traktClientSecret => (Symbols.key_rounded, t.settings.traktClientSecret),
    ScrunchManagedField.simklClientId => (Symbols.key_rounded, t.settings.simklClientId),
    ScrunchManagedField.forgejoBaseUrl => (Symbols.dns_rounded, t.settings.forgejoBaseUrl),
    ScrunchManagedField.forgejoApiKey => (Symbols.key_rounded, t.settings.forgejoToken),
    ScrunchManagedField.betaFromForgejo => (Symbols.dns_rounded, t.settings.betaFromForgejo),
    ScrunchManagedField.mediaSourceBadges => (Symbols.new_releases_rounded, t.settings.managedFieldMediaSourceBadges),
    ScrunchManagedField.collectionRows => (Symbols.view_agenda_rounded, t.settings.managedFieldCollectionRows),
    ScrunchManagedField.seerrConnection => (Symbols.movie_filter_rounded, t.settings.managedFieldSeerrConnection),
    ScrunchManagedField.splashScreen => (Symbols.animation_rounded, t.settings.splashScreen),
    ScrunchManagedField.mainNavTabOrder => (Symbols.reorder_rounded, t.settings.reorderNavTabs),
    ScrunchManagedField.homeRowOrder => (Symbols.reorder_rounded, t.settings.homeRowOrder),
    ScrunchManagedField.showSeerrRowsOnHome => (Symbols.movie_filter_rounded, t.settings.showSeerrRowsOnHome),
    ScrunchManagedField.includeSeerrInHero => (Symbols.featured_play_list_rounded, t.settings.includeSeerrInHero),
    ScrunchManagedField.showTraktIntegration => (Symbols.visibility_rounded, t.settings.showTraktIntegration),
    ScrunchManagedField.showSimklIntegration => (Symbols.visibility_rounded, t.settings.showSimklIntegration),
    ScrunchManagedField.autoSkip => (Symbols.fast_forward_rounded, t.settings.autoSkip),
    ScrunchManagedField.contentDefaults => (Symbols.tv_rounded, t.settings.content),
    ScrunchManagedField.commentsAndRecommendations => (Symbols.comment_rounded, t.settings.comments),
    ScrunchManagedField.seasonal => (Symbols.event_rounded, t.settings.seasonalContent),
    ScrunchManagedField.defaultTracker => (Symbols.visibility_off_rounded, t.trackers.defaultTracker),
    ScrunchManagedField.rowItemLimit => (Symbols.view_week_rounded, t.settings.rowItemLimit),
    ScrunchManagedField.navigationStyle => (Symbols.gradient_rounded, t.settings.navigationStyle),
    ScrunchManagedField.searchRows => (Symbols.search_rounded, t.settings.emptySearchRows),
    ScrunchManagedField.recentSearches => (Symbols.history_rounded, t.settings.keepRecentSearches),
    ScrunchManagedField.clock => (Symbols.schedule_rounded, t.settings.clock),
    ScrunchManagedField.focusPopOut => (Symbols.zoom_in_map_rounded, t.settings.focusPopOut),
    ScrunchManagedField.focusGlow => (Symbols.lightbulb_rounded, t.settings.focusGlow),
    ScrunchManagedField.keepNavOnContentPages => (Symbols.dock_to_left_rounded, t.settings.keepNavOnContentPages),
    ScrunchManagedField.requestLabels => (Symbols.label_rounded, t.settings.requestLabels),
    ScrunchManagedField.tagRules => (Symbols.sell_rounded, t.settings.tagRules),
    ScrunchManagedField.downloadsByDevice => (Symbols.download_rounded, t.settings.downloadsOnThisDevice),
    ScrunchManagedField.autoCheckUpdates => (
      Symbols.notifications_active_rounded,
      t.settings.autoCheckUpdatesOnStartup,
    ),
    ScrunchManagedField.updateChannel => (Symbols.alt_route_rounded, t.settings.updateChannel),
    ScrunchManagedField.requestNotifications => (Symbols.notifications_rounded, t.settings.requestNotifications),
    ScrunchManagedField.jellyfinPicturesForScrob => (
      Symbols.account_circle_rounded,
      t.settings.jellyfinPicturesForScrob,
    ),
    ScrunchManagedField.showCompanionRemote => (Symbols.cast_rounded, t.settings.showCompanionRemote),
    ScrunchManagedField.companionRemoteHost => (Symbols.cast_connected_rounded, t.settings.companionRemoteServer),
    _ when field.startsWith('trackerCapabilities.') => (
      Symbols.sync_alt_rounded,
      t.trackers.capabilitiesHeader(
        service:
            TrackerRegistry.byService(
              TrackerService.values.firstWhere(
                (s) => 'trackerCapabilities.${s.name}' == field,
                orElse: () => TrackerService.scrob,
              ),
            )?.displayName ??
            field,
      ),
    ),
    _ => (Symbols.admin_panel_settings_rounded, field),
  };

  /// Plain-text summary for a field currently under plugin control — masked
  /// for secrets (never shown decrypted here), the real stored value for
  /// plain strings, and a short derived summary for the grouped fields.
  /// `null` when there's nothing worth showing beyond the field's own label
  /// (falls back to the generic "currently managed" subtitle) — server
  /// URLs (scrob/Forgejo) are deliberately `null` here too, matching Seerr
  /// Connection's treatment: user's own request (2026-09-10), "make them
  /// the same as Seerr connection so the url is not shown."
  String? _valueSummary(String field, String? profileId) {
    final svc = SettingsService.instance;
    switch (field) {
      case ScrunchManagedField.scrobApiKey:
      case ScrunchManagedField.tmdbApiKey:
      case ScrunchManagedField.traktClientId:
      case ScrunchManagedField.traktClientSecret:
      case ScrunchManagedField.simklClientId:
      case ScrunchManagedField.forgejoApiKey:
        return '•' * 12;
      case ScrunchManagedField.betaFromForgejo:
        return svc.read(SettingsService.betaFromForgejo) ? 'Forgejo' : 'GitHub';
      case ScrunchManagedField.scrobUsername:
        // BACKLOG-Z2: per-profile scrob credentials.
        final usernamePref = profileId == null
            ? SettingsService.scrobUsername
            : SettingsService.scrobUsernameForProfile(profileId);
        return svc.read(usernamePref);
      case ScrunchManagedField.collectionRows:
        final sourcePref = profileId == null
            ? SettingsService.taggedRowSource
            : SettingsService.taggedRowSourceForProfile(profileId);
        final source = svc.read(sourcePref);
        final sourceLabel = switch (source) {
          TaggedRowSource.collections => t.settings.taggedRowSourceCollections,
          TaggedRowSource.playlists => t.settings.taggedRowSourcePlaylists,
          TaggedRowSource.tags => t.settings.taggedRowSourceTags,
        };
        return sourceLabel;
      case ScrunchManagedField.defaultTracker:
        final service = DefaultTracker.chosen(profileId);
        return service == null ? null : TrackerRegistry.byService(service)?.displayName ?? service.name;
      case ScrunchManagedField.rowItemLimit:
        return t.settings.rowItemLimitValue(count: svc.read(RowItemLimit.prefFor(profileId)));
      case ScrunchManagedField.navigationStyle:
        return switch (svc.read(NavigationStyles.prefFor(profileId))) {
          NavigationStyle.faded => t.settings.navigationStyleFaded,
          NavigationStyle.solid => t.settings.navigationStyleSolid,
        };
      case ScrunchManagedField.searchRows:
        return emptySearchRowsLabel(svc.read(SearchPageSettings.rowsPref(profileId)));
      case ScrunchManagedField.recentSearches:
        return svc.read(SearchPageSettings.recentPref(profileId)) ? t.settings.clockOn : t.settings.clockOff;
      case ScrunchManagedField.companionRemoteHost:
        return svc.read(CompanionRemoteHost.prefFor(profileId)) ? t.settings.clockOn : t.settings.clockOff;
      case ScrunchManagedField.showCompanionRemote:
        return svc.read(CompanionRemoteVisibility.prefFor(profileId)) ? t.settings.clockOn : t.settings.clockOff;
      case ScrunchManagedField.downloadsByDevice:
        return svc.read(DownloadsAvailability.prefFor(profileId)) ? t.settings.clockOn : t.settings.clockOff;
      case ScrunchManagedField.tagRules:
        final count = TagRules.parse(svc.read(TagRules.prefFor(profileId))).length;
        return t.settings.tagRulesCount(count: count);
      case ScrunchManagedField.requestLabels:
        return '${RequestLabels.normal()} · ${RequestLabels.alternative()}';
      case ScrunchManagedField.focusPopOut:
        if (!svc.read(SettingsService.focusPopOut)) return t.settings.clockOff;
        return focusPopOutSizeLabel(svc.read(SettingsService.focusPopOutSize));
      case ScrunchManagedField.keepNavOnContentPages:
        return svc.read(ContentPagesInTab.prefFor(profileId)) ? t.settings.clockOn : t.settings.clockOff;
      case ScrunchManagedField.focusGlow:
        return svc.read(SettingsService.focusGlow) ? t.settings.clockOn : t.settings.clockOff;
      case ScrunchManagedField.clock:
        if (!svc.read(SettingsService.clockEnabled)) return t.settings.clockOff;
        return svc.read(SettingsService.clockUse24Hour) ? t.settings.clock24Hour : t.settings.clock12Hour;
      default:
        return null;
    }
  }

  Widget _fieldRow(
    BuildContext context, {
    required String profileId,
    required String field,
    required Set<String> overrides,
    bool locked = false,
  }) {
    final overridden = overrides.contains(field);
    final (icon, title) = _labelFor(field);
    final summary = _valueSummary(field, profileId);
    final subtitle = Text(
      overridden ? t.settings.managedByPluginOverrideDescription : (summary ?? t.settings.pluginManagedFieldNotice),
    );
    return SwitchListTile(
      secondary: AppIcon(icon, fill: 1),
      title: Text(title),
      // Locked by admin (BACKLOG-AA29): readable, greyed out, a padlock by
      // the description, and no way to switch it back to manual.
      subtitle: locked
          ? Row(
              children: [
                AppIcon(Symbols.lock_rounded, fill: 1, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(child: subtitle),
              ],
            )
          : subtitle,
      value: overridden,
      onChanged: locked ? null : (v) => _setOverride(profileId, field, v),
    );
  }

  Widget _emptyState(String message, String? profileId) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ActiveProfileProvider>(
      builder: (context, activeProfile, _) {
        final profileId = activeProfile.activeId;
        if (profileId == null) {
          return SettingsPage(
            title: Text(t.settings.managedByPlugin),
            description: t.settings.managedByPluginPageDescription,
            children: [
              SettingsGroup(children: [_syncNowTile(null)]),
            ],
          );
        }
        return SettingsBuilder(
          prefs: [
            SettingsService.scrunchSyncPluginFoundForProfile(profileId),
            SettingsService.scrunchManagedFieldsForProfile(profileId),
            SettingsService.scrunchFieldOverridesForProfile(profileId),
            SettingsService.scrunchLockedByAdminForProfile(profileId),
          ],
          builder: (context) {
            final found = context.settingsRead(SettingsService.scrunchSyncPluginFoundForProfile(profileId));
            final managed = context.settingsRead(SettingsService.scrunchManagedFieldsForProfile(profileId)).toSet();
            final locked = found && context.settingsRead(SettingsService.scrunchLockedByAdminForProfile(profileId));
            final overrides = SettingsService.effectiveScrunchFieldOverrides(
              locked: locked,
              overrides: context.settingsRead(SettingsService.scrunchFieldOverridesForProfile(profileId)),
            );
            final union = {...managed, ...overrides};

            return SettingsPage(
              title: Text(t.settings.managedByPlugin),
              description: t.settings.managedByPluginPageDescription,
              children: [
                if (found && union.isNotEmpty && !locked)
                  SettingsGroup(children: [_masterRow(profileId, union, overrides)]),
                SettingsGroup(children: [_syncNowTile(profileId)]),
                if (!found)
                  _emptyState(t.settings.managedByPluginNotFound, profileId)
                else if (union.isEmpty)
                  _emptyState(t.settings.managedByPluginFoundNothingManaged, profileId)
                else ...[
                  if (locked) _emptyState(t.settings.managedByPluginLockedNote, profileId),
                  SettingsGroup(
                    children: [
                      for (final field in union)
                        _fieldRow(context, profileId: profileId, field: field, overrides: overrides, locked: locked),
                    ],
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}
