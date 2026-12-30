import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../services/jellyfin_client.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../services/tagged_collection_filter.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/tag_picker_dialog.dart';
import 'home_row_order_screen.dart';
import '../../widgets/app_popup.dart';
import 'settings_utils.dart';

class AppearanceHomeScreenSettingsScreen extends StatelessWidget {
  const AppearanceHomeScreenSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsPage(
      title: Text(t.settings.homeScreen),
      children: [
        SettingsGroup(
          children: [
            if (!PlatformDetector.isTV())
              SettingSwitchTile(
                pref: SettingsService.showHeroSection,
                icon: Symbols.featured_play_list_rounded,
                title: t.settings.showHeroSection,
                subtitle: t.settings.showHeroSectionDescription,
              ),
            _continueWatchingActionSelector(),
            SettingSwitchTile(
              pref: SettingsService.useGlobalHubs,
              icon: Symbols.home_rounded,
              title: t.settings.useGlobalHubs,
              subtitle: t.settings.useGlobalHubsDescription,
            ),
            SettingSwitchTile(
              pref: SettingsService.showServerNameOnHubs,
              icon: Symbols.dns_rounded,
              title: t.settings.showServerNameOnHubs,
              subtitle: t.settings.showServerNameOnHubsDescription,
            ),
          ],
        ),
        _TaggedRowsSection(),
      ],
    );
  }

  /// Locked to Details and greyed out while the home hero is actually
  /// showing not-yet-owned Seerr trending titles (BACKLOG-D16) — those
  /// can't be played directly, so every hero slide needs to open details
  /// uniformly while that's the case. The user's own persisted choice
  /// isn't touched, just overridden for display/behavior while locked —
  /// re-enabled automatically once Seerr's disconnected or the hero
  /// toggle's off again.
  Widget _continueWatchingActionSelector() {
    return Consumer<SeerrProvider>(
      builder: (context, seerr, _) {
        // BACKLOG-Q2 follow-up: must match the same per-profile pref the
        // hero carousel itself reads, or this lock can drift out of sync
        // with what's actually showing.
        final profileId = context.read<ActiveProfileProvider>().activeId;
        final includeSeerrInHero = profileId == null
            ? SettingsService.instance.read(SettingsService.includeSeerrInHero)
            : SettingsService.instance.read(SettingsService.includeSeerrInHeroForProfile(profileId));
        final locked = seerr.isConfigured && includeSeerrInHero;
        return SettingSelectionTile<ContinueWatchingAction, ContinueWatchingAction>(
          pref: SettingsService.continueWatchingAction,
          icon: Symbols.play_circle_rounded,
          title: t.settings.continueWatchingAction,
          disabledSubtitle: t.settings.continueWatchingActionLockedBySeerrHero,
          enabled: !locked,
          selectedOverride: locked ? ContinueWatchingAction.details : null,
          options: [
            DialogOption(value: ContinueWatchingAction.play, title: t.settings.continueWatchingPlay),
            DialogOption(value: ContinueWatchingAction.details, title: t.settings.continueWatchingDetails),
          ],
          decode: (v) => v,
          encode: (v) => v,
        );
      },
    );
  }
}

