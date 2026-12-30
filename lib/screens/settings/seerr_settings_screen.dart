import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../connection/request_service_registry.dart';
import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../i18n/strings.g.dart';
import '../../mixins/controller_disposer_mixin.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile_request_service_registry.dart';
import '../../providers/seerr_provider.dart';
import '../../services/jellyfin_client.dart';
import '../../services/scrunch_sync_client.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/seerr_auto_connect_service.dart';
import '../../services/settings_service.dart';
import '../../utils/provider_extensions.dart';
import '../../utils/scrunch_sync_failure_text.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/centred_sliver.dart';
import '../../widgets/loading_indicator_box.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/request_label_tiles.dart';
import '../../widgets/seerr_status_badge.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_section.dart';
import '../../widgets/settings_builder.dart';
import 'async_form_state_mixin.dart';

/// The server's single Seerr connection, and the active profile's own
/// binding to it.
///
/// BACKLOG-D1 (2026-09-08): the original per-profile email+password login
/// screen was replaced with a connect flow keyed on a Seerr user id — no
/// password ever entered. That id is an admin-entered mapping, never
/// resolved or auto-created via Seerr's own Jellyfin-linking mechanism
/// (Seerr accounts stay fully independent/local, per the admin's explicit
/// direction). Two ways to supply the base URL/API key/mapped id: synced
/// from the Jellyfin plugin's own admin-managed mapping (`BACKLOG-G1`, no
/// typing at all here), or entered manually for a server without the
/// plugin installed (follow-up, 2026-09-08 — the plugin path alone left no
/// fallback).
class SeerrSettingsScreen extends StatefulWidget {
  const SeerrSettingsScreen({super.key});

  @override
  State<SeerrSettingsScreen> createState() => _SeerrSettingsScreenState();
}

class _SeerrSettingsScreenState extends State<SeerrSettingsScreen> with AsyncFormStateMixin, ControllerDisposerMixin {
  static const _autoConnectService = SeerrAutoConnectService();

