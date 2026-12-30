import '../../models/trackers/tracker_context.dart';
import '../base_shared_preferences_service.dart';
import '../settings_service.dart';
import 'tracker_constants.dart';

/// Everything a tracker can be asked to do (Feature 41 / BACKLOG-AA26). A
/// tracker declares the subset it supports (`Tracker.capabilities`); the
/// settings UI, the plugin fields and every fan-out are driven from that, so
/// a new tracker only has to implement its own class.
enum TrackerCapability { scrobble, watchState, rate, readComments, writeComments }

/// Which marks a tracker's watch-state capability accepts. Library-scoped
/// marks double up with an external pipeline that already forwards library
/// plays (e.g. Jellyfin → Crosswatch → scrob), so this is per tracker and set
/// by hand (or by the plugin) — no tracker-specific default beyond migrating
/// what an older toggle already did.
enum WatchStateScope {
  off,
  library,
  discovery,
  both;

  bool covers(WatchOrigin origin) => switch (this) {
    WatchStateScope.off => false,
    WatchStateScope.library => origin == WatchOrigin.library,
    WatchStateScope.discovery => origin == WatchOrigin.discovery,
    WatchStateScope.both => true,
  };
}

/// Per-profile, live-read tracker capability settings.
///
/// New capability toggles start Off (user decision 2026-10-13: no defaults,
/// set by hand or by the plugin). The handful that already existed as older
/// toggles fall back to that toggle's current value until written, so nothing
/// that works today silently stops:
/// - Trakt scrobble ← `enableTraktScrobble`
/// - Trakt watch state ← `enableTraktWatchedSync` (on = Library, what it did)
/// - Simkl scrobble / watch state ← `enableSimklScrobble` (it gated both)
/// - Trakt/Simkl rate ← on (the rating sheet always offered them)
/// - Trakt/scrob read comments ← the existing `show*Comments` prefs (these
///   *are* those prefs, not copies — the Comments settings page edits the
///   same keys)
/// - scrob write comments ← its read toggle (posting was available whenever
///   scrob comments were shown)
class TrackerSettings {
  TrackerSettings._();

  /// The active profile, set from the profile session seam
  /// (`ProfileSessionScreen`). Singletons (trackers, sync services) read
  /// through this so a profile switch is picked up without a rebind.
  static String? activeProfileId;

  static String _suffix(String? profileId) => profileId == null ? '' : '_$profileId';

  static Pref<bool> capabilityPref(TrackerService service, TrackerCapability capability, {String? profileId}) {
    assert(capability != TrackerCapability.watchState, 'use watchScopePref');
    if (capability == TrackerCapability.readComments) {
      final existing = _readCommentsPref(service, profileId);
      if (existing != null) return existing;
    }
    return BoolPref(
      'tracker_${service.name}_${capability.name}${_suffix(profileId)}',
      defaultValueProvider: () => _legacyDefault(service, capability, profileId),
    );
  }

  static EnumPref<WatchStateScope> watchScopePref(TrackerService service, {String? profileId}) => EnumPref(
    'tracker_${service.name}_watchState${_suffix(profileId)}',
    values: WatchStateScope.values,
    defaultValueProvider: () => _legacyWatchScope(service),
  );

  static Pref<bool>? _readCommentsPref(TrackerService service, String? profileId) => switch (service) {
    TrackerService.trakt =>
      profileId == null ? SettingsService.showTraktComments : SettingsService.showTraktCommentsForProfile(profileId),
    TrackerService.scrob =>
      profileId == null ? SettingsService.showScrobComments : SettingsService.showScrobCommentsForProfile(profileId),
    TrackerService.simkl => null,
  };

  static bool _legacyDefault(TrackerService service, TrackerCapability capability, String? profileId) {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return false;
    return switch ((service, capability)) {
      (TrackerService.trakt, TrackerCapability.scrobble) => settings.read(SettingsService.enableTraktScrobble),
      (TrackerService.simkl, TrackerCapability.scrobble) => settings.read(SettingsService.enableSimklScrobble),
      (TrackerService.trakt, TrackerCapability.rate) => true,
      (TrackerService.simkl, TrackerCapability.rate) => true,
      (TrackerService.scrob, TrackerCapability.writeComments) => settings.read(
        capabilityPref(TrackerService.scrob, TrackerCapability.readComments, profileId: profileId),
      ),
      _ => false,
    };
  }

  static WatchStateScope _legacyWatchScope(TrackerService service) {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return WatchStateScope.off;
    final legacyOn = switch (service) {
      TrackerService.trakt => settings.read(SettingsService.enableTraktWatchedSync),
      TrackerService.simkl => settings.read(SettingsService.enableSimklScrobble),
      TrackerService.scrob => false,
    };
    return legacyOn ? WatchStateScope.library : WatchStateScope.off;
  }

  /// Live read for the active profile.
  static bool isEnabled(TrackerService service, TrackerCapability capability) {
    if (capability == TrackerCapability.watchState) return watchScope(service) != WatchStateScope.off;
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return false;
    return settings.read(capabilityPref(service, capability, profileId: activeProfileId));
  }

  static WatchStateScope watchScope(TrackerService service) {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return WatchStateScope.off;
    return settings.read(watchScopePref(service, profileId: activeProfileId));
  }

  /// Every pref a tracker's settings page / plugin sync writes, for
  /// listenables and settings export.
  static List<Pref<Object?>> prefsFor(TrackerService service, Set<TrackerCapability> capabilities, String? profileId) =>
      [
        for (final capability in capabilities)
          if (capability == TrackerCapability.watchState)
            watchScopePref(service, profileId: profileId)
          else
            capabilityPref(service, capability, profileId: profileId),
      ];
}
