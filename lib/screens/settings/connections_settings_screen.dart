import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile.dart';
import '../../services/settings_service.dart';
import '../../utils/dialogs.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import '../profile/profile_switch_screen.dart';
import '../profile/profile_teardown.dart';
import 'add_connection_screen.dart';
import '../../navigation/tab_navigator.dart';

/// Extracted from the main Settings screen (BACKLOG-I1): what was an inline
/// "Connections" section is now its own screen, reached via a single
/// navigable tile — mirrors the pattern every other Settings section (e.g.
/// Seerr) already uses.
class ConnectionsSettingsScreen extends StatelessWidget {
  const ConnectionsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final active = context.select<ActiveProfileProvider, Profile?>((p) => p.active);
    final subtitle = active == null
        ? t.connections.addConnectionSubtitleNoProfile
        : t.connections.addConnectionSubtitleScoped(displayName: active.displayName);

    // BACKLOG-AA88: the plugin can switch "Remove all accounts and profiles"
    // off per server or per person; it is on without a plugin.
    final profileId = context.select<ActiveProfileProvider, String?>((p) => p.active?.id);
    final allowRemoveAllPref = profileId == null
        ? SettingsService.allowRemoveAllAccounts
        : SettingsService.allowRemoveAllAccountsForProfile(profileId);

    return SettingsPage(
      title: Text(t.connections.sectionTitle),
      children: [
        SettingsBuilder(
          prefs: [allowRemoveAllPref],
          builder: (context) => SettingsGroup(
            children: [
              // Connections are managed per-profile (via the Profiles section
              // and each profile's detail screen). The shortcut here just
              // opens the picker scoped to the active profile so users can
              // add a Plex account, Jellyfin server, or borrow from another
              // profile.
              SettingNavigationTile(
                icon: Symbols.add_link_rounded,
                title: t.connections.addConnection,
                subtitle: subtitle,
                onTap: () {
                  final active = context.read<ActiveProfileProvider>().active;
                  // Signing in always covers the navigation (Feature 76).
                  unawaited(
                    pushFullScreen(
                      context,
                      MaterialPageRoute(builder: (_) => AddConnectionScreen(targetProfile: active)),
                    ),
                  );
                },
              ),
              _buildProfilesTile(context),
              if (context.settingsRead(allowRemoveAllPref))
                SettingNavigationTile(
                  icon: Symbols.logout_rounded,
                  title: t.profiles.removeAllAccounts,
                  subtitle: t.profiles.removeAllAccountsDescription,
                  onTap: () => unawaited(_removeAllAccounts(context)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _removeAllAccounts(BuildContext context) async {
    final confirmed = await showConfirmDialog(
      context,
      title: t.profiles.removeAllAccounts,
      message: t.profiles.removeAllAccountsConfirm,
      confirmText: t.profiles.removeAllAccounts,
      isDestructive: true,
    );
    if (confirmed && context.mounted) await logoutAllProfiles(context);
  }

  Widget _buildProfilesTile(BuildContext context) {
    // ActiveProfileProvider already merges local rows with virtual Plex
    // Home profiles — counting only the local DB rows made every Plex Home
    // server read as a single profile here. `context.select` keeps
    // rebuilds scoped to actual count/name changes.
    final count = context.select<ActiveProfileProvider, int>((p) => p.profiles.length);
    final activeName = context.select<ActiveProfileProvider, String?>((p) => p.active?.displayName);
    final subtitle = count <= 1
        ? t.profiles.summarySingle
        : (activeName != null
              ? t.profiles.summaryMultipleWithActive(count: count, activeName: activeName)
              : t.profiles.summaryMultiple(count: count));
    return SettingNavigationTile(
      icon: Symbols.group_rounded,
      title: t.profiles.sectionTitle,
      subtitle: subtitle,
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute(builder: (_) => const ProfileSwitchScreen())),
    );
  }
}