  late final _manualBaseUrlController = createTextEditingController();
  late final _manualApiKeyController = createTextEditingController();
  late final _manualSeerrUserIdController = createTextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_loadExistingBaseUrl());
  }

  /// Pre-fills the base URL from any already-stored connection (e.g. set up
  /// via a prior plugin sync) so it's visible/editable here too. Deliberately
  /// does NOT pre-fill the API key field, even though it's stored — this is
  /// a full-admin Seerr credential (see `RequestServiceConnections.apiKey`'s
  /// doc comment); leaving it blank means changing it always requires
  /// re-entering it, rather than ever rendering the decrypted value back
  /// into an editable text field's plain in-memory state.
  Future<void> _loadExistingBaseUrl() async {
    final connections = await context.read<RequestServiceRegistry>().list();
    // A plugin connection's address is the plugin's proxy, not Seerr's own.
    if (!mounted || connections.isEmpty || connections.first.linkedConnectionId != null) return;
    setState(() => _manualBaseUrlController.text = connections.first.baseUrl);
  }

  /// Pulls the base URL/API key and this profile's own mapped Seerr user id
  /// from the Jellyfin plugin's admin config — the mapping itself lives
  /// entirely in the plugin, never resolved or created against Seerr.
  Future<void> _connectViaPlugin() async {
    final mediaClient = context.tryGetMediaClientWithFallback(null);
    if (mediaClient is! JellyfinClient) {
      setErrorText(t.seerr.connectNoJellyfin);
      return;
    }
    final profileId = context.read<ActiveProfileProvider>().activeId;
    if (profileId == null) return;

    await runAsync<void>(() async {
      final syncClient = ScrunchSyncClient(
        baseUrl: mediaClient.connection.baseUrl,
        accessToken: mediaClient.connection.accessToken,
        deviceId: mediaClient.connection.deviceId,
      );
      final fetched = await syncClient.fetchKeysOrReason();
      syncClient.dispose();
      final keys = fetched.keys;

      if (fetched.failure case final failure?) {
        throw StateError(scrunchSyncUnreachableText(failure, status: fetched.status));
      }
      if (keys == null || !keys.seerrViaProxy) {
        throw StateError(t.seerr.connectNotConfigured);
      }
      if (keys.seerrUserId == null) {
        throw StateError(t.seerr.connectNoMapping);
      }
      if (!mounted) return;

      final result = await _autoConnectService.connectViaPlugin(
        registry: context.read<RequestServiceRegistry>(),
        profileRegistry: context.read<ProfileRequestServiceRegistry>(),
        profileId: profileId,
        seerrUserId: keys.seerrUserId!,
        jellyfinConnectionId: mediaClient.connection.id,
        jellyfinBaseUrl: mediaClient.connection.baseUrl,
      );
      await _afterConnect(result);
      if (mounted) setState(() => _manualBaseUrlController.text = keys.seerrBaseUrl);
    }, errorMapper: (e) => e is StateError ? e.message : t.seerr.connectFailed(error: e.toString()));
  }

  /// Fallback for a server with no Jellyfin plugin installed at all — same
  /// underlying connect, just every value (including the Seerr user id
  /// itself, since there's no plugin to hold the mapping) typed in by hand.
  /// Doesn't need a Jellyfin connection at all, unlike [_connectViaPlugin].
  Future<void> _connectManually() async {
    final profileId = context.read<ActiveProfileProvider>().activeId;
    if (profileId == null) return;
    final baseUrl = _manualBaseUrlController.text.trim();
    final apiKey = _manualApiKeyController.text.trim();
    final seerrUserId = int.tryParse(_manualSeerrUserIdController.text.trim());
    if (baseUrl.isEmpty || apiKey.isEmpty || seerrUserId == null) {
      setErrorText(t.seerr.manualFieldsRequired);
      return;
    }

    await runAsync<void>(() async {
      await _connect(profileId: profileId, seerrUserId: seerrUserId, baseUrl: baseUrl, apiKey: apiKey);
      // Don't linger the sensitive value in this field's live state any
      // longer than needed — same reasoning as never pre-filling it.
      _manualApiKeyController.clear();
    }, errorMapper: (e) => t.seerr.connectFailed(error: e.toString()));
  }

  /// Shared connect path for both [_connectViaPlugin] and [_connectManually]
  /// — persists the connection via [SeerrAutoConnectService], then rebinds
  /// [SeerrProvider] (which is what actually verifies the id/key combination
  /// works, surfacing a bad mapping as "not connected" rather than here).
  /// Throws (via [SeerrAutoConnectResult.error]) so both callers' `runAsync`
  /// error mapping applies uniformly.
  Future<void> _connect({
    required String profileId,
    required int seerrUserId,
    required String baseUrl,
    required String apiKey,
  }) async {
    final result = await _autoConnectService.connect(
      registry: context.read<RequestServiceRegistry>(),
      profileRegistry: context.read<ProfileRequestServiceRegistry>(),
      profileId: profileId,
      seerrUserId: seerrUserId,
      seerrBaseUrl: baseUrl,
      seerrApiKey: apiKey,
    );
    await _afterConnect(result);
  }

  /// Rebinds [SeerrProvider] after either connect path, throwing on failure
  /// so the callers' `runAsync` error mapping applies.
  Future<void> _afterConnect(SeerrAutoConnectResult result) async {
    if (!result.success) {
      throw StateError(result.error ?? 'Unknown error');
    }

    if (!mounted) return;
    await context.read<SeerrProvider>().reloadConnection();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.seerr.connectSuccess)));
  }

  Future<void> _remove() async {
    final connections = await context.read<RequestServiceRegistry>().list();
    if (connections.isEmpty) return;
    final connection = connections.first;
    await runAsync<void>(() async {
      await context.read<RequestServiceRegistry>().remove(connection.id);
      if (!mounted) return;
      await context.read<SeerrProvider>().reloadConnection();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.seerr.removed)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seerr = context.watch<SeerrProvider>();
    final presentation = seerrConnectionStatusPresentation(seerr.connectionStatus, baseUrl: seerr.baseUrl);
    // BACKLOG-Q2 follow-up: same per-profile scoping as the tagged-row
    // settings — each profile can independently choose whether/how much
    // Seerr content shows on their own Home.
    final profileId = context.read<ActiveProfileProvider>().activeId;
    final showSeerrRowsOnHomePref = profileId == null
        ? SettingsService.showSeerrRowsOnHome
        : SettingsService.showSeerrRowsOnHomeForProfile(profileId);
    final requestNotificationsPref = profileId == null
        ? SettingsService.requestNotifications
        : SettingsService.requestNotificationsForProfile(profileId);
    final includeSeerrInHeroPref = profileId == null
        ? SettingsService.includeSeerrInHero
        : SettingsService.includeSeerrInHeroForProfile(profileId);
    final seerrHeroMovieCountPref = profileId == null
        ? SettingsService.seerrHeroMovieCount
        : SettingsService.seerrHeroMovieCountForProfile(profileId);
    final seerrHeroTvCountPref = profileId == null
        ? SettingsService.seerrHeroTvCount
        : SettingsService.seerrHeroTvCountForProfile(profileId);
    return FocusedScrollScaffold(
      maxContentWidth: settingsMaxContentWidth,
      title: Text(t.seerr.screenTitle),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                Text(t.seerr.sectionDescription, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: .min,
                  children: [
                    AppIcon(presentation.icon, size: 18, color: presentation.color(theme.colorScheme)),
                    const SizedBox(width: 6),
                    Text(
                      presentation.label,
                      style: theme.textTheme.labelLarge?.copyWith(color: presentation.color(theme.colorScheme)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // BACKLOG-U10 (2026-09-10): once the plugin currently manages
                // this profile's Seerr connection (and it's not pinned back
                // to manual via the "Managed by Scrunchee Plugin" page's override),
                // auto-sync already connects it every cold start/Sync Now —
                // both the plugin button and the manual form become
                // redundant, and risk silently disagreeing with each other
                // the same way the collection-rows editor used to.
                PluginGatedSetting(
                  fieldName: ScrunchManagedField.seerrConnection,
                  builder: (context) => Column(
                    crossAxisAlignment: .stretch,
                    children: [
                      Text(t.seerr.connectViaPluginDescription, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 12),
                      FocusableButton(
                        useBackgroundFocus: true,
                        onPressed: busy ? null : _connectViaPlugin,
                        child: FilledButton.icon(
                          onPressed: busy ? null : _connectViaPlugin,
                          icon: busy ? const LoadingIndicatorBox() : const AppIcon(Symbols.sync_rounded, fill: 1),
                          label: Text(t.seerr.connectViaPlugin),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Divider(),
                      const SizedBox(height: 16),
                      Text(t.seerr.connectManually, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Text(t.seerr.connectManuallyDescription, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 12),
                      FocusableTextFormField(
                        controller: _manualBaseUrlController,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        enableSuggestions: false,
                        enabled: !busy,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: t.seerr.manualBaseUrl,
                          hintText: t.seerr.manualBaseUrlHint,
                          prefixIcon: const AppIcon(Symbols.link_rounded, fill: 1),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FocusableTextFormField(
                        controller: _manualApiKeyController,
                        obscureText: true,
                        enabled: !busy,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: t.seerr.manualApiKey,
                          prefixIcon: const AppIcon(Symbols.key_rounded, fill: 1),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FocusableTextFormField(
                        controller: _manualSeerrUserIdController,
                        keyboardType: TextInputType.number,
                        enabled: !busy,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: busy ? null : (_) => _connectManually(),
                        decoration: InputDecoration(
                          labelText: t.seerr.manualSeerrUserId,
                          hintText: t.seerr.manualSeerrUserIdHint,
                          prefixIcon: const AppIcon(Symbols.person_rounded, fill: 1),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FocusableButton(
                        useBackgroundFocus: true,
                        onPressed: busy ? null : _connectManually,
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : _connectManually,
                          icon: busy ? const LoadingIndicatorBox() : const AppIcon(Symbols.link_rounded, fill: 1),
                          label: Text(t.seerr.connectManually),
                        ),
                      ),
                    ],
                  ),
                ),
                if (seerr.isConfigured) ...[
                  const SizedBox(height: 12),
                  FocusableButton(
                    useBackgroundFocus: true,
                    onPressed: busy ? null : _remove,
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : _remove,
                      icon: const AppIcon(Symbols.link_off_rounded, fill: 1),
                      label: Text(t.seerr.remove),
                    ),
                  ),
                ],
                if (errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
        // Below the connection: what Seerr does on the home screen and what the request buttons say, as sections.
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SettingsSection(
                title: t.settings.seerrHomeSection,
                description: t.settings.seerrHomeSectionDescription,
                children: [
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.showSeerrRowsOnHome,
                    builder: (context) => SettingSwitchTile(
                      pref: showSeerrRowsOnHomePref,
                      icon: Symbols.movie_filter_rounded,
                      title: t.settings.showSeerrRowsOnHome,
                      subtitle: t.settings.showSeerrRowsOnHomeDescription,
                    ),
                  ),
                ],
              ),
              SettingsBuilder(
                prefs: [includeSeerrInHeroPref],
                builder: (context) => SwitchWithOptions(
                  title: t.settings.seerrHeroSection,
                  description: t.settings.seerrHeroSectionDescription,
                  switchRow: PluginGatedSetting(
                    fieldName: ScrunchManagedField.includeSeerrInHero,
                    builder: (context) => SettingSwitchTile(
                      pref: includeSeerrInHeroPref,
                      icon: Symbols.featured_play_list_rounded,
                      title: t.settings.includeSeerrInHero,
                      subtitle: t.settings.includeSeerrInHeroDescription,
                    ),
                  ),
                  optionsVisible: context.settingsRead(includeSeerrInHeroPref),
                  optionsTitle: t.settings.seerrHeroOptions,
                  optionsDescription: t.settings.seerrHeroOptionsDescription,
                  options: [
                    SettingNumberTile(
                      pref: seerrHeroMovieCountPref,
                      icon: Symbols.movie_rounded,
                      title: t.settings.seerrHeroMovieCount,
                      subtitleBuilder: (count) => t.settings.seerrHeroMovieCountDescription(count: count),
                      labelText: t.settings.seerrHeroMovieCount,
                      suffixText: '',
                      min: 0,
                      max: 10,
                    ),
                    SettingNumberTile(
                      pref: seerrHeroTvCountPref,
                      icon: Symbols.tv_rounded,
                      title: t.settings.seerrHeroTvCount,
                      subtitleBuilder: (count) => t.settings.seerrHeroTvCountDescription(count: count),
                      labelText: t.settings.seerrHeroTvCount,
                      suffixText: '',
                      min: 0,
                      max: 10,
                    ),
                  ],
                ),
              ),
              SettingsSection(
                title: t.settings.requestNotificationsSection,
                description: t.settings.requestNotificationsSectionDescription,
                children: [
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.requestNotifications,
                    builder: (context) => SettingSwitchTile(
                      pref: requestNotificationsPref,
                      icon: Symbols.notifications_rounded,
                      title: t.settings.requestNotifications,
                      subtitle: t.settings.requestNotificationsDescription,
                    ),
                  ),
                ],
              ),
              SettingsSection(
                title: t.settings.seerrRequestButtonsSection,
                description: t.settings.seerrRequestButtonsSectionDescription,
                children: [
                  PluginGatedSetting(
                    fieldName: ScrunchManagedField.requestLabels,
                    builder: (context) => const RequestLabelTiles(),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }
}
