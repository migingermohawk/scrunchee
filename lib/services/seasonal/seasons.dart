import 'dart:convert';

import '../search/phrase_query.dart';
import '../settings_service.dart';
import '../trackers/tracker_settings.dart';

/// Feature 48 / BACKLOG-AA31: the seasons Scrunchee knows — the basic UK
/// seasons the plugin's admin page offers in its dropdown (user,
/// 2026-10-14). Each brings its own TMDB keyword (the Home rows and Discovery
/// rails search it like a Feature 47 phrase) and its own effect.
enum Season {
  newYear('newyear', 'new year\'s eve'),
  valentines('valentines', 'valentine\'s day'),
  easter('easter', 'easter'),
  summer('summer', 'summer'),
  halloween('halloween', 'halloween'),
  bonfire('bonfire', 'guy fawkes'),
  christmas('christmas', 'christmas');

  /// The key the plugin uses (`SeasonEntry.Keys`).
  final String key;

  /// The TMDB keyword searched for the season's titles — also the Jellyfin
  /// tag the NFO Manager's keyword enrichment writes.
  final String keyword;

  const Season(this.key, this.keyword);

  static Season? fromKey(String? key) {
    for (final s in values) {
      if (s.key == key) return s;
    }
    return null;
  }

  /// The season as a Feature 47 phrase ("Halloween movies and shows"), so
  /// the rows reuse Search's library + Seerr theme matching.
  PhraseQuery query({PhraseKinds kinds = PhraseKinds.both}) => PhraseQuery(
    raw: keyword,
    isPhrase: true,
    kinds: kinds,
    sort: PhraseSort.popular,
    genres: const [],
    theme: keyword,
    titleQuery: keyword,
  );
}

/// One season with its dates: day + month, repeating every year. An end
/// before the start wraps over New Year (e.g. 28/12 – 02/01).
class SeasonWindow {
  final Season season;
  final int startMonth;
  final int startDay;
  final int endMonth;
  final int endDay;

  const SeasonWindow(
    this.season, {
    required this.startMonth,
    required this.startDay,
    required this.endMonth,
    required this.endDay,
  });

  static int _ordinal(int month, int day) => month * 100 + day;

  bool get isValid =>
      startMonth >= 1 && startMonth <= 12 && endMonth >= 1 && endMonth <= 12 && startDay >= 1 && endDay >= 1;

  /// Whether [date] (its day and month) falls within the window, both ends
  /// included.
  bool contains(DateTime date) {
    if (!isValid) return false;
    final today = _ordinal(date.month, date.day);
    final start = _ordinal(startMonth, startDay);
    final end = _ordinal(endMonth, endDay);
    return start <= end ? today >= start && today <= end : today >= start || today <= end;
  }

  /// When the current run of the window began, for picking the effect when
  /// two seasons overlap (the one that started most recently wins).
  DateTime startedOn(DateTime date) {
    final thisYear = DateTime(date.year, startMonth, startDay);
    return thisYear.isAfter(DateTime(date.year, date.month, date.day))
        ? DateTime(date.year - 1, startMonth, startDay)
        : thisYear;
  }

  Map<String, Object> toJson() => {
    'Season': season.key,
    'StartMonth': startMonth,
    'StartDay': startDay,
    'EndMonth': endMonth,
    'EndDay': endDay,
  };

  static SeasonWindow? fromJson(Object? json) {
    if (json is! Map) return null;
    final season = Season.fromKey(json['Season'] as String?);
    if (season == null) return null;
    int read(String k) => (json[k] as num?)?.toInt() ?? 0;
    final window = SeasonWindow(
      season,
      startMonth: read('StartMonth'),
      startDay: read('StartDay'),
      endMonth: read('EndMonth'),
      endDay: read('EndDay'),
    );
    return window.isValid ? window : null;
  }

  @override
  bool operator ==(Object other) =>
      other is SeasonWindow &&
      other.season == season &&
      other.startMonth == startMonth &&
      other.startDay == startDay &&
      other.endMonth == endMonth &&
      other.endDay == endDay;

