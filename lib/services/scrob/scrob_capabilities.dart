import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../settings_service.dart';

/// The parts of Scrunchee that need endpoints a stock Scrob does not have. They come with the
/// Scrunchee fork of Scrob (see the README); against a stock Scrob they are hidden instead of
/// showing an empty row or an error.
enum ScrobFeature {
  /// "Picked for you" (`GET /media/recommended`).
  recommendations(_Detect.routeMissing),

  /// Hiding titles you have already watched in Discovery (`GET /history/watched-ids`).
  watchedIds(_Detect.routeMissing),

  /// The "Watched by" avatars (`GET /media/{type}/{id}/watchers`).
  watchers(_Detect.routeMissing),

  /// A friend's rating next to a title (`GET /profile/{id}/rating`).
  friendRatings(_Detect.routeMissing),

  /// The full following list (`GET /profile/{id}/following-list`); a stock Scrob only has the
  /// first eight on the profile.
  followLists(_Detect.routeMissing),

  /// Posting, editing and deleting comments with an API key.
  commentWrite(_Detect.apiKeyNotAccepted);

  const ScrobFeature(this._detect);
  final _Detect _detect;
}

enum _Detect {
  /// The route does not exist: stock Scrob answers `404 {"detail": "Not Found"}`.
  routeMissing,

  /// The route exists but only takes a login token: stock Scrob answers `401 {"detail":
  /// "Not authenticated"}` to a request that carried only an API key. (The fork says
  /// "Could not validate credentials" when the key itself is wrong, which is a different problem.)
  apiKeyNotAccepted,
}

/// Remembers, per Scrob address, which [ScrobFeature]s that Scrob turned out not to have.
///
/// It learns from the answers the app already gets, so nothing is probed up front: the first call
/// to a missing endpoint notices, and from then on the feature is hidden. What it learned is kept
/// for [recheckAfter], then forgotten so a Scrob that has been upgraded is noticed. A different
/// address is a different Scrob.
class ScrobCapabilities extends ChangeNotifier {
  /// For tests, or to keep the memory somewhere else. By default it is kept in the app's settings.
  ScrobCapabilities({String Function()? read, void Function(String value)? write, DateTime Function()? now})
    : _read = read ?? _readSetting,
      _write = write ?? _writeSetting,
      _now = now ?? DateTime.now;

  /// The one the app uses.
  static final ScrobCapabilities instance = ScrobCapabilities();

  /// How long a missing feature stays hidden before the app tries it again.
  static const recheckAfter = Duration(hours: 24);

  final String Function() _read;
  final void Function(String value) _write;
  final DateTime Function() _now;

  // The memory must never break a request: if the settings are not available (they always are in the
  // app, but a test may not have set them up) it simply remembers nothing.
  static String _readSetting() {
    try {
      return SettingsService.instance.read(SettingsService.scrobMissingFeatures);
    } catch (_) {
      return '';
    }
  }

  static void _writeSetting(String value) {
    try {
      SettingsService.instance.write(SettingsService.scrobMissingFeatures, value);
    } catch (_) {
      // Nothing to remember it in.
    }
  }

  /// `{address: {feature name: when it was noticed, in milliseconds since 1970}}`.
  Map<String, Map<String, int>> _load() {
    final raw = _read();
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.value is Map)
            entry.key.toString(): {
              for (final f in (entry.value as Map).entries)
                if (f.value is int) f.key.toString(): f.value as int,
            },
      };
    } catch (_) {
      return {};
    }
  }

  static String _normalise(String baseUrl) => baseUrl.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');

  bool _fresh(int noticedAtMs) => _now().difference(DateTime.fromMillisecondsSinceEpoch(noticedAtMs)) < recheckAfter;

  /// Whether to offer [feature] for the Scrob at [baseUrl]. True until the app has seen that
  /// Scrob lack it (and again once [recheckAfter] has passed).
  bool isSupported(String baseUrl, ScrobFeature feature) {
    final noticed = _load()[_normalise(baseUrl)]?[feature.name];
    return noticed == null || !_fresh(noticed);
  }

  /// The features the Scrob at [baseUrl] is currently known to lack, in declaration order.
  List<ScrobFeature> missing(String baseUrl) {
    final noticed = _load()[_normalise(baseUrl)] ?? const {};
    return [
      for (final f in ScrobFeature.values)
        if (noticed[f.name] != null && _fresh(noticed[f.name]!)) f,
    ];
  }

  /// Learn from one answer. A `200` shows the feature is there; the answers described on
  /// [ScrobFeature] show it is not; anything else (a timeout, a server error, a wrong key) says
  /// nothing either way and changes nothing.
  void observe(String baseUrl, ScrobFeature feature, int statusCode, String body) {
    if (statusCode == 200) {
      _set(baseUrl, feature, missing: false);
      return;
    }
    final absent = switch (feature._detect) {
      _Detect.routeMissing => statusCode == 405 || (statusCode == 404 && _detail(body) == 'Not Found'),
      _Detect.apiKeyNotAccepted => statusCode == 401 && _detail(body) == 'Not authenticated',
    };
    if (absent) _set(baseUrl, feature, missing: true);
  }

  /// Forget what was learned about the Scrob at [baseUrl], so the next use tries everything again
  /// ("Check again", or after its address or key was changed).
  void forget(String baseUrl) {
    final all = _load();
    if (all.remove(_normalise(baseUrl)) != null) {
      _save(all);
      notifyListeners();
    }
  }

  void _set(String baseUrl, ScrobFeature feature, {required bool missing}) {
    final key = _normalise(baseUrl);
    final all = _load();
    final wasMissing = all[key]?[feature.name] != null && _fresh(all[key]![feature.name]!);
    if (missing) {
      // Keep the first time it was noticed, so a Scrob that keeps lacking it is rechecked on
      // schedule instead of being pushed back by every failed call.
      if (wasMissing) return;
      (all[key] ??= {})[feature.name] = _now().millisecondsSinceEpoch;
    } else {
      if (all[key]?.remove(feature.name) == null) return;
      if (all[key]!.isEmpty) all.remove(key);
    }
    _save(all);
    notifyListeners();
  }

  void _save(Map<String, Map<String, int>> all) {
    // Drop what has expired so the setting does not grow.
    final live = <String, Map<String, int>>{};
    for (final entry in all.entries) {
      final kept = {
        for (final f in entry.value.entries)
          if (_fresh(f.value)) f.key: f.value,
      };
      if (kept.isNotEmpty) live[entry.key] = kept;
    }
    _write(live.isEmpty ? '' : jsonEncode(live));
  }

  static String? _detail(String body) {
    try {
      final decoded = jsonDecode(body);
      final detail = decoded is Map ? decoded['detail'] : null;
      return detail is String ? detail : null;
    } catch (_) {
      return null;
    }
  }
}
