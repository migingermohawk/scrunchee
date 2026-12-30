import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../models/trackers/device_code.dart';
import '../../providers/trakt_account_provider.dart';
import '../../providers/trakt_friends_activity_provider.dart';
import '../../providers/trakt_recommendations_provider.dart';
import '../../services/settings_service.dart';
import '../../services/trackers/tracker_constants.dart';
import '../../services/trakt/trakt_scrobble_service.dart';
import '../../services/trackers/tracker_settings.dart';
import '../../services/trakt/trakt_tracker.dart';
import '../../utils/dialogs.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/device_code_dialog.dart';
import '../../widgets/settings_page.dart';
import 'tracker_account_settings_body.dart';
import 'tracker_capability_settings.dart';
import 'tracker_connect_launcher.dart';

Future<void> startTraktConnection(BuildContext context) {
  final account = context.read<TraktAccountProvider>();
  final name = t.trakt.title;
  return launchTrackerConnect<DeviceCode>(
    context,
    isBusyOrConnected: account.isConnecting || account.isConnected,
    serviceName: name,
    connect: (cb) => account.connect(onCodeReady: cb),
    onCancel: account.cancelConnect,
    buildDialog: (code, cancel) => DeviceCodeDialog(code: code, serviceName: name, onCancel: cancel),
    urlFor: (code) => code.verificationUrlComplete ?? code.verificationUrl,
  );
}

class TraktSettingsScreen extends StatelessWidget {
  const TraktSettingsScreen({super.key});

  Future<void> _clearFriendsActivityCache(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.trakt.clearFriendsActivityCache,
      message: t.trakt.clearFriendsActivityCacheDescription,
      confirmText: t.common.clear,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<TraktFriendsActivityProvider>().clearCache();
    if (context.mounted) showSuccessSnackBar(context, t.settings.clearCacheSuccess);
  }

  Future<void> _disconnect(BuildContext context, TraktAccountProvider account) async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.trakt.disconnectConfirm,
      message: t.trakt.disconnectConfirmBody,
      confirmText: t.common.disconnect,
      isDestructive: true,
    );
    if (!confirmed) return;
    await account.disconnect();
    // build()'s post-frame handler pops the screen once the provider rebuilds
    // with isConnected == false — don't pop here too.
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TraktAccountProvider>(
      builder: (context, account, _) {
        // Safety net: if we end up here while not connected (e.g. refresh failed
        // in the background and cleared the session), bail out. The settings
        // tile is the only supported entry point for the unauthed flow.
        if (!account.isConnected) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).pop();
          });
          return SettingsPage.slivers(
            title: Text(t.trakt.title),
            slivers: const [SliverFillRemaining(child: SizedBox.shrink())],
          );
        }

        final username = account.username;
        return TrackerAccountSettingsBody(
          title: Text(t.trakt.title),
          accountTitle: username != null ? t.trakt.connectedAs(username: username) : t.trakt.connected,
          accountSubtitle: t.trakt.connected,
          service: TrackerService.trakt,
          capabilities: TrackerCapabilitySettings(
            tracker: TraktTracker.instance,
            onChanged: (capability, value) async {
              if (capability == TrackerCapability.scrobble)
                await TraktScrobbleService.instance.setEnabled(value == true);
            },
          ),
          toggles: [
            TrackerSettingsToggle(
              pref: SettingsService.showTraktRecommendations,
              icon: Symbols.recommend_rounded,
              title: t.trakt.recommendations,
              subtitle: t.trakt.recommendationsDescription,
              onAfterWrite: (_) => context.read<TraktRecommendationsProvider>().onToggleChanged(),
            ),
            TrackerSettingsToggle(
              pref: SettingsService.showTraktFriendsActivity,
              icon: Symbols.group_rounded,
              title: t.trakt.friendsActivity,
              subtitle: t.trakt.friendsActivityDescription,
              onAfterWrite: (_) => context.read<TraktFriendsActivityProvider>().onToggleChanged(),
            ),
          ],
          extraBehaviorTiles: [
            ListTile(
              leading: const AppIcon(Symbols.cleaning_services_rounded, fill: 1),
              title: Text(t.trakt.clearFriendsActivityCache),
              subtitle: Text(t.trakt.clearFriendsActivityCacheDescription),
              trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
              onTap: () => unawaited(_clearFriendsActivityCache(context)),
            ),
          ],
          onDisconnect: () => _disconnect(context, account),
        );
      },
    );
  }
}
