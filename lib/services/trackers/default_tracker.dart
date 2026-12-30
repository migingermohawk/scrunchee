import '../settings_service.dart';
import 'tracker.dart';
import 'tracker_constants.dart';
import 'tracker_registry.dart';
import 'tracker_settings.dart';

/// Feature 42 / BACKLOG-AA34: the profile's default tracker — the one
/// Discovery reads watched titles back from (`DiscoverWatchedCache`)
/// instead of keeping its own marked-watched list. Marks still go to every
/// tracker whose watch-state scope covers them; only the read is the
/// default's. Plugin-managed (server default + per-user override).
class DefaultTracker {
  DefaultTracker._();

  static StringPref pref(String? profileId) => profileId == null
      ? SettingsService.discoveryDefaultTracker
      : SettingsService.discoveryDefaultTrackerForProfile(profileId);

  /// Every tracker that can be the default: any that can read its watched
  /// list back.
  static List<Tracker> get candidates => [
    for (final t in TrackerRegistry.all)
      if (t is WatchedListTracker) t,
  ];

  /// The chosen service, or null when none is chosen (or this app version
  /// doesn't have it).
  static TrackerService? chosen(String? profileId) {
    final name = SettingsService.instanceOrNull?.read(pref(profileId)) ?? '';
    return TrackerService.values.where((s) => s.name == name).firstOrNull;
  }

  /// The default tracker when one is chosen, connected and able to read its
  /// watched list; null means Discovery keeps its own list (today's
  /// behaviour).
  static Tracker? of(String? profileId) {
    final service = chosen(profileId);
    if (service == null) return null;
    final tracker = TrackerRegistry.byService(service);
    return tracker != null && tracker is WatchedListTracker && tracker.isConnected ? tracker : null;
  }

  /// Picks [service] (null = none) and makes sure Discovery marks reach it:
  /// its watch-state scope gains Discovery (user, 2026-10-16).
  static Future<void> choose(String? profileId, TrackerService? service) async {
    final settings = SettingsService.instance;
    await settings.write(pref(profileId), service?.name ?? '');
    if (service != null) await coverDiscovery(profileId, service);
  }

  /// Widens [service]'s watch-state scope to include Discovery.
  static Future<void> coverDiscovery(String? profileId, TrackerService service) async {
    final settings = SettingsService.instance;
    final scopePref = TrackerSettings.watchScopePref(service, profileId: profileId);
    final widened = withDiscovery(settings.read(scopePref));
    if (widened != settings.read(scopePref)) await settings.write(scopePref, widened);
  }

  static WatchStateScope withDiscovery(WatchStateScope scope) => switch (scope) {
    WatchStateScope.off || WatchStateScope.discovery => WatchStateScope.discovery,
    WatchStateScope.library || WatchStateScope.both => WatchStateScope.both,
  };
}
