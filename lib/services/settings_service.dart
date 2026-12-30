import 'dart:convert';
import '../media/ids.dart';
import '../media/library_tab_type.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import '../models/hotkey_model.dart';
import 'image_cache_service.dart';
import 'package:scrunchee/utils/app_logger.dart';
import '../i18n/strings.g.dart';
import '../models/mpv_config_models.dart';
import '../models/external_player_models.dart';
import 'base_shared_preferences_service.dart';
import 'device_performance.dart';
export 'base_shared_preferences_service.dart'
    show Pref, BoolPref, IntPref, DoublePref, StringPref, NullableStringPref, StringListPref, EnumPref, JsonPref;
import '../models/transcode_quality_preset.dart';
import '../navigation/navigation_tabs.dart';
import 'search/recent_searches.dart';
import 'tagged_collection_filter.dart';
import '../utils/media_label_matcher.dart';
import '../theme/depth_style.dart';
import '../theme/theme_preset.dart';
import '../utils/platform_detector.dart';
import 'trackers/tracker_constants.dart';
import 'update_channel.dart';
import 'scrob/scrob_picture_mode.dart';
import '../focus/focus_pop_out_size.dart';

enum ThemeMode { system, light, dark, oled }

/// Library density is now an int 1–5 (1 = most compact, 5 = most comfortable).
/// Default is 3.
class LibraryDensity {
  static const int min = 1;
  static const int max = 5;
  static const int defaultValue = 3;

  /// Returns a 0.0–1.0 factor for interpolation (0 = most compact, 1 = most comfortable).
  static double factor(int density) => (density.clamp(min, max) - min) / (max - min);
}

enum ViewMode { grid, list }

enum EpisodePosterMode { seriesPoster, seasonPoster, episodeThumbnail }

enum ContinueWatchingAction { play, details }

enum EpisodeAction { play, details }

/// Desktop/TV sidebar look (Feature 53 / BACKLOG-AA53): fades into the page
/// (transparent, as on TV) or a solid panel in the theme's surface colour.
enum NavigationStyle { faded, solid }

/// AB30: the rows on the Search page before anything is typed.
enum EmptySearchRows {
  both,
  library,
  trending,
  none;

  bool get hasLibrary => this == both || this == library;
  bool get hasTrending => this == both || this == trending;
}

enum SubAssOverride { no, yes, scale, force, strip }

/// Resolution ASS/image subtitles are rasterized at.
///
/// iOS/tvOS (avfoundation VO) uses the [screen] vs [video] basis (video is much
/// cheaper on 4K displays; subs can't carry more detail than the video they're
/// typeset against). Android (libass overlay) instead downscales by a fixed
/// fraction of the surface — [screen] is full, and [threeQuarter]/[half]/[third]/
/// [quarter] trade sharpness for raster throughput on render-bound low-end TVs.
enum SubtitleRenderResolution { screen, video, threeQuarter, half, third, quarter }

extension SubtitleRenderScale on SubtitleRenderResolution {
  /// Android libass overlay render scale (fraction of the surface resolution).
  /// Only Android reads this; the iOS-only [video] basis maps to full scale here.
  double get androidRenderScale => switch (this) {
    SubtitleRenderResolution.screen => 1.0,
    SubtitleRenderResolution.video => 1.0,
    SubtitleRenderResolution.threeQuarter => 0.75,
    SubtitleRenderResolution.half => 0.5,
    SubtitleRenderResolution.third => 1 / 3,
    SubtitleRenderResolution.quarter => 0.25,
  };
}

enum DvConversionModePreference { auto, disabled, dv81, hevcStrip }

extension DvConversionModePreferenceNativeValue on DvConversionModePreference {
  String get nativeValue => switch (this) {
    DvConversionModePreference.auto => 'auto',
    DvConversionModePreference.disabled => 'disabled',
    DvConversionModePreference.dv81 => 'dv81',
    DvConversionModePreference.hevcStrip => 'hevc_strip',
  };
}

const String _bufferSizeMigratedKey = 'buffer_size_migrated_to_auto';
const String _legacyUseSeasonPosterKey = 'use_season_poster';
const String _legacyMpvConfigEntriesKey = 'mpv_config_entries';

/// One-time auto-reset migration for buffer size.
class _BufferSizePref extends IntPref {
  const _BufferSizePref() : super('buffer_size');

  @override
  int readFrom(BaseSharedPreferencesService svc) {
    // SharedPreferences updates in-memory cache synchronously, so the
    // unawaited disk-flush futures are safe here (idempotent if re-run).
    if (svc.prefs.getBool(_bufferSizeMigratedKey) != true) {
      svc.prefs.remove(key);
      svc.prefs.setBool(_bufferSizeMigratedKey, true);
    }
    return super.readFrom(svc);
  }
}

/// Migrates from the legacy enum-string format and clamps to 1..5.
class _LibraryDensityPref extends Pref<int> {
  const _LibraryDensityPref() : super('library_density');

  @override
  int readFrom(BaseSharedPreferencesService svc) {
    try {
      final intVal = svc.prefs.getInt(key);
      if (intVal != null) return intVal.clamp(LibraryDensity.min, LibraryDensity.max);
    } on TypeError {
      // Stored value is a String from old enum format — fall through to migration.
    }
    String? strVal;
    try {
      strVal = svc.prefs.getString(key);
    } on TypeError {
      // Value exists but isn't a String either.
    }
    final result = switch (strVal) {
      'compact' => 2,
      'comfortable' => 4,
      _ => LibraryDensity.defaultValue,
    };
    svc.prefs.setInt(key, result);
    return result;
  }

  @override
  Future<void> writeTo(BaseSharedPreferencesService svc, int value) =>
      svc.writeInt(key, value.clamp(LibraryDensity.min, LibraryDensity.max));
}

/// Migrates from the legacy `use_season_poster` boolean key.
class _EpisodePosterModePref extends EnumPref<EpisodePosterMode> {
  const _EpisodePosterModePref()
    : super('episode_poster_mode', values: EpisodePosterMode.values, defaultValue: EpisodePosterMode.episodeThumbnail);

  @override
  EpisodePosterMode readFrom(BaseSharedPreferencesService svc) {
    final legacyValue = svc.prefs.getBool(_legacyUseSeasonPosterKey);
    if (legacyValue != null) {
      final migrated = legacyValue ? EpisodePosterMode.seasonPoster : EpisodePosterMode.seriesPoster;
      svc.prefs.remove(_legacyUseSeasonPosterKey);
      svc.prefs.setString(key, migrated.name);
      return migrated;
    }
    return super.readFrom(svc);
  }
}

/// Stored as the language code; null/empty falls back to the device locale.
class _AppLocalePref extends Pref<AppLocale> {
  const _AppLocalePref() : super('app_locale');

  @override
  AppLocale readFrom(BaseSharedPreferencesService svc) {
    final code = svc.prefs.getString(key);
    if (code == null || code.isEmpty) return AppLocaleUtils.findDeviceLocale();
    return AppLocale.values.asNameMap()[code] ?? AppLocale.en;
  }

  @override
  Future<void> writeTo(BaseSharedPreferencesService svc, AppLocale value) => svc.writeString(key, value.languageCode);
}

/// Android-only (phone/tablet); forced off on TV and other platforms.
class _AutoPipPref extends Pref<bool> {
  const _AutoPipPref() : super('auto_pip');

  @override
  bool readFrom(BaseSharedPreferencesService svc) {
    if (!Platform.isAndroid) return false;
    if (PlatformDetector.isTV()) return false;
    return svc.prefs.getBool(key) ?? true;
  }

  @override
  Future<void> writeTo(BaseSharedPreferencesService svc, bool value) => svc.writeBool(key, value);
}

class _UseExternalPlayerPref extends Pref<bool> {
  const _UseExternalPlayerPref() : super('use_external_player');

  @override
  bool readFrom(BaseSharedPreferencesService svc) {
    if (!PlatformDetector.supportsExternalPlayers()) return false;
    return svc.prefs.getBool(key) ?? false;
  }

  @override
  Future<void> writeTo(BaseSharedPreferencesService svc, bool value) => svc.writeBool(key, value);
}

/// Experimental Dolby passthrough. Keep opt-in on Apple TV until the
/// AVPlayer Atmos sink (EAC3+JOC → Dolby MAT, #1300) is verified on real
/// receiver setups; non-JOC content still decodes to multichannel PCM there.
class _AudioPassthroughPref extends Pref<bool> {
  const _AudioPassthroughPref() : super('audio_passthrough');

  @override
  bool readFrom(BaseSharedPreferencesService svc) {
    final stored = svc.prefs.getBool(key);
    if (stored != null) return stored;
    // Android TV on ExoPlayer defaults to bitstreaming AC3/EAC3/DTS to the TV/AVR
    // (Media3 picks bitstream vs PCM via AudioCapabilities), preserving surround.
    // Scoped to ExoPlayer — the mpv backend force-sets audio-spdif with no decode
    // fallback. (#1458)
    // TODO: Default Apple TV to on once the #1300 Atmos sink is hardware-verified.
    return Platform.isAndroid && PlatformDetector.isTV() && svc.read(SettingsService.useExoPlayer);
  }

  @override
  Future<void> writeTo(BaseSharedPreferencesService svc, bool value) => svc.writeBool(key, value);
}

