import '../models/trackers/tracker_context.dart';
import 'base_shared_preferences_service.dart';
import 'settings_service.dart';
import 'trackers/tracker_settings.dart';

/// Feature 46 / BACKLOG-AA28: where watched titles are hidden, per profile —
/// the same Off / Library / Discovery / Both shape as a tracker's watch-state
/// scope (Feature 41), so Library and Discovery can differ.
///
/// - **Library**: Home rails and Library Browse.
/// - **Discovery**: library-watched titles in Discovery rows/grids/More Like
///   This, and any watched title (library, marked watched, scrob) in Search's
///   Discover results and a cast member's View All. Titles marked watched (or
///   watched in scrob) always leave Discovery rows, whatever this says.
///
/// Plugin-managed (server default + per-user override) under
/// `ScrunchManagedField.contentDefaults`. A profile that has never picked one
/// follows the old global on/off switch (on = both).
EnumPref<WatchStateScope> hideWatchedScopePref(String? profileId) => EnumPref(
  profileId == null ? 'hide_watched_scope' : 'hide_watched_scope_$profileId',
  values: WatchStateScope.values,
  defaultValueProvider: () => SettingsService.instanceOrNull?.read(SettingsService.hideWatchedContent) == true
      ? WatchStateScope.both
      : WatchStateScope.off,
);

/// BACKLOG-AA28: "Not interested" titles leave Search and cast View All too,
/// and the user loses "Interested again" / Undo — only the admin can bring a
/// title back (plugin admin page). Plugin-managed like [hideWatchedScopePref].
BoolPref hideNotInterestedEverywherePref(String? profileId) => BoolPref(
  profileId == null ? 'hide_not_interested_everywhere' : 'hide_not_interested_everywhere_$profileId',
  defaultValue: false,
);

/// The active profile's scope, read live.
WatchStateScope activeHideWatchedScope({String? profileId}) =>
    SettingsService.instanceOrNull?.read(hideWatchedScopePref(profileId ?? TrackerSettings.activeProfileId)) ??
    WatchStateScope.off;

/// Whether watched titles are hidden from [origin]'s surfaces.
bool hidesWatchedIn(WatchOrigin origin, {String? profileId}) =>
    activeHideWatchedScope(profileId: profileId).covers(origin);

/// Whether the active profile's "Not interested" titles are hidden everywhere.
bool hidesNotInterestedEverywhere({String? profileId}) =>
    SettingsService.instanceOrNull?.read(
      hideNotInterestedEverywherePref(profileId ?? TrackerSettings.activeProfileId),
    ) ??
    false;