/// BACKLOG-P1-P7: entirely Jellyfin-only (Plex has its own native
/// collection-pinning), so this whole section hides itself when no
/// connected server is actually Jellyfin — no point showing controls for a
/// feature that can never do anything for a Plex-only setup.
///
/// BACKLOG-Q2: Row Source/Tag/Limit are scoped per active profile — a
/// reported bug found that these were plain global prefs, so setting the
/// tag while one profile was active changed what every other profile saw
/// too. Each tile below resolves a per-profile [Pref] via
/// `SettingsService.*ForProfile(profileId)` instead of the bare global
/// consts (the master on/off toggle — SettingsService.showJellyfinCollectionRows,
/// moved out of this screen and into jf-scrunchee-plugin v1.6.0.0+'s
/// per-user "Collection rows" section, 2026-09-09 — stays global here;
/// only the Source/Tag/Limit choices themselves are profile-scoped).
///
/// BACKLOG-U10 (2026-09-10): the manual Source/Tag/Limit editor below is
/// wrapped in [PluginGatedSetting] — once a plugin sync currently supplies
/// this profile's collection-row config (and the user hasn't pinned it back
/// to manual via the "Managed by Scrunchee Plugin" settings page's override
/// toggle), it's hidden entirely rather than replaced by a notice — that
/// page is now the single place to see what's managed. Plugin v1.8.0.0
/// added its own admin-side source/tag picker per Jellyfin user; leaving
/// this local editor live at the same time let the two silently disagree
/// about which value was actually in effect (original bug report).
class _TaggedRowsSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<MultiServerProvider>(
      builder: (context, multiServer, _) {
        final hasJellyfin = multiServer.serverManager.onlineClients.values.any((c) => c is JellyfinClient);
        if (!hasJellyfin) return const SizedBox.shrink();

        final profileId = context.read<ActiveProfileProvider>().activeId;

        return SettingsGroup(
          children: [
            PluginGatedSetting(
              fieldName: ScrunchManagedField.homeRowOrder,
              builder: (context) => SettingNavigationTile(
                icon: Symbols.reorder_rounded,
                title: t.settings.homeRowOrder,
                subtitle: t.settings.homeRowOrderDescription,
                destinationBuilder: (context) => const HomeRowOrderScreen(),
              ),
            ),
            SettingsBuilder(
              prefs: const [SettingsService.showJellyfinCollectionRows],
              builder: (context) {
                if (!SettingsService.instance.read(SettingsService.showJellyfinCollectionRows)) {
                  return const SizedBox.shrink();
                }
                return PluginGatedSetting(
                  fieldName: ScrunchManagedField.collectionRows,
                  builder: (context) => Column(
                    children: [_rowSourceTile(profileId), _sourceInstructions(profileId), _tagRowFields(profileId)],
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  EnumPref<TaggedRowSource> _sourcePref(String? profileId) =>
      profileId == null ? SettingsService.taggedRowSource : SettingsService.taggedRowSourceForProfile(profileId);

  StringPref _tagNamePref(String? profileId) =>
      profileId == null ? SettingsService.taggedRowTagName : SettingsService.taggedRowTagNameForProfile(profileId);

  IntPref _tagLimitPref(String? profileId) =>
      profileId == null ? SettingsService.taggedRowTagLimit : SettingsService.taggedRowTagLimitForProfile(profileId);

  Widget _rowSourceTile(String? profileId) => SettingSelectionTile<TaggedRowSource, TaggedRowSource>(
    pref: _sourcePref(profileId),
    icon: Symbols.swap_horiz_rounded,
    title: t.settings.taggedRowSource,
    description: t.settings.taggedRowSourceDescription,
    options: [
      DialogOption(value: TaggedRowSource.collections, title: t.settings.taggedRowSourceCollections),
      DialogOption(value: TaggedRowSource.playlists, title: t.settings.taggedRowSourcePlaylists),
      DialogOption(value: TaggedRowSource.tags, title: t.settings.taggedRowSourceTags),
    ],
    decode: (v) => v,
    encode: (v) => v,
  );

  String _instructionsFor(TaggedRowSource source) => switch (source) {
    TaggedRowSource.collections => t.settings.taggedRowInstructionsCollections,
    TaggedRowSource.playlists => t.settings.taggedRowInstructionsPlaylists,
    TaggedRowSource.tags => t.settings.taggedRowInstructionsTags,
  };

  Widget _sourceInstructions(String? profileId) {
    return SettingValueBuilder<TaggedRowSource>(
      pref: _sourcePref(profileId),
      builder: (context, source, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            _instructionsFor(source),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        );
      },
    );
  }

  Widget _tagRowFields(String? profileId) {
    return SettingValueBuilder<TaggedRowSource>(
      pref: _sourcePref(profileId),
      builder: (context, source, _) {
        if (source != TaggedRowSource.tags) return const SizedBox.shrink();
        return Column(children: [_tagNameTile(profileId), _tagLimitTile(profileId)]);
      },
    );
  }

  Widget _tagNameTile(String? profileId) {
    return SettingValueBuilder<String>(
      pref: _tagNamePref(profileId),
      builder: (context, value, _) {
        return ListTile(
          leading: const AppIcon(Symbols.sell_rounded, fill: 1),
          title: Text(t.settings.taggedRowTagName),
          subtitle: Text(value.isEmpty ? t.settings.taggedRowTagNameDescription : value),
          trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
          onTap: () => _showTagPickerDialog(context, current: value, profileId: profileId),
        );
      },
    );
  }

  Widget _tagLimitTile(String? profileId) => SettingNumberTile(
    pref: _tagLimitPref(profileId),
    icon: Symbols.format_list_numbered_rounded,
    title: t.settings.taggedRowTagLimit,
    subtitleBuilder: (count) => t.settings.taggedRowTagLimitDescription(count: count),
    labelText: t.settings.taggedRowTagLimit,
    suffixText: '',
    min: 1,
    max: 50,
  );

  Future<void> _showTagPickerDialog(BuildContext context, {required String current, required String? profileId}) async {
    final aggregation = context.read<MultiServerProvider>().aggregationService;
    final result = await showAppPopup<String>(
      context: context,
      builder: (_) => TagPickerDialog(
        title: t.settings.taggedRowTagName,
        description: t.settings.taggedRowTagNameDescription,
        hint: t.settings.taggedRowTagNameHint,
        initialValue: current,
        fetchAvailableTags: aggregation.fetchAvailableTagsFromAllServers,
      ),
    );
    if (result != null) {
      await SettingsService.instance.write(_tagNamePref(profileId), result);
    }
  }
}