String? _trimEmptyAsNull(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

String _legacyMpvEntriesToText(List<dynamic> entries) {
  final lines = <String>[];
  for (final item in entries) {
    if (item is Map<String, dynamic>) {
      final k = item['key'] as String? ?? '';
      final v = item['value'] as String? ?? '';
      final enabled = item['isEnabled'] as bool? ?? true;
      if (k.isNotEmpty) {
        lines.add(enabled ? '$k=$v' : '#$k=$v');
      }
    }
  }
  return lines.join('\n');
}

class _MpvConfigTextPref extends StringPref {
  const _MpvConfigTextPref() : super('mpv_config_text');

  @override
  String readFrom(BaseSharedPreferencesService svc) {
    final text = svc.prefs.getString(key);
    if (text != null) return text;

    final legacyJson = svc.prefs.getString(_legacyMpvConfigEntriesKey);
    if (legacyJson == null) return '';

    try {
      final migrated = _legacyMpvEntriesToText(json.decode(legacyJson) as List<dynamic>);
      svc.prefs.setString(key, migrated);
      return migrated;
    } catch (e, st) {
      appLogger.w('SettingsService: failed to migrate mpv config', error: e, stackTrace: st);
      return '';
    }
  }
}

List<MpvPreset> _decodeMpvPresets(dynamic raw) {
  return (raw as List).map((e) {
    final map = e as Map<String, dynamic>;
    if (map.containsKey('entries') && !map.containsKey('text')) {
      map['text'] = _legacyMpvEntriesToText(map['entries'] as List);
    }
    return MpvPreset.fromJson(map);
  }).toList();
}

Map<String, String> _defaultKeyboardShortcuts() => {
  'play_pause': 'Space',
  'volume_up': 'Arrow Up',
  'volume_down': 'Arrow Down',
  'seek_forward': 'Arrow Right',
  'seek_backward': 'Arrow Left',
  'seek_forward_large': 'Shift+Arrow Right',
  'seek_backward_large': 'Shift+Arrow Left',
  'fullscreen_toggle': 'F',
  'mute_toggle': 'M',
  'subtitle_toggle': 'S',
  'audio_track_next': 'A',
  'subtitle_track_next': 'Shift+S',
  'chapter_next': 'N',
  'chapter_previous': 'P',
  'speed_increase': 'Plus',
  'speed_decrease': 'Minus',
  'speed_reset': 'R',
  'zoom_in': 'Alt+Plus',
  'zoom_out': 'Alt+Minus',
  'zoom_reset': 'Alt+Backspace',
  'sub_seek_next': 'Ctrl+Right',
  'sub_seek_prev': 'Ctrl+Left',
  'screenshot': 'Ctrl+S',
};

Map<String, HotKey> _defaultKeyboardHotkeys() => {
  'play_pause': const HotKey(key: PhysicalKeyboardKey.space),
  'volume_up': const HotKey(key: PhysicalKeyboardKey.arrowUp),
  'volume_down': const HotKey(key: PhysicalKeyboardKey.arrowDown),
  'seek_forward': const HotKey(key: PhysicalKeyboardKey.arrowRight),
  'seek_backward': const HotKey(key: PhysicalKeyboardKey.arrowLeft),
  'seek_forward_large': const HotKey(key: PhysicalKeyboardKey.arrowRight, modifiers: [HotKeyModifier.shift]),
  'seek_backward_large': const HotKey(key: PhysicalKeyboardKey.arrowLeft, modifiers: [HotKeyModifier.shift]),
  'fullscreen_toggle': const HotKey(key: PhysicalKeyboardKey.keyF),
  'mute_toggle': const HotKey(key: PhysicalKeyboardKey.keyM),
  'subtitle_toggle': const HotKey(key: PhysicalKeyboardKey.keyS),
  'audio_track_next': const HotKey(key: PhysicalKeyboardKey.keyA),
  'subtitle_track_next': const HotKey(key: PhysicalKeyboardKey.keyS, modifiers: [HotKeyModifier.shift]),
  'chapter_next': const HotKey(key: PhysicalKeyboardKey.keyN),
  'chapter_previous': const HotKey(key: PhysicalKeyboardKey.keyP),
  'episode_next': const HotKey(key: PhysicalKeyboardKey.keyN, modifiers: [HotKeyModifier.shift]),
  'episode_previous': const HotKey(key: PhysicalKeyboardKey.keyP, modifiers: [HotKeyModifier.shift]),
  'speed_increase': const HotKey(key: PhysicalKeyboardKey.equal),
  'speed_decrease': const HotKey(key: PhysicalKeyboardKey.minus),
  'speed_reset': const HotKey(key: PhysicalKeyboardKey.keyR),
  'zoom_in': const HotKey(key: PhysicalKeyboardKey.equal, modifiers: [HotKeyModifier.alt]),
  'zoom_out': const HotKey(key: PhysicalKeyboardKey.minus, modifiers: [HotKeyModifier.alt]),
  'zoom_reset': const HotKey(key: PhysicalKeyboardKey.backspace, modifiers: [HotKeyModifier.alt]),
  'sub_seek_next': const HotKey(key: PhysicalKeyboardKey.arrowRight, modifiers: [HotKeyModifier.control]),
  'sub_seek_prev': const HotKey(key: PhysicalKeyboardKey.arrowLeft, modifiers: [HotKeyModifier.control]),
  'shader_toggle': const HotKey(key: PhysicalKeyboardKey.keyG),
  'skip_marker': const HotKey(key: PhysicalKeyboardKey.enter),
  'screenshot': const HotKey(key: PhysicalKeyboardKey.keyS, modifiers: [HotKeyModifier.control]),
};

Map<String, String> _decodeKeyboardShortcuts(dynamic raw) {
  final stored = (raw as Map<String, dynamic>).map((k, v) => MapEntry(k, v.toString()));
  // Merge with defaults so newly-added defaults appear without resetting customizations.
  return {..._defaultKeyboardShortcuts(), ...stored};
}

Map<String, HotKey> _decodeKeyboardHotkeys(dynamic raw) {
  final result = <String, HotKey>{};
  for (final entry in (raw as Map<String, dynamic>).entries) {
    final hk = SettingsService.deserializeHotKey(entry.value as Map<String, dynamic>);
    if (hk != null) result[entry.key] = hk;
  }
  return {..._defaultKeyboardHotkeys(), ...result};
}

class SettingsService extends BaseSharedPreferencesService {
  static const String defaultIntroPattern = r'(?:^|\b)(?:intro(?:duction)?|opening)(?:\b|$)|^op(?:\s?\d+)?$';
  static const String defaultCreditsPattern = r'(?:^|\b)(?:outro|closing|credits?|ending)(?:\b|$)|^ed(?:\s?\d+)?$';

  static const enableDebugLogging = BoolPref('enable_debug_logging', onWrite: setLoggerLevel);
  // Source URL for the Apple TV Atmos diagnostics screen; deliberately not
  // resettable so a tester keeps it across "Reset All Settings".
  static const atmosProbeUrl = StringPref('atmos_probe_url', defaultValue: '');
  static const enableHardwareDecoding = BoolPref('enable_hardware_decoding', defaultValue: true);
  static const enableHDR = BoolPref('enable_hdr', defaultValue: true);
  static const preferredVideoCodec = StringPref('preferred_video_codec', defaultValue: 'auto');
  static const preferredAudioCodec = StringPref('preferred_audio_codec', defaultValue: 'auto');
  static const viewMode = EnumPref<ViewMode>('view_mode', values: ViewMode.values, defaultValue: ViewMode.grid);
  static const seekTimeSmall = IntPref('seek_time_small', defaultValue: 10);
  static const seekTimeLarge = IntPref('seek_time_large', defaultValue: 30);
  static const rewindOnResume = IntPref('rewind_on_resume');
  static const showHeroSection = BoolPref('show_hero_section', defaultValue: true);
  static const showSeerrRowsOnHome = BoolPref('show_seerr_rows_on_home', defaultValue: true);
  // BACKLOG-D16: off by default, same as every other opt-in Seerr surface
  // (showSeerrRowsOnHome above defaults on since it predates this — kept as
  // its own decision, not revisited here).
  static const includeSeerrInHero = BoolPref('include_seerr_in_hero', defaultValue: false);
  static const seerrHeroMovieCount = IntPref('seerr_hero_movie_count', defaultValue: 3);
  static const seerrHeroTvCount = IntPref('seerr_hero_tv_count', defaultValue: 3);

  // Whether the Trakt/Simkl rows show at all in the Trackers hub — plugin-
  // syncable (jf-scrunchee-plugin's "Trackers visibility" section), same
  // admin-default-plus-per-user-override tier as splash/nav/home. True
  // (shown) by default, matching pre-existing behavior for anyone not
  // configured via the plugin.
  static const showTraktIntegration = BoolPref('show_trakt_integration', defaultValue: true);
  static const showSimklIntegration = BoolPref('show_simkl_integration', defaultValue: true);
  static BoolPref showTraktIntegrationForProfile(String profileId) =>
      BoolPref('show_trakt_integration_$profileId', defaultValue: true);
  static BoolPref showSimklIntegrationForProfile(String profileId) =>
      BoolPref('show_simkl_integration_$profileId', defaultValue: true);

  // BACKLOG-Q2 follow-up: per-profile overrides, same shape as the tagged-row
  // ones below. Seerr login itself was already per-profile (SeerrProvider
  // uses ProfileRegistry) — only these display prefs (whether/how much Seerr
  // content shows on Home) were still device-wide.
  static BoolPref showSeerrRowsOnHomeForProfile(String profileId) =>
      BoolPref('show_seerr_rows_on_home_$profileId', defaultValue: true);
  static BoolPref includeSeerrInHeroForProfile(String profileId) =>
      BoolPref('include_seerr_in_hero_$profileId', defaultValue: false);
  static IntPref seerrHeroMovieCountForProfile(String profileId) =>
      IntPref('seerr_hero_movie_count_$profileId', defaultValue: 3);
  static IntPref seerrHeroTvCountForProfile(String profileId) =>
      IntPref('seerr_hero_tv_count_$profileId', defaultValue: 3);
  static const splashScreenEnabled = BoolPref('splash_screen_enabled', defaultValue: true);
  static const splashScreenDurationSeconds = IntPref('splash_screen_duration_seconds', defaultValue: 2);

  // BACKLOG-D20: user-defined Home row order/visibility (Jellyfin only —
  // Plex already supports server-side Home reordering). Hero stays pinned
  // and out of this entirely (its own showHeroSection toggle above), and the
  // existing showJellyfinCollectionRows/showSeerrRowsOnHome master toggles
  // are unchanged/unaffected — those still gate whole groups on/off; this is
  // an independent finer-grained order (and optional per-row hide) applied
  // to whatever rows those toggles leave available. Stored as row-id lists,
  // reconciled against whatever rows actually exist via
  // resolveHomeRowOrder() (lib/services/home_row_order.dart) rather than a
  // fixed schema, since native/tagged hub rows are dynamic per server/config.
  static const homeRowOrder = StringListPref('home_row_order');
  static const homeHiddenRows = StringListPref('home_hidden_rows');
  static StringListPref homeRowOrderForProfile(String profileId) => StringListPref('home_row_order_$profileId');
  static StringListPref homeHiddenRowsForProfile(String profileId) => StringListPref('home_hidden_rows_$profileId');
  // UI-20: this profile's recent searches, newest first (see
  // recent_searches.dart). Private: on this device only, never exported.
  static StringListPref recentSearchesForProfile(String profileId) =>
      StringListPref('$recentSearchesPrefPrefix$profileId', defaultValue: const []);

  // AB30: the empty Search page (see SearchPageSettings). Per profile and
  // plugin-managed; the global keys are only used before a profile is active.
  static const emptySearchRows = EnumPref<EmptySearchRows>(
    'empty_search_rows',
    values: EmptySearchRows.values,
    defaultValue: EmptySearchRows.both,
  );
  static EnumPref<EmptySearchRows> emptySearchRowsForProfile(String profileId) => EnumPref<EmptySearchRows>(
    'empty_search_rows_$profileId',
    values: EmptySearchRows.values,
    defaultValue: EmptySearchRows.both,
  );
  static const keepRecentSearches = BoolPref('keep_recent_searches', defaultValue: true);
  static BoolPref keepRecentSearchesForProfile(String profileId) =>
      BoolPref('keep_recent_searches_$profileId', defaultValue: true);
  static const tvFullCardLayout = BoolPref('tv_full_card_layout', defaultValue: false);
  static const focusGlow = BoolPref('focus_glow', defaultValue: true);

  /// Feature 75: a focused poster or row card grows a little ("pop-out"); off = the ring only.
  /// Pills, buttons and the sidebar never grow either way.
  static const focusPopOut = BoolPref('focus_pop_out', defaultValue: true);

  /// How much it grows while [focusPopOut] is on (TV and desktop; phones stay Small). Device-wide
  /// like the switch; plugin-managed (server value + per-user override, plugin v1.67+).
  static const focusPopOutSize = EnumPref<FocusPopOutSize>(
    'focus_pop_out_size',
    values: FocusPopOutSize.values,
    defaultValue: FocusPopOutSize.small,
  );
  static const useGlobalHubs = BoolPref('use_global_hubs', defaultValue: true);
  static const showServerNameOnHubs = BoolPref('show_server_name_on_hubs');
  // BACKLOG-P4: performance/preference switch for whether Jellyfin tagged-
  // collection rows fetch/render at all — which collections show is 100%
  // server-driven via tags, this doesn't affect that. Moved out of the
  // app's own settings UI (2026-09-09 user request, "this is a server
  // setting") — now plugin-only (per-user, jf-scrunchee-plugin v1.6.0.0+
  // "Collection rows" section), synced via ScrunchSyncClient. Defaults
  // false: without the plugin, or before the admin has set a preference
  // for this user, nothing happens rather than showing unconfigured rows.
  static const showJellyfinCollectionRows = BoolPref('show_jellyfin_collection_rows', defaultValue: false);
  // BACKLOG-U10 (2026-09-10): per-profile replacement for the old global,
  // sticky-forever `scrunchSyncPluginDetected` bool — that flag made
  // profile A's plugin sync also hide profile B's manual editors, since it
  // wasn't scoped per Jellyfin user the way the sync data itself is.
  //
  // `scrunchSyncPluginFoundForProfile`: true the moment a sync for THIS
  // profile ever returns non-null keys (still sticky-once-true — "a miss
  // is the normal case" the same way ScrunchSyncKeys' own doc frames it —
  // just correctly profile-scoped now).
  //
  // `scrunchManagedFieldsForProfile`: the canonical field names (see
  // ScrunchSyncService's own doc) the plugin *currently* supplies for this
  // profile — REPLACED wholesale (not merged) on every successful sync, so
  // it naturally reflects "what's managed right now," not "what was ever
  // seen once." A field the user has overridden (below) is excluded from
  // this set for that sync pass, even if the plugin still supplies it.
  //
  // `scrunchFieldOverridesForProfile`: fields the user has explicitly
  // pinned back to manual control via the "Managed by Scrunchee Plugin" settings
  // page's per-field toggle. Not touched by sync — purely user-driven.
  // While a field is here, sync skips writing its value at all (preserves
  // whatever the user has manually set) until the user toggles it off
  // again, at which point the *next* sync/app-start pulls the plugin's
  // value back in (turning the toggle off doesn't retroactively refresh
  // the stale value on its own).
  static BoolPref scrunchSyncPluginFoundForProfile(String profileId) =>
      BoolPref('scrunch_sync_plugin_found_$profileId', defaultValue: false);
  static StringListPref scrunchManagedFieldsForProfile(String profileId) =>
      StringListPref('scrunch_managed_fields_$profileId', defaultValue: const []);
  static StringListPref scrunchFieldOverridesForProfile(String profileId) =>
      StringListPref('scrunch_field_overrides_$profileId', defaultValue: const []);
  // Feature 42 / BACKLOG-AA29: the admin locked everything the plugin
  // manages for this profile. While on, `scrunchFieldOverridesForProfile`
  // is ignored (kept, not cleared — unlocking brings it back): use
  // [effectiveScrunchFieldOverrides].
  static BoolPref scrunchLockedByAdminForProfile(String profileId) =>
      BoolPref('scrunch_locked_by_admin_$profileId', defaultValue: false);

  /// The fields this profile has switched back to manual, or none while the
  /// admin has locked its managed settings (BACKLOG-AA29).
  static Set<String> effectiveScrunchFieldOverrides({required bool locked, required List<String> overrides}) =>
      locked ? const {} : overrides.toSet();
  // Feature 41: Discovery titles marked watched by hand (`m:<tmdbId>` /
  // `s:<tmdbId>`) — see DiscoverWatchedCache.
  static StringListPref discoverMarkedWatchedForProfile(String profileId) =>
      StringListPref('discover_marked_watched_$profileId', defaultValue: const []);
  // Feature 46: Discovery titles the profile marked "Not interested" (same
  // key shape) — see DiscoverWatchedCache.setNotInterested.
  static StringListPref discoverNotInterestedForProfile(String profileId) =>
      StringListPref('discover_not_interested_$profileId', defaultValue: const []);
  // Feature 46 / BACKLOG-AA27: changes to the two lists above not yet saved
  // to the plugin (ScrunchHiddenTitleChange.encode lines, oldest first), and
  // whether this profile's lists have reached the plugin at least once.
  static StringListPref discoverHiddenPendingForProfile(String profileId) =>
      StringListPref('discover_hidden_pending_$profileId', defaultValue: const []);
  static BoolPref discoverHiddenSyncedForProfile(String profileId) =>
      BoolPref('discover_hidden_synced_$profileId', defaultValue: false);
  // Collections proved unreliable on the server this was built/tested
  // against (see BACKLOG-P1's live-verification notes) — Playlists are a
  // more reliable alternative source using the same tagging convention, so
  // this is user-selectable rather than hardcoded either way.
  static const taggedRowSource = EnumPref<TaggedRowSource>(
    'tagged_row_source',
    values: TaggedRowSource.values,
    defaultValue: TaggedRowSource.collections,
  );
  // BACKLOG-P7: only meaningful when taggedRowSource == TaggedRowSource.tags.
  // Empty means "not configured yet" — no row shows until the user sets one,
  // same empty-is-unset convention as badgeStreamingLabel/localCopyLabel.
  static const taggedRowTagName = StringPref('tagged_row_tag_name', defaultValue: '');
  static const taggedRowTagLimit = IntPref('tagged_row_tag_limit', defaultValue: 10);

  // BACKLOG-Q2: per-profile overrides for the three prefs above. Reported
  // bug: with the plain global prefs above, setting the tag while one
  // profile is active changed it for every profile on the device (the
  // Jellyfin user picker/switcher, BACKLOG-Q1, made multi-profile use
  // common enough that this became immediately visible).
  //
  // First attempt made an unconfigured profile's default *live-track* the
  // global pref's current value via defaultValueProvider — this backfired:
  // a brand-new profile that had never touched the setting still
  // showed whatever the currently-active profile had, which
  // reads exactly like the original bug even though it's a different code
  // path. Fixed properly: each profile now gets a fixed, plain compiled-in
  // default (below) — no cross-profile inheritance, ever. The one profile
  // that already had a real setup under the old global-only system is
  // migrated once (see [migrateProfileScopedSettingsOnce]), not treated as
  // everyone's shared fallback.
  static EnumPref<TaggedRowSource> taggedRowSourceForProfile(String profileId) => EnumPref<TaggedRowSource>(
    'tagged_row_source_$profileId',
    values: TaggedRowSource.values,
    defaultValue: TaggedRowSource.collections,
  );
  static StringPref taggedRowTagNameForProfile(String profileId) =>
      StringPref('tagged_row_tag_name_$profileId', defaultValue: '');
  static IntPref taggedRowTagLimitForProfile(String profileId) =>
      IntPref('tagged_row_tag_limit_$profileId', defaultValue: 10);

  static const String _profileScopedSettingsMigratedKey = 'profile_scoped_settings_migrated';

  /// One-time, per-install migration (BACKLOG-Q2 follow-up): before any of
  /// the `*ForProfile` prefs above existed, `taggedRowSource`/
  /// `taggedRowTagName`/`taggedRowTagLimit`/`showSeerrRowsOnHome`/
  /// `includeSeerrInHero`/`seerrHeroMovieCount`/`seerrHeroTvCount` were
  /// device-wide. The very first profile active after this code ships keeps
  /// its existing setup — copied once onto its own profile-scoped keys.
  /// Every other profile, and this same profile on every later switch,
  /// reads its own key with the plain compiled-in default — no more
  /// silently inheriting whichever profile happened to configure something
  /// first. Safe to call on every profile activation; no-ops after the
  /// first successful run regardless of which profile triggered it.
  static Future<void> migrateProfileScopedSettingsOnce(String? profileId) async {
    final svc = SettingsService.instance;
    if (svc.read(BoolPref(_profileScopedSettingsMigratedKey))) return;
    await svc.write(BoolPref(_profileScopedSettingsMigratedKey), true);
    if (profileId == null) return;
    await svc.write(taggedRowSourceForProfile(profileId), svc.read(taggedRowSource));
    await svc.write(taggedRowTagNameForProfile(profileId), svc.read(taggedRowTagName));
    await svc.write(taggedRowTagLimitForProfile(profileId), svc.read(taggedRowTagLimit));
    await svc.write(showSeerrRowsOnHomeForProfile(profileId), svc.read(showSeerrRowsOnHome));
    await svc.write(includeSeerrInHeroForProfile(profileId), svc.read(includeSeerrInHero));
    await svc.write(seerrHeroMovieCountForProfile(profileId), svc.read(seerrHeroMovieCount));
    await svc.write(seerrHeroTvCountForProfile(profileId), svc.read(seerrHeroTvCount));
  }

  static const String _scrobProfileScopedSettingsMigratedKey = 'scrob_profile_scoped_settings_migrated';

  /// A second, independent one-time migration (BACKLOG-Z2, 2026-09-14) for
  /// just the three scrob prefs — added well after
  /// [migrateProfileScopedSettingsOnce] above already shipped and already
  /// ran (and thus already flipped its own migrated flag true) for every
  /// existing install, including the very account that reported this bug.
  /// Folding this into that same function/flag would silently skip it for
  /// every existing user — exactly backwards, since the whole point is to
  /// preserve an existing user's already-working global scrob setup onto
  /// their currently-active profile. Same "first active profile after this
  /// ships keeps its setup, no one else inherits it" reasoning, just gated
  /// on its own flag so it still runs once more regardless of whether the
  /// original migration already fired.
  static Future<void> migrateScrobProfileScopedSettingsOnce(String? profileId) async {
    final svc = SettingsService.instance;
    if (svc.read(BoolPref(_scrobProfileScopedSettingsMigratedKey))) return;
    await svc.write(BoolPref(_scrobProfileScopedSettingsMigratedKey), true);
    if (profileId == null) return;
    await svc.write(scrobBaseUrlForProfile(profileId), svc.read(scrobBaseUrl));
    await svc.write(scrobApiKeyForProfile(profileId), svc.read(scrobApiKey));
    await svc.write(scrobUsernameForProfile(profileId), svc.read(scrobUsername));
  }

  static const groupLibrariesByServer = BoolPref('group_libraries_by_server', defaultValue: false);
  // Android phones/tablets default to the dropdown (false) — a flat chip
  // strip crowds a narrow screen once there are more than a couple of
  // libraries. TV (any platform) and desktop (Windows/Linux) default to the
  // flat strip (true) — plenty of width, and it's one less menu to open
  // with a remote or mouse.
  static bool _flatLibraryNavigationDefault() => TvDetectionService.isTVSync() || !Platform.isAndroid;
  static const flatLibraryNavigation = BoolPref(
    'flat_library_navigation',
    defaultValueProvider: _flatLibraryNavigationDefault,
  );
  static const showHiddenLibrariesSection = BoolPref('show_hidden_libraries_section', defaultValue: false);
  static const sleepTimerDuration = IntPref('sleep_timer_duration', defaultValue: 30);
  static const audioSyncOffset = IntPref('audio_sync_offset');
  static const subtitleSyncOffset = IntPref('subtitle_sync_offset');
  static const subtitleSearchLanguage = NullableStringPref('subtitle_search_language');
  static const volume = DoublePref('volume', defaultValue: 100.0);
  static const rotationLocked = BoolPref('rotation_locked', defaultValue: true);
  static const subtitleFontSize = IntPref('subtitle_font_size', defaultValue: 38);
  static const subtitleTextColor = StringPref('subtitle_text_color', defaultValue: '#FFFFFF');
  static const subtitleBorderSize = IntPref('subtitle_border_size', defaultValue: 3);
  static const subtitleBorderColor = StringPref('subtitle_border_color', defaultValue: '#000000');
  static const subtitleBackgroundColor = StringPref('subtitle_background_color', defaultValue: '#000000');
  static const subtitleBackgroundOpacity = IntPref('subtitle_background_opacity');
  static const subAssOverride = EnumPref<SubAssOverride>(
    'sub_ass_override',
    values: SubAssOverride.values,
    defaultValue: SubAssOverride.no,
  );
  static const subtitleRenderResolution = EnumPref<SubtitleRenderResolution>(
    'subtitle_render_resolution',
    values: SubtitleRenderResolution.values,
    defaultValue: SubtitleRenderResolution.screen,
  );
  static const subtitleBold = BoolPref('subtitle_bold');
  static const subtitleItalic = BoolPref('subtitle_italic');
  static const cleanedOldImageCache = BoolPref('cleaned_old_image_cache');
  static const rememberTrackSelections = BoolPref('remember_track_selections', defaultValue: true);
  static const showChapterMarkersOnTimeline = BoolPref('show_chapter_markers_on_timeline', defaultValue: true);
  // Inert without a TMDB key configured (fetchTrailerYoutubeKey no-ops on an
  // empty key), so this defaults on — nothing shows until the user also
  // pastes a key, at which point it starts working immediately (#29).
  static const showTrailers = BoolPref('show_trailers', defaultValue: true);
  static const tmdbApiKey = StringPref('tmdb_api_key', defaultValue: '');
  // Tracker API app credentials (BACKLOG-AA79): nothing is built into the app.
  // Supplied by the jf-scrunchee plugin or entered in Settings → Integrations.
  // The client ids are public; the secret is sealed on Windows (SEC-06).
  static const traktClientId = StringPref('trakt_client_id');
  static const traktClientSecret = SealedStringPref('trakt_client_secret');
  static const simklClientId = StringPref('simkl_client_id');
  static const clickVideoTogglesPlayback = BoolPref('click_video_toggles_playback');
  static const autoSkipIntro = BoolPref('auto_skip_intro');
  static const autoSkipCredits = BoolPref('auto_skip_credits');
  static const forceSkipMarkerFallback = BoolPref('force_skip_marker_fallback');
  static const autoSkipDelay = IntPref('auto_skip_delay', defaultValue: 5);
  static const introPattern = StringPref('intro_pattern', defaultValue: defaultIntroPattern);
  static const creditsPattern = StringPref('credits_pattern', defaultValue: defaultCreditsPattern);

  // Per-profile overrides — plugin-syncable (jf-scrunchee-plugin's
  // "Auto-skip intro/credits" section), same admin-default-plus-per-user-
  // override tier as splash/nav/home. Same defaults as the global prefs
  // above.
  static BoolPref autoSkipIntroForProfile(String profileId) => BoolPref('auto_skip_intro_$profileId');
  static BoolPref autoSkipCreditsForProfile(String profileId) => BoolPref('auto_skip_credits_$profileId');
  static BoolPref forceSkipMarkerFallbackForProfile(String profileId) =>
      BoolPref('force_skip_marker_fallback_$profileId');
  static IntPref autoSkipDelayForProfile(String profileId) => IntPref('auto_skip_delay_$profileId', defaultValue: 5);
  static StringPref introPatternForProfile(String profileId) =>
      StringPref('intro_pattern_$profileId', defaultValue: defaultIntroPattern);
  static StringPref creditsPatternForProfile(String profileId) =>
      StringPref('credits_pattern_$profileId', defaultValue: defaultCreditsPattern);

  // Content-tab per-profile overrides — plugin-syncable (jf-scrunchee-
  // plugin's "Content defaults" section). Same defaults as the global
  // hideSpoilers/liveTvDefaultFavorites/episodeAction prefs defined
  // further down this file.
  static BoolPref hideSpoilersForProfile(String profileId) => BoolPref('hide_spoilers_$profileId');

  // BACKLOG-X4: Scrunchee-managed Discovery restrictions — plugin-synced,
  // global fallback + per-profile like the Content tab prefs above.
  /// Local master switch for the synced restrictions below; off by default.
  static const discoveryRestrictionsEnabled = BoolPref('discovery_restrictions_enabled');
  // BACKLOG-X4 follow-up (2026-10-12): plugin-managed per profile (server
  // default + per-user override), like the cap and genres it switches on.
  static BoolPref discoveryRestrictionsEnabledForProfile(String profileId) =>
      BoolPref('discovery_restrictions_enabled_$profileId');
  static const discoveryMaxMovieCertification = StringPref('discovery_max_movie_certification', defaultValue: '');
  static const discoveryExcludedGenres = StringPref('discovery_excluded_genres', defaultValue: '');
  static StringPref discoveryMaxMovieCertificationForProfile(String profileId) =>
      StringPref('discovery_max_movie_certification_$profileId', defaultValue: '');
  static StringPref discoveryExcludedGenresForProfile(String profileId) =>
      StringPref('discovery_excluded_genres_$profileId', defaultValue: '');

  // BACKLOG-AA2: plugin-synced Streaming Platforms settings, same global
  // fallback + per-profile shape as X4 above. Empty region falls back to
  // GB; empty platform list shows every provider TMDB lists for the region.
  static const discoveryWatchRegion = StringPref('discovery_watch_region', defaultValue: '');
  static const discoveryStreamingPlatforms = StringPref('discovery_streaming_platforms', defaultValue: '');
  static StringPref discoveryWatchRegionForProfile(String profileId) =>
      StringPref('discovery_watch_region_$profileId', defaultValue: '');
  static StringPref discoveryStreamingPlatformsForProfile(String profileId) =>
      StringPref('discovery_streaming_platforms_$profileId', defaultValue: '');

  // BACKLOG-X5: plugin-synced "may replace stream titles with local copies".
  // Off by default; the plugin enforces it server-side too.
  static const allowStreamReplace = BoolPref('allow_stream_replace');
  static BoolPref allowStreamReplaceForProfile(String profileId) => BoolPref('allow_stream_replace_$profileId');

  /// Feature 42 / BACKLOG-AA18: whether this profile may start a library
  /// scan through the plugin (synced, admins always).
  static const allowLibraryRefresh = BoolPref('allow_library_refresh');
  static BoolPref allowLibraryRefreshForProfile(String profileId) => BoolPref('allow_library_refresh_$profileId');

  /// BACKLOG-AA88: whether this profile may use "Remove all accounts and
  /// profiles from this device" (synced from the plugin, admins always). On
  /// unless the plugin says otherwise, so it is there without a plugin.
  static const allowRemoveAllAccounts = BoolPref('allow_remove_all_accounts', defaultValue: true);

  /// BACKLOG-AA90: names on the request sheet's two buttons (blank = the
  /// built-in wording); the plugin can supply them per server or person.
  static const requestLabel = StringPref('request_label');
  static StringPref requestLabelForProfile(String profileId) => StringPref('request_label_$profileId');
  static const request4kLabel = StringPref('request_4k_label');
  static StringPref request4kLabelForProfile(String profileId) => StringPref('request_4k_label_$profileId');

  /// BACKLOG-AA88: which profiles this profile's user may manage, "none",
  /// "own" or "all" (synced from the plugin; admins always "all").
  static const profileManagement = StringPref('profile_management', defaultValue: 'all');
  static StringPref profileManagementForProfile(String profileId) =>
      StringPref('profile_management_$profileId', defaultValue: 'all');
  static BoolPref allowRemoveAllAccountsForProfile(String profileId) =>
      BoolPref('allow_remove_all_accounts_$profileId', defaultValue: true);

  /// Feature 42 / BACKLOG-AA20 (plugin v1.45+): whether this profile may use
  /// "Fix this version" (synced, admins always).
  static const allowFixVersion = BoolPref('allow_fix_version');
  static BoolPref allowFixVersionForProfile(String profileId) => BoolPref('allow_fix_version_$profileId');

  /// Feature 42 / BACKLOG-AA20: fixes still waiting for their new file, as
  /// JSON (see `PendingFixVersion`).
  static StringListPref pendingFixVersionsForProfile(String profileId) =>
      StringListPref('pending_fix_versions_$profileId', defaultValue: const []);

  /// Feature 42 / BACKLOG-AA34: the default tracker's service name (empty =
  /// none) — see `DefaultTracker`.
  static const discoveryDefaultTracker = StringPref('discovery_default_tracker');
  static StringPref discoveryDefaultTrackerForProfile(String profileId) =>
      StringPref('discovery_default_tracker_$profileId');
  static BoolPref liveTvDefaultFavoritesForProfile(String profileId) =>
      BoolPref('live_tv_default_favorites_$profileId');
  static EnumPref<EpisodeAction> episodeActionForProfile(String profileId) => EnumPref<EpisodeAction>(
    'episode_action_$profileId',
    values: EpisodeAction.values,
    defaultValue: EpisodeAction.play,
  );

  // Comments-tab per-profile overrides — plugin-syncable (jf-scrunchee-
  // plugin's "Comments" section). Same defaults as the global
  // showTrakt/Tmdb/ScrobComments/showScrobRecommendations/
  // showScrobFriendsRatings prefs defined further down this file (all
  // false — deliberately opt-in).
  static BoolPref showTraktCommentsForProfile(String profileId) => BoolPref('show_trakt_comments_$profileId');
  static BoolPref showTmdbCommentsForProfile(String profileId) => BoolPref('show_tmdb_comments_$profileId');
  static BoolPref showScrobCommentsForProfile(String profileId) => BoolPref('show_scrob_comments_$profileId');
  static BoolPref showScrobRecommendationsForProfile(String profileId) =>
      BoolPref('show_scrob_recommendations_$profileId');
  static BoolPref showScrobFriendsRatingsForProfile(String profileId) =>
      BoolPref('show_scrob_friends_ratings_$profileId');

  static const customDownloadPathType = NullableStringPref('custom_download_path_type');
  static const downloadOnWifiOnly = BoolPref('download_on_wifi_only');
  static const autoRemoveWatchedDownloads = BoolPref('auto_remove_watched_downloads');
  // BACKLOG-K1: Jellyfin-only — Plex always downloads with 1 connection
  // (background_downloader's ParallelDownloadTask isn't used for Plex at
  // all, regardless of these settings; see download_manager_service.dart).
  static const jellyfinChunkedDownloadsEnabled = BoolPref('jellyfin_chunked_downloads_enabled', defaultValue: false);
  static const jellyfinDownloadChunks = IntPref('jellyfin_download_chunks', defaultValue: 4);
  // BACKLOG-AA93: whether downloading to this device is offered (per profile;
  // the plugin sets it per kind of device).
  static const downloadsEnabled = BoolPref('downloads_enabled', defaultValue: true);
  static BoolPref downloadsEnabledForProfile(String profileId) =>
      BoolPref('downloads_enabled_$profileId', defaultValue: true);

  // Feature 76 (BACKLOG-AB3): content pages (titles, cast and genre pages, grids, profiles, Settings
  // pages) open inside their tab so the sidebar or bottom bar stays; off, they cover it as before.
  // Per profile; the plugin can set it for each kind of device.
  static const keepNavOnContentPages = BoolPref('keep_nav_on_content_pages', defaultValue: true);
  static BoolPref keepNavOnContentPagesForProfile(String profileId) =>
      BoolPref('keep_nav_on_content_pages_$profileId', defaultValue: true);

  // BACKLOG-AA89: the tag rules (JSON), per profile, replace the old fixed
  // streaming-only / streaming / local-copy tag names.
  static const tagRules = StringPref('tag_rules');
  static StringPref tagRulesForProfile(String profileId) => StringPref('tag_rules_$profileId');

  // Media source overlay badges (poster/thumbnail badges, not the download
  // block above) — a deliberately separate set of tag settings even though
  // "stream" is a common default for both, since the two features are
  // conceptually different and a user may want to tag/configure them
  // differently. Moved out of the app's own settings UI (2026-09-09 user
  // request, "these were admin settings anyway") — now plugin-only
  // (jf-scrunchee-plugin v1.6.0.0+ "Media source badges" section, shared
  // across the server), synced via ScrunchSyncClient. showMediaSourceBadges
  // defaults false: without the plugin, badges stay off rather than
  // showing anything unconfigured.
  static const showMediaSourceBadges = BoolPref('show_media_source_badges', defaultValue: false);
  static const mediaSourceBadgePosition = EnumPref<MediaSourceBadgePosition>(
    'media_source_badge_position',
    values: MediaSourceBadgePosition.values,
    defaultValue: MediaSourceBadgePosition.topLeft,
  );

  /// Remembered state of the "Include Specials" toggle on the show download
  /// dialog. Defaults to true (include) so existing behavior is unchanged;
  /// turning it off persists so the next download keeps the choice.
  static const downloadIncludeSpecials = BoolPref('download_include_specials', defaultValue: true);
  static const autoCheckUpdatesOnStartup = BoolPref('auto_check_updates_on_startup', defaultValue: true);
  static const updateChannel = EnumPref<UpdateChannel>(
    'update_channel',
    values: UpdateChannel.values,
    defaultValue: UpdateChannel.stable,
  );
  // 2026-10-12 (plugin v1.37+, user ask): whether the profile may use the
  // Pre-release channel - the plugin's per-user allow list. Defaults to
  // allowed so a device on an older plugin keeps today's behavior.
  static const allowPrereleaseUpdates = BoolPref('allow_prerelease_updates', defaultValue: true);
  static BoolPref allowPrereleaseUpdatesForProfile(String profileId) =>
      BoolPref('allow_prerelease_updates_$profileId', defaultValue: true);
  // Forgejo base URL + token for the Beta and Prerelease update channels. Empty
  // by default (BACKLOG-AA79): nothing in the source points at anyone's server.
  // The jf-scrunchee plugin supplies both to every connected profile
  // (BACKLOG-H11), or they are entered in Settings → Updates; until both are
  // set those channels simply have nothing to check (`UpdateService.
  // isBetaChannelConfigured`). Unlike the plaintext tmdbApiKey pref, the token
  // grants repo access, so it is CredentialVault-protected at rest (see the
  // protect/reveal call sites in update_service.dart and
  // updates_settings_screen.dart). A read-only token does not cover the Logs
  // screen's "upload as issue" button (BACKLOG-E20), which also needs
  // write:issue.
  // Where the Beta channel (minor releases) comes from. Off (default): the public
  // GitHub repo, like Stable. On: the Forgejo server below, as the maintainer's
  // own server does. The Pre-release channel always comes from Forgejo
  // (BACKLOG-AA79). Plugin-managed (`betaFromForgejo`).
  static const betaFromForgejo = BoolPref('beta_from_forgejo', defaultValue: false);
  static const forgejoUpdateBaseUrl = StringPref('forgejo_update_base_url');
  static const forgejoUpdateToken = StringPref('forgejo_update_token');
  // Configurable rather than a hardcoded constant so a fork/clone of this app
  // just changes a setting to point Stable checks at their own GitHub repo,
  // no code edit needed — defaults to the upstream repo either way. Token is
  // optional: blank means an unauthenticated call (correct for a public
  // repo); entering one authenticates it (needed for a private repo) — no
  // separate public/private toggle, the token's presence is the signal.
  static const githubUpdateRepo = StringPref('github_update_repo', defaultValue: 'migingermohawk/scrunchee');
  static const githubUpdateToken = StringPref('github_update_token', defaultValue: '');
  static const showPerformanceOverlay = BoolPref('show_performance_overlay');
  static const autoHidePerformanceOverlay = BoolPref('auto_hide_performance_overlay', defaultValue: true);
  // Off by default (was on) — Trakt sync is expected to come from the
  // official Jellyfin server-side plugin for most users; enabling this app
  // path too risks duplicate/conflicting history, so it needs an explicit
  // opt-in (with a warning — see TraktSettingsScreen) rather than being on
  // the moment someone connects their account (#29).
  static const enableTraktScrobble = BoolPref('enable_trakt_scrobble', defaultValue: false);
  static const enableTraktWatchedSync = BoolPref('enable_trakt_watched_sync', defaultValue: false);
  // BACKLOG-U1: off by default like the two toggles above — an opt-in
  // feature, not a privacy-sensitive one, but no reason to surface a new
  // Home/Discovery row nobody asked for the moment Trakt gets connected.
  static const showTraktRecommendations = BoolPref('show_trakt_recommendations', defaultValue: false);
  // BACKLOG-U2: same reasoning as showTraktRecommendations above — off by
  // default, opt-in rather than a surprise new section on connect.
  static const showTraktComments = BoolPref('show_trakt_comments', defaultValue: false);
  // BACKLOG-U5: Comments section, generalized beyond Trakt. All three
  // default off, same opt-in reasoning as showTraktComments above — reading
  // needs no login for any of these three sources (verified live 2026-09-07),
  // but a new comments feed appearing unasked-for on connect is still not
  // wanted. showTraktComments (above) keeps its existing key/name for
  // backwards compatibility with anyone who already has it set.
  static const showTmdbComments = BoolPref('show_tmdb_comments', defaultValue: false);
  static const showScrobComments = BoolPref('show_scrob_comments', defaultValue: false);
  // BACKLOG-U8: same opt-in reasoning as showTraktRecommendations — off by
  // default, no surprise new row just because scrob's base URL/key are set.
  static const showScrobRecommendations = BoolPref('show_scrob_recommendations', defaultValue: false);
  // BACKLOG-U6: same reasoning again — off by default, separate from (not
  // replacing) showTraktFriendsActivity below.
  static const showScrobFriendsRatings = BoolPref('show_scrob_friends_ratings', defaultValue: false);
  // scrob has no per-app client key the way Trakt/TMDB do — each viewing
  // account needs its own base URL + static API key (see ScrobClient's own
  // doc comment for why this, and not a login flow, is the right auth
  // model here). Plaintext at rest like tmdbApiKey below, not
  // CredentialVault-protected — mirrors tmdbApiKey's own reasoning (a
  // read-only, user-scoped key, not a broad-access credential like the
  // Forgejo PAT), but still excluded from settings export (see
  // settings_export_service.dart's _denyKeys) since it is still a real
  // per-account credential, unlike a shared app-wide client key.
  static const scrobBaseUrl = StringPref('scrob_base_url', defaultValue: '');
  // Sealed on Windows (SEC-06), like the per-profile keys below.
  static const scrobApiKey = SealedStringPref('scrob_api_key', defaultValue: '');
  // What the app has learned a Scrob lacks (see ScrobCapabilities): a small JSON cache, not a setting
  // the user chooses, so it is not exported.
  static const scrobMissingFeatures = StringPref('scrob_missing_features', defaultValue: '');
  // The API key's own account username — needed because scrob's `/auth/me`
  // (the obvious way to resolve "my own numeric id") only accepts a real
  // JWT, not the static API key (confirmed live 2026-09-08: 401 via
  // ?api_key=); `/profile/search?q=<username>` does accept the key and
  // returns an `is_self` flag, so that's the only api_key-compatible path
  // to a friend-highlight-capable id (see ScrobClient.getFollowingUserIds).
  static const scrobUsername = StringPref('scrob_username', defaultValue: '');
  // BACKLOG-Z2 (2026-09-14): per-profile counterparts to the three globals
  // above, same reasoning/shape as taggedRowSourceForProfile — each Jellyfin
  // profile is meant to have its own scrob account, exactly like Seerr's own
  // per-profile ProfileRequestServiceConnection, but scrob's credentials were
  // left as plain device-wide prefs. Reported live: switching from
  // one profile to another kept showing the first profile's scrob identity on the
  // Friends tab/own profile, because both profiles' sessions read the same
  // global keys — whichever profile's sync ran most recently (or wrote
  // manually) won for every profile on the device. No explicit "revoke"
  // branch needed the way Seerr's ProfileRequestServiceConnection rows
  // needed one (see runScrunchSync): a profile that was never synced with
  // its own scrob key just reads its own key's plain compiled-in empty
  // default, never a leftover value from a different profile.
  static StringPref scrobBaseUrlForProfile(String profileId) =>
      StringPref('scrob_base_url_$profileId', defaultValue: '');
  static StringPref scrobApiKeyForProfile(String profileId) =>
      SealedStringPref('scrob_api_key_$profileId', defaultValue: '');
  static StringPref scrobUsernameForProfile(String profileId) =>
      StringPref('scrob_username_$profileId', defaultValue: '');
  // BACKLOG-U3: same reasoning again — off by default. Also gates a
  // real (if small, capped-concurrency) fetch per friend, lazily
  // triggered the first time a detail page needs it — so opt-in
  // matters more here than for U1/U2.
  static const showTraktFriendsActivity = BoolPref('show_trakt_friends_activity', defaultValue: false);
  static const enableSimklScrobble = BoolPref('enable_simkl_scrobble', defaultValue: true);
  static const matchContentFrameRate = BoolPref('match_content_frame_rate');
  static const tunneledPlayback = BoolPref('tunneled_playback', defaultValue: true);
  static const dvConversionMode = EnumPref<DvConversionModePreference>(
    'dv_conversion_mode',
    values: DvConversionModePreference.values,
    defaultValue: DvConversionModePreference.auto,
  );
  static const defaultQualityPreset = EnumPref<TranscodeQualityPreset>(
    'default_quality_preset',
    values: TranscodeQualityPreset.values,
    defaultValue: TranscodeQualityPreset.original,
  );
  static const autoPlayNextEpisode = BoolPref('auto_play_next_episode', defaultValue: true);
  // Defaults to mpv (false), not ExoPlayer — flipped from upstream plezy's
  // original `true` default per BACKLOG-K (player backend investigation):
  // upstream itself switched to defaulting mpv, validated on low-end TVs and
  // Hi10P hardware, and this fork's own `libmpv-android` carries independent
  // Dolby Vision/IEC61937 passthrough work beyond what upstream had at that
  // point. Safe to flip outright (no pref-key migration needed): `BoolPref`
  // never eagerly persists its default, so a user who explicitly chose
  // ExoPlayer already has `true` written to storage and is unaffected — only
  // installs that never touched the toggle pick up the new default.
  static const useExoPlayer = BoolPref('use_exoplayer', defaultValue: false);
  static const startupSection = EnumPref<NavigationTabId>(
    'startup_section',
    values: NavigationTabId.values,
    defaultValue: NavigationTabId.discover,
  );

  /// Order of the freely-reorderable main nav tabs (BACKLOG-C14) — Home and
  /// Settings are fixed anchors, not stored here at all; see
  /// `reorderableNavigationTabIds`/`resolveMainNavTabOrder`
  /// (`navigation_tabs.dart`) for the resolution logic `NavigationTab.
  /// getVisibleTabs` applies this against.
  static final mainNavTabOrder = StringListPref(
    'main_nav_tab_order',
    defaultValue: reorderableNavigationTabIds.map((t) => t.name).toList(),
  );

  /// Per-profile variant of [mainNavTabOrder] (`BACKLOG-G1` §3) — needed
  /// once nav tab order became plugin-syncable per Jellyfin account, so two
  /// profiles sharing one device don't clobber each other's synced order.
  /// Mirrors `homeRowOrderForProfile`'s shape; falls back to the global pref
  /// above when no profile is active, same idiom used throughout
  /// `runScrunchSync`.
  static StringListPref mainNavTabOrderForProfile(String profileId) => StringListPref('main_nav_tab_order_$profileId');
  static const alwaysKeepSidebarOpen = BoolPref('always_keep_sidebar_open');

  /// BACKLOG-AA53: the sidebar's look — see [NavigationStyle]. Per profile and
  /// plugin-managed (server default + per-user override), so the global key
  /// is only used before a profile is active.
  static const navigationStyle = EnumPref<NavigationStyle>(
    'navigation_style',
    values: NavigationStyle.values,
    defaultValue: NavigationStyle.faded,
  );
  static EnumPref<NavigationStyle> navigationStyleForProfile(String profileId) => EnumPref<NavigationStyle>(
    'navigation_style_$profileId',
    values: NavigationStyle.values,
    defaultValue: NavigationStyle.faded,
  );

  /// BACKLOG-AA62: the on-screen clock in the top-right corner (TV only).
  /// Server settings from the plugin (no per-user override), so global
  /// keys; on and 24-hour by default.
  static const clockEnabled = BoolPref('clock_enabled', defaultValue: true);

  static const clockUse24Hour = BoolPref('clock_use_24_hour', defaultValue: true);
  static const showUnwatchedCount = BoolPref('show_unwatched_count', defaultValue: true);
  static const showEpisodeNumberOnCards = BoolPref('show_episode_number_on_cards', defaultValue: true);
  static const showSeasonPostersOnTabs = BoolPref('show_season_posters_on_tabs');
  static const hideSpoilers = BoolPref('hide_spoilers');
  static const showNavBarLabels = BoolPref('show_nav_bar_labels', defaultValue: true);
  static const globalShaderPreset = StringPref('global_shader_preset', defaultValue: 'none');
  static const requireProfileSelectionOnOpen = BoolPref('require_profile_selection_on_open', defaultValue: true);
  static const useExternalPlayer = _UseExternalPlayerPref();
  static const forceTvMode = BoolPref('force_tv_mode');
  static const visualEffects = EnumPref<VisualEffectsSetting>(
    'visual_effects',
    values: VisualEffectsSetting.values,
    defaultValue: VisualEffectsSetting.auto,
  );
  static const ambientLighting = BoolPref('ambient_lighting');
  static const audioPassthrough = _AudioPassthroughPref();
  static const audioNormalization = BoolPref('audio_normalization');
  static const liveTvDefaultFavorites = BoolPref('live_tv_default_favorites');
  static const matchRefreshRate = BoolPref('match_refresh_rate');
  static const matchDynamicRange = BoolPref('match_dynamic_range');
  static const appLocale = _AppLocalePref();
  static const autoPip = _AutoPipPref();
  static const customDownloadPath = NullableStringPref('custom_download_path');
  static final companionRemoteLastHostAddress = NullableStringPref(
    'companion_remote_last_host_address',
    transform: _trimEmptyAsNull,
  );

  /// Devices paired by code for Send to & Remote (Feature 77), as JSON. Each
  /// holds the key the two devices agreed, so it is device-wide, not per profile.
  static const companionRemotePairedDevices = StringPref('companion_remote_paired_devices', defaultValue: '[]');

  /// This install's own random id for pairing, so pairing the same two
  /// devices again replaces the old entry instead of adding a second one.
  static const companionRemoteDeviceId = StringPref('companion_remote_device_id');

  /// The Send to & Remote key Scrunchee Sync gives this server account
  /// (Feature 77); empty when the server has no plugin, so pairing by code is
  /// the only way in.
  static StringPref companionRemoteKeyForConnection(String connectionId) =>
      StringPref('companion_remote_key_$connectionId');

  static final maxVolume = IntPref('max_volume', defaultValue: 100, transform: (v) => v.clamp(100, 300));
  static final subtitlePosition = IntPref('subtitle_position', defaultValue: 100, transform: (v) => v.clamp(0, 100));
  static final defaultPlaybackSpeed = DoublePref(
    'default_playback_speed',
    defaultValue: 1.0,
    transform: (v) => v.clamp(0.5, 3.0),
  );
  static final defaultBoxFitMode = IntPref('default_box_fit_mode', transform: (v) => v.clamp(0, 2));
  static final displaySwitchDelay = IntPref('display_switch_delay', transform: (v) => v.clamp(0, 10));

  static const themeMode = EnumPref<ThemeMode>(
    'theme_mode',
    values: ThemeMode.values,
    defaultValue: ThemeMode.system, // System everywhere, TV included (user, 2026-10-25, BACKLOG-AA97)
  );
  static const themePreset = EnumPref<ThemePreset>(
    'theme_preset',
    values: ThemePreset.values,
    defaultValue: ThemePreset.plum,
  );
  static const depthStyle = EnumPref<DepthStyle>(
    'depth_style',
    values: DepthStyle.values,
    defaultValue: DepthStyle.auto,
  );
  static const videoPlayerNavigationEnabled = BoolPref(
    'video_player_navigation_enabled',
    defaultValueProvider: TvDetectionService.isTVSync,
  );

  /// BACKLOG-AA61 / Feature 57: whether the host server runs (receive Send to,
  /// remote control). On by default on desktop and TV, off elsewhere, and only
  /// ever on while [showCompanionRemote] is.
  static const enableCompanionRemoteServer = BoolPref(
    'enable_companion_remote_server',
    defaultValueProvider: _isRemoteHostDevice,
  );

  /// Per profile once one is active, so the plugin can turn receiving off for
  /// one person's profile on a shared TV (Feature 57).
  static BoolPref enableCompanionRemoteServerForProfile(String profileId) =>
      BoolPref('enable_companion_remote_server_$profileId', defaultValueProvider: _isRemoteHostDevice);

  /// Desktop and TV are the devices that receive (Send to, remote control).
  static bool _isRemoteHostDevice() => PlatformDetector.isDesktopOS() || TvDetectionService.isTVSync();

  /// BACKLOG-AA61 / Feature 57: whether Send to & Remote is shown at all (the
  /// Home button, the host switch). On by default again now that it carries
  /// Send to (it was off by default in Feature 54); per profile and plugin-managed
  /// (server default + per-user override), so the global key is only used
  /// before a profile is active.
  static const showCompanionRemote = BoolPref('show_companion_remote', defaultValue: true);
  static BoolPref showCompanionRemoteForProfile(String profileId) =>
      BoolPref('show_companion_remote_$profileId', defaultValue: true);

  /// Feature 71: in-app notifications about the profile's own Seerr requests. On by default; per
  /// profile and plugin-managed (server default + per-user override).
  static const requestNotifications = BoolPref('request_notifications', defaultValue: true);
  static BoolPref requestNotificationsForProfile(String profileId) =>
      BoolPref('request_notifications_$profileId', defaultValue: true);

  /// When Scrob people show their Jellyfin picture instead of their Scrob one (display only, see
  /// `ScrobPicturesProvider`). Always by default; per profile and plugin-managed (server default +
  /// per-user override).
  static const scrobPictureMode = EnumPref<ScrobPictureMode>(
    'scrob_picture_mode',
    values: ScrobPictureMode.values,
    defaultValue: ScrobPictureMode.always,
  );
  static EnumPref<ScrobPictureMode> scrobPictureModeForProfile(String profileId) =>
      EnumPref('scrob_picture_mode_$profileId', values: ScrobPictureMode.values, defaultValue: ScrobPictureMode.always);

  /// Feature 71: the notification list for a profile (JSON, see `RequestNotificationStore`).
  /// Plugin v1.64+: whether this profile may cancel and refresh other people's requests without
  /// being an administrator (set by the plugin on each sync).
  static BoolPref canManageRequestsForProfile(String profileId) => BoolPref('can_manage_requests_$profileId');

  static StringPref requestNotificationDataForProfile(String profileId) =>
      StringPref('request_notification_data_$profileId', defaultValue: '');
  static const startInFullscreen = BoolPref('start_in_fullscreen');
  static const exitFullscreenOnPlayerClose = BoolPref('exit_fullscreen_on_player_close');

  static const bufferSize = _BufferSizePref();
  static const libraryDensity = _LibraryDensityPref();

  /// BACKLOG-Y33 follow-up (2026-10-04, explicit user direction): "I think
  /// we need two settings to replace the single density — Library Grid
  /// which only changes the grid-based columns... Row which applies to any
  /// rail." `libraryDensity` above stays grid-only (Browse All, cast
  /// filmography, Discovery browse grids — unchanged). This is the new,
  /// separate one: every TV rail row (Home, Discovery, Library
  /// Recommended, and every hub on the Library/Discovery detail screens),
  /// 1–5, default 3 — deliberately chosen so default == today's existing
  /// fixed rail size (nothing changes until the user actually touches this
  /// setting). See `GenericHubRow._getTvCardWidth`'s own doc for the
  /// density→target-cards mapping.
  static const rowDensity = IntPref('row_density', defaultValue: LibraryDensity.defaultValue);

  /// BACKLOG-AA39: how many titles every row shows before its View All card
  /// (5–30 in steps of 5) — see `RowItemLimit`. Per profile and
  /// plugin-managed (server default + per-user override), so the global
  /// key is only used before a profile is active.
  static const rowItemLimit = IntPref('row_item_limit', defaultValue: 10);
  static IntPref rowItemLimitForProfile(String profileId) => IntPref('row_item_limit_$profileId', defaultValue: 10);
  static const episodePosterMode = _EpisodePosterModePref();
  static const continueWatchingAction = EnumPref<ContinueWatchingAction>(
    'continue_watching_action',
    values: ContinueWatchingAction.values,
    defaultValue: ContinueWatchingAction.play,
  );
  static const episodeAction = EnumPref<EpisodeAction>(
    'episode_action',
    values: EpisodeAction.values,
    defaultValue: EpisodeAction.play,
  );
  static const mpvConfigText = _MpvConfigTextPref();

  static final keyboardShortcuts = JsonPref<Map<String, String>>(
    'keyboard_shortcuts',
    defaultValue: _defaultKeyboardShortcuts(),
    encode: json.encode,
    decode: _decodeKeyboardShortcuts,
  );
  static final keyboardHotkeys = JsonPref<Map<String, HotKey>>(
    'keyboard_hotkeys',
    defaultValue: _defaultKeyboardHotkeys(),
    encode: (v) => json.encode(v.map((k, hk) => MapEntry(k, SettingsService.serializeHotKey(hk)))),
    decode: _decodeKeyboardHotkeys,
  );
  static final mediaVersionPreferences = JsonPref<Map<String, int>>(
    'media_version_preferences',
    defaultValue: const {},
    encode: json.encode,
    decode: (raw) => (raw as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int)),
  );
  static final customShaderPresets = JsonPref<List<Map<String, dynamic>>>(
    'custom_shader_presets',
    defaultValue: const [],
    encode: json.encode,
    decode: (raw) => (raw as List).cast<Map<String, dynamic>>(),
  );
  static final selectedExternalPlayer = JsonPref<ExternalPlayer>(
    'selected_external_player',
    defaultValue: KnownPlayers.systemDefault,
    encode: (p) => json.encode(p.toJson()),
    decode: (raw) => ExternalPlayer.fromJson(raw as Map<String, dynamic>),
  );
  static final customExternalPlayers = JsonPref<List<ExternalPlayer>>(
    'custom_external_players',
    defaultValue: const [],
    encode: (v) => json.encode(v.map((p) => p.toJson()).toList()),
    decode: (raw) => (raw as List).map((e) => ExternalPlayer.fromJson(e as Map<String, dynamic>)).toList(),
  );
  static final mpvPresets = JsonPref<List<MpvPreset>>(
    'mpv_config_presets',
    defaultValue: const [],
    encode: (v) => json.encode(v.map((p) => p.toJson()).toList()),
    decode: _decodeMpvPresets,
  );

  static IntPref watchedThresholdPref(ServerId serverId) => IntPref('watched_threshold_$serverId', defaultValue: 90);

  static EnumPref<TrackerLibraryFilterMode> trackerFilterModePref(TrackerService s) => EnumPref(
    'tracker_library_filter_mode_${s.name}',
    values: TrackerLibraryFilterMode.values,
    defaultValue: TrackerLibraryFilterMode.blacklist,
  );

  static StringListPref trackerFilterIdsPref(TrackerService s) =>
      StringListPref('tracker_library_filter_ids_${s.name}');

  /// Library-tab visibility (BACKLOG-V1): one global master switch per tab
  /// concept (default on), plus a per-concept list of library ids where it's
  /// been overridden off. A library's tab is visible iff the master is on
  /// AND its globalKey isn't in the exclusion list — never the reverse
  /// (there's no "off by default, opt specific libraries in" case here).
  static const showGenreTab = BoolPref('show_genre_tab', defaultValue: true);
  static const showCollectionsTab = BoolPref('show_collections_tab', defaultValue: true);
  static const showPlaylistsTab = BoolPref('show_playlists_tab', defaultValue: true);
  static const hiddenGenreTabLibraryIds = StringListPref('hidden_genre_tab_library_ids');
  static const hiddenCollectionsTabLibraryIds = StringListPref('hidden_collections_tab_library_ids');
  static const hiddenPlaylistsTabLibraryIds = StringListPref('hidden_playlists_tab_library_ids');

  /// BACKLOG-Y35 — the new "Watched" library tab, same V1 visibility shape
  /// as every other hideable tab above.
  static const showWatchedTab = BoolPref('show_watched_tab', defaultValue: true);
  static const hiddenWatchedTabLibraryIds = StringListPref('hidden_watched_tab_library_ids');

  /// BACKLOG-Y35 — global "hide watched content" toggle, applied to Home
  /// rails, Library Browse, and Discovery's catalog rows (the last only
  /// where the active server is Jellyfin — Plex has no TMDB-id library
  /// lookup to match a Discovery title against). Off by default, same
  /// opt-in reasoning as every other filtering toggle in this app.
  ///
  /// Feature 46 / BACKLOG-AA28: superseded by the per-profile scope in
  /// `hide_watched_scope.dart`; kept as that scope's default for profiles
  /// that haven't picked one yet (on = Library and Discovery).
  static const hideWatchedContent = BoolPref('hide_watched_content', defaultValue: false);

  /// BACKLOG-Y38 follow-up (2026-10-05, explicit user request): Recommended/
  /// Browse used to be permanently always-on ("Only genres/collections/
  /// playlists are user-hideable" — the old rule). Now hideable the same
  /// way as the other three. `_getVisibleTabs` (libraries_screen.dart) falls
  /// back to showing Browse if a library would otherwise end up with zero
  /// visible tabs (e.g. every tab hidden by mistake), so this can never
  /// produce a totally blank library screen.
  static const showRecommendedTab = BoolPref('show_recommended_tab', defaultValue: true);
  static const showBrowseTab = BoolPref('show_browse_tab', defaultValue: true);
  static const hiddenRecommendedTabLibraryIds = StringListPref('hidden_recommended_tab_library_ids');
  static const hiddenBrowseTabLibraryIds = StringListPref('hidden_browse_tab_library_ids');

  /// Library-tab order (BACKLOG-V1 follow-up): a global default order,
  /// applied to every library, plus an optional per-library override (empty
  /// list = no override, fall back to the global order). The first entry in
  /// the resolved order is what opens by default when a library is selected.
  static final libraryTabOrder = StringListPref(
    'library_tab_order',
    defaultValue: LibraryTabType.values.map((t) => t.name).toList(),
  );
  static StringListPref libraryTabOrderOverridePref(String libraryGlobalKey) =>
      StringListPref('library_tab_order_override_$libraryGlobalKey');

  /// BACKLOG-Y38 — plugin-synced per-user layer, sitting between the global
  /// [libraryTabOrder] default and the per-library override above in
  /// precedence (per-library override wins if set, else this, else the
  /// global default). `libraryTabOrder`/`libraryHiddenTabs` themselves also
  /// double as the admin's shared default once synced (profileId == null
  /// writes there, same pattern as every other plugin-managed field — see
  /// `runScrunchSync`). Empty = no per-user override, matching
  /// [libraryTabOrderOverridePref]'s own convention.
  static StringListPref libraryTabOrderForProfile(String profileId) =>
      StringListPref('library_tab_order_profile_$profileId');

  /// Companion to [libraryTabOrder]/[libraryTabOrderForProfile] — which tab
  /// types are hidden by default (Recommended/Browse are never meaningfully
  /// hideable; hiding them here is a no-op, matching `_isTabEnabledBySettings`'s
  /// own always-on rule for those two). Additive with the existing
  /// per-library hidden-id lists above: a library already hidden there stays
  /// hidden regardless of this.
  static const libraryHiddenTabs = StringListPref('library_hidden_tabs');
  static StringListPref libraryHiddenTabsForProfile(String profileId) =>
      StringListPref('library_hidden_tabs_profile_$profileId');

  SettingsService._();

  static SettingsService? _cachedInstance;

  static Future<SettingsService> getInstance() async {
    _cachedInstance ??= await BaseSharedPreferencesService.initializeInstance(() => SettingsService._());
    return _cachedInstance!;
  }

  /// Synchronous access to the singleton, or null if not yet initialized.
  static SettingsService? get instanceOrNull => _cachedInstance;

  /// Synchronous access to the bootstrapped singleton.
  static SettingsService get instance {
    final instance = _cachedInstance;
    if (instance == null) {
      throw StateError('SettingsService has not been initialized. Call SettingsService.getInstance() first.');
    }
    return instance;
  }

  /// Drop the cached singleton so the next [getInstance] call rebuilds against
  /// the current SharedPreferences state. Test-only — pair with
  /// [BaseSharedPreferencesService.resetForTesting].
  @visibleForTesting
  static void resetForTesting() {
    _cachedInstance = null;
  }

  static Map<String, String> defaultKeyboardShortcuts() => _defaultKeyboardShortcuts();
  static Map<String, HotKey> defaultKeyboardHotkeys() => _defaultKeyboardHotkeys();

  /// Unknown libraries are allowed only when no filter is configured.
  bool isLibraryAllowedForTracker(TrackerService service, String? libraryGlobalKey) {
    final filterIds = read(trackerFilterIdsPref(service));
    final mode = read(trackerFilterModePref(service));
    if (libraryGlobalKey == null) {
      return mode == TrackerLibraryFilterMode.blacklist && filterIds.isEmpty;
    }
    final inList = filterIds.contains(libraryGlobalKey);
    return mode == TrackerLibraryFilterMode.blacklist ? !inList : inList;
  }

  Future<void> removeCustomExternalPlayer(String id) async {
    final players = read(customExternalPlayers).where((p) => p.id != id).toList();
    await write(customExternalPlayers, players);
    if (read(selectedExternalPlayer).id == id) {
      await write(selectedExternalPlayer, KnownPlayers.systemDefault);
    }
  }

  /// Parse raw config text into a `Map<String, String>` (skip blanks and # comments).
  static Map<String, String> parseMpvConfigText(String text) {
    final result = <String, String>{};
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final eqIndex = trimmed.indexOf('=');
      if (eqIndex <= 0) continue;
      final k = trimmed.substring(0, eqIndex).trim();
      final v = trimmed.substring(eqIndex + 1).trim();
      if (k.isNotEmpty) result[k] = v;
    }
    return result;
  }

  /// Save a new preset (overwrites existing with same name).
  Future<void> saveMpvPreset(String name, String text) async {
    final presets = read(mpvPresets).where((p) => p.name != name).toList();
    presets.add(MpvPreset(name: name, text: text, createdAt: DateTime.now()));
    await write(mpvPresets, presets);
  }

  Future<void> deleteMpvPreset(String name) async {
    final presets = read(mpvPresets).where((p) => p.name != name).toList();
    await write(mpvPresets, presets);
  }

  /// Load a preset (replaces current config text).
  Future<void> loadMpvPreset(String name) async {
    final presets = read(mpvPresets);
    final preset = presets.firstWhere((p) => p.name == name, orElse: () => throw Exception('Preset not found: $name'));
    await write(mpvConfigText, preset.text);
  }

  static const _modifierMap = <String, HotKeyModifier>{
    'alt': HotKeyModifier.alt,
    'control': HotKeyModifier.control,
    'shift': HotKeyModifier.shift,
    'meta': HotKeyModifier.meta,
    'capsLock': HotKeyModifier.capsLock,
    'fn': HotKeyModifier.fn,
  };

  static Map<String, dynamic> serializeHotKey(HotKey hotKey) {
    // Use USB HID code for reliable serialization across debug/release modes.
    final usbHidCode = hotKey.key.usbHidUsage.toRadixString(16).padLeft(8, '0');
    return {'key': usbHidCode, 'modifiers': hotKey.modifiers?.map((m) => m.name).toList() ?? []};
  }

  static HotKey? deserializeHotKey(Map<String, dynamic> data) {
    try {
      final keyString = data['key'] as String;
      final modifierNames = (data['modifiers'] as List<dynamic>).cast<String>();
      final modifiers = modifierNames
          .map((name) => _modifierMap[name])
          .where((m) => m != null)
          .cast<HotKeyModifier>()
          .toList();
      // Try parsing as USB HID code first (new format), fall back to string parsing.
      final usbHidCode = int.tryParse(keyString, radix: 16);
      final key = usbHidCode != null ? PhysicalKeyboardKey(usbHidCode) : _findKeyByString(keyString);
      if (key != null) {
        return HotKey(key: key, modifiers: modifiers.isNotEmpty ? modifiers : null);
      }
    } catch (_) {
      // Ignore deserialization errors.
    }
    return null;
  }

  // Pattern-based key name matching (lowercase keys for case-insensitive matching).
  static const _keyNameMap = <String, PhysicalKeyboardKey>{
    'space': PhysicalKeyboardKey.space,
    'backspace': PhysicalKeyboardKey.backspace,
    'delete': PhysicalKeyboardKey.delete,
    'enter': PhysicalKeyboardKey.enter,
    'escape': PhysicalKeyboardKey.escape,
    'tab': PhysicalKeyboardKey.tab,
    'capslock': PhysicalKeyboardKey.capsLock,
    'arrowleft': PhysicalKeyboardKey.arrowLeft,
    'arrowup': PhysicalKeyboardKey.arrowUp,
    'arrowright': PhysicalKeyboardKey.arrowRight,
    'arrowdown': PhysicalKeyboardKey.arrowDown,
    'home': PhysicalKeyboardKey.home,
    'end': PhysicalKeyboardKey.end,
    'pageup': PhysicalKeyboardKey.pageUp,
    'pagedown': PhysicalKeyboardKey.pageDown,
    'equal': PhysicalKeyboardKey.equal,
    'minus': PhysicalKeyboardKey.minus,
  };

  static const _functionKeyMap = <String, PhysicalKeyboardKey>{
    'f1': PhysicalKeyboardKey.f1,
    'f2': PhysicalKeyboardKey.f2,
    'f3': PhysicalKeyboardKey.f3,
    'f4': PhysicalKeyboardKey.f4,
    'f5': PhysicalKeyboardKey.f5,
    'f6': PhysicalKeyboardKey.f6,
    'f7': PhysicalKeyboardKey.f7,
    'f8': PhysicalKeyboardKey.f8,
    'f9': PhysicalKeyboardKey.f9,
    'f10': PhysicalKeyboardKey.f10,
    'f11': PhysicalKeyboardKey.f11,
    'f12': PhysicalKeyboardKey.f12,
  };

  static const _digitKeyMap = <String, PhysicalKeyboardKey>{
    'digit0': PhysicalKeyboardKey.digit0,
    'digit1': PhysicalKeyboardKey.digit1,
    'digit2': PhysicalKeyboardKey.digit2,
    'digit3': PhysicalKeyboardKey.digit3,
    'digit4': PhysicalKeyboardKey.digit4,
    'digit5': PhysicalKeyboardKey.digit5,
    'digit6': PhysicalKeyboardKey.digit6,
    'digit7': PhysicalKeyboardKey.digit7,
    'digit8': PhysicalKeyboardKey.digit8,
    'digit9': PhysicalKeyboardKey.digit9,
  };

  static const _letterKeyMap = <String, PhysicalKeyboardKey>{
    'keya': PhysicalKeyboardKey.keyA,
    'keyb': PhysicalKeyboardKey.keyB,
    'keyc': PhysicalKeyboardKey.keyC,
    'keyd': PhysicalKeyboardKey.keyD,
    'keye': PhysicalKeyboardKey.keyE,
    'keyf': PhysicalKeyboardKey.keyF,
    'keyg': PhysicalKeyboardKey.keyG,
    'keyh': PhysicalKeyboardKey.keyH,
    'keyi': PhysicalKeyboardKey.keyI,
    'keyj': PhysicalKeyboardKey.keyJ,
    'keyk': PhysicalKeyboardKey.keyK,
    'keyl': PhysicalKeyboardKey.keyL,
    'keym': PhysicalKeyboardKey.keyM,
    'keyn': PhysicalKeyboardKey.keyN,
    'keyo': PhysicalKeyboardKey.keyO,
    'keyp': PhysicalKeyboardKey.keyP,
    'keyq': PhysicalKeyboardKey.keyQ,
    'keyr': PhysicalKeyboardKey.keyR,
    'keys': PhysicalKeyboardKey.keyS,
    'keyt': PhysicalKeyboardKey.keyT,
    'keyu': PhysicalKeyboardKey.keyU,
    'keyv': PhysicalKeyboardKey.keyV,
    'keyw': PhysicalKeyboardKey.keyW,
    'keyx': PhysicalKeyboardKey.keyX,
    'keyy': PhysicalKeyboardKey.keyY,
    'keyz': PhysicalKeyboardKey.keyZ,
  };

  static PhysicalKeyboardKey? _findKeyByString(String keyString) {
    final normalized = keyString.toLowerCase();

    // Try extracting USB HID code from toString() output:
    // PhysicalKeyboardKey#ec9ed(usbHidUsage: "0x0007002c", debugName: "Space")
    final usbHidMatch = RegExp(r'usbhidusage: "0x([0-9a-f]+)"').firstMatch(normalized);
    if (usbHidMatch != null) {
      final code = int.tryParse(usbHidMatch.group(1)!, radix: 16);
      if (code != null) return PhysicalKeyboardKey(code);
    }

    for (final entry in _keyNameMap.entries) {
      if (normalized.contains(entry.key)) return entry.value;
    }
    // Function keys before digits to avoid f1 matching f10.
    for (final entry in _functionKeyMap.entries) {
      if (normalized.contains(entry.key)) return entry.value;
    }
    for (final entry in _digitKeyMap.entries) {
      if (normalized.contains(entry.key)) return entry.value;
    }
    for (final entry in _letterKeyMap.entries) {
      if (normalized.contains(entry.key)) return entry.value;
    }

    return null;
  }

  /// Settings that "Reset All Settings" actually resets. Mirrors the original
  /// reset surface — notably excludes user-customized data (intro/credits regex
  /// patterns) and opt-in toggles prior versions didn't reset, so behavior
  /// stays identical for users.
  static List<Pref<Object?>> _resettablePrefs() => [
    enableDebugLogging,
    bufferSize,
    enableHardwareDecoding,
    enableHDR,
    preferredVideoCodec,
    preferredAudioCodec,
    viewMode,
    showHeroSection,
    continueWatchingAction,
    episodeAction,
    seekTimeSmall,
    seekTimeLarge,
    sleepTimerDuration,
    audioSyncOffset,
    subtitleSyncOffset,
    subtitleSearchLanguage,
    volume,
    maxVolume,
    subtitleFontSize,
    subtitleTextColor,
    subtitleBorderSize,
    subtitleBorderColor,
    subtitleBackgroundColor,
    subtitleBackgroundOpacity,
    subtitlePosition,
    rememberTrackSelections,
    showTrailers,
    customDownloadPathType,
    downloadOnWifiOnly,
    downloadIncludeSpecials,
    autoCheckUpdatesOnStartup,
    updateChannel,
    showPerformanceOverlay,
    autoHidePerformanceOverlay,
    enableTraktScrobble,
    enableTraktWatchedSync,
    showTraktRecommendations,
    showTraktComments,
    showTmdbComments,
    showScrobComments,
    showScrobRecommendations,
    showScrobFriendsRatings,
    scrobPictureMode,
    showTraktFriendsActivity,
    enableSimklScrobble,
    matchContentFrameRate,
    tunneledPlayback,
    dvConversionMode,
    defaultPlaybackSpeed,
    defaultBoxFitMode,
    autoPlayNextEpisode,
    useExoPlayer,
    startupSection,
    alwaysKeepSidebarOpen,
    navigationStyle,
    showCompanionRemote,
    clockEnabled,
    clockUse24Hour,
    showUnwatchedCount,
    showEpisodeNumberOnCards,
    showSeasonPostersOnTabs,
    hideSpoilers,
    showNavBarLabels,
    globalShaderPreset,
    requireProfileSelectionOnOpen,
    useExternalPlayer,
    forceTvMode,
    visualEffects,
    ambientLighting,
    audioPassthrough,
    audioNormalization,
    themeMode,
    themePreset,
    depthStyle,
    keyboardShortcuts,
    keyboardHotkeys,
    libraryDensity,
    rowDensity,
    episodePosterMode,
    mediaVersionPreferences,
    appLocale,
    customDownloadPath,
    videoPlayerNavigationEnabled,
    mpvConfigText,
    mpvPresets,
    autoPip,
    customShaderPresets,
    selectedExternalPlayer,
    customExternalPlayers,
    companionRemoteLastHostAddress,
  ];

  /// Every setting on the Subtitle styling page.
  static final List<Pref<Object?>> subtitleStylePrefs = [
    subAssOverride,
    subtitleRenderResolution,
    subtitleFontSize,
    subtitleTextColor,
    subtitlePosition,
    subtitleBold,
    subtitleItalic,
    subtitleBorderSize,
    subtitleBorderColor,
    subtitleBackgroundOpacity,
    subtitleBackgroundColor,
  ];

  Future<void> resetSubtitleStyle() async {
    await Future.wait(subtitleStylePrefs.map((p) => prefs.remove(p.key)));
    refreshListenables();
  }

  Future<void> resetAllSettings() async {
    final resettable = _resettablePrefs();
    await Future.wait([
      ...resettable.map((p) => prefs.remove(p.key)),
      // Legacy migration sentinels — removed alongside the keys they guarded.
      prefs.remove(_legacyUseSeasonPosterKey),
      prefs.remove(_legacyMpvConfigEntriesKey),
      prefs.remove(_bufferSizeMigratedKey),
      ...TrackerService.values.expand(
        (s) => [prefs.remove(trackerFilterModePref(s).key), prefs.remove(trackerFilterIdsPref(s).key)],
      ),
    ]);
    refreshListenables();
  }

  /// Push current stored values into every active listenable. Use after bulk
  /// operations that bypass [write] (e.g. import-from-file rewrites the
  /// underlying SharedPreferences directly).
  void refreshListenables() {
    refreshActiveListenables();
  }

  Future<void> clearCache() async {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    await ArtworkCacheManager.instance.emptyCache();
  }
}
