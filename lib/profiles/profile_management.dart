import '../services/settings_service.dart';
import 'profile.dart';

/// Which profiles the signed-in person may manage (BACKLOG-AA88), from the
/// plugin: [none] (switching only), [own] (the profile they are signed in as:
/// picture, PIN, server connections, sign out) or [all]. [all] without a
/// plugin, so nothing changes until it is lowered; admins are always [all].
enum ProfileManagement {
  none,
  own,
  all;

  static ProfileManagement parse(String? value) => switch (value) {
    'none' => ProfileManagement.none,
    'own' => ProfileManagement.own,
    _ => ProfileManagement.all,
  };

  /// The setting for the profile with [activeProfileId] (the server one when null).
  static ProfileManagement of(String? activeProfileId) {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return ProfileManagement.all;
    final pref = activeProfileId == null
        ? SettingsService.profileManagement
        : SettingsService.profileManagementForProfile(activeProfileId);
    return parse(settings.read(pref));
  }

  /// Whether [profile] may be managed by the person signed in as [activeProfileId].
  bool mayManage(Profile profile, String? activeProfileId) => switch (this) {
    ProfileManagement.none => false,
    ProfileManagement.own => profile.id == activeProfileId,
    ProfileManagement.all => true,
  };

  /// Whether the signed-in person may open "My profile" at all.
  bool get mayManageOwn => this != ProfileManagement.none;
}