  @override
  int get hashCode => Object.hash(season, startMonth, startDay, endMonth, endDay);
}

/// Halloween 1–31 Oct and Christmas 1–26 Dec: the plugin's first-install
/// seasons, and the app's own without the plugin (user, 2026-10-14).
const defaultSeasonWindows = [
  SeasonWindow(Season.halloween, startMonth: 10, startDay: 1, endMonth: 10, endDay: 31),
  SeasonWindow(Season.christmas, startMonth: 12, startDay: 1, endMonth: 12, endDay: 26),
];

/// Seasonal Home rows and Discovery rails, per profile. Plugin-managed
/// (server default + per-user override) under
/// `ScrunchManagedField.seasonal`; on without the plugin.
BoolPref seasonalRowsPref(String? profileId) =>
    BoolPref(profileId == null ? 'seasonal_rows' : 'seasonal_rows_$profileId', defaultValue: true);

/// The seasonal "to request" rows on Home, per profile — on their own
/// switch so they can show even with Seerr rows on Home off (user,
/// 2026-10-15). Only matters while [seasonalRowsPref] is on. Managed like
/// [seasonalRowsPref].
BoolPref seasonalRequestRowsPref(String? profileId) =>
    BoolPref(profileId == null ? 'seasonal_request_rows' : 'seasonal_request_rows_$profileId', defaultValue: true);

/// Seasonal effects on Home and Discovery, per profile. Managed like
/// [seasonalRowsPref].
BoolPref seasonalEffectsPref(String? profileId) =>
    BoolPref(profileId == null ? 'seasonal_effects' : 'seasonal_effects_$profileId', defaultValue: true);

/// The seasons that are on for the profile, as the plugin last sent them
/// (JSON list). Empty = never synced: [defaultSeasonWindows].
StringPref seasonWindowsPref(String? profileId) =>
    StringPref(profileId == null ? 'season_windows' : 'season_windows_$profileId');

String encodeSeasonWindows(List<SeasonWindow> windows) => jsonEncode([for (final w in windows) w.toJson()]);

List<SeasonWindow> decodeSeasonWindows(String raw) {
  if (raw.isEmpty) return defaultSeasonWindows;
  try {
    final list = jsonDecode(raw);
    if (list is! List) return defaultSeasonWindows;
    return [for (final item in list) ?SeasonWindow.fromJson(item)];
  } catch (_) {
    return defaultSeasonWindows;
  }
}

String? _profile(String? profileId) => profileId ?? TrackerSettings.activeProfileId;

/// The profile's seasons that are on today, most recently started first —
/// so the first one's effect wins when two overlap.
List<SeasonWindow> activeSeasonWindows({DateTime? now, String? profileId}) {
  final settings = SettingsService.instanceOrNull;
  if (settings == null) return const [];
  final date = now ?? DateTime.now();
  final windows = decodeSeasonWindows(settings.read(seasonWindowsPref(_profile(profileId))));
  final active = windows.where((w) => w.contains(date)).toList()
    ..sort((a, b) => b.startedOn(date).compareTo(a.startedOn(date)));
  return active;
}

/// Whether seasonal rows / rails show for the profile.
bool seasonalRowsOn({String? profileId}) =>
    SettingsService.instanceOrNull?.read(seasonalRowsPref(_profile(profileId))) ?? true;

/// Whether the seasonal "to request" rows show on Home for the profile —
/// independent of Seerr rows on Home.
bool seasonalRequestRowsOn({String? profileId}) =>
    seasonalRowsOn(profileId: profileId) &&
    (SettingsService.instanceOrNull?.read(seasonalRequestRowsPref(_profile(profileId))) ?? true);

/// Whether seasonal effects show for the profile.
bool seasonalEffectsOn({String? profileId}) =>
    SettingsService.instanceOrNull?.read(seasonalEffectsPref(_profile(profileId))) ?? true;
