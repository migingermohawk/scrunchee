import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../media/discover_media_item.dart';
import '../mixins/disposable_change_notifier_mixin.dart';
import '../models/scrob/scrob_recommendation.dart';
import '../services/scrob/scrob_capabilities.dart';
import '../services/scrob/scrob_client.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../utils/future_extensions.dart';
import 'seerr_provider.dart';

/// Owns the active profile's scrob-powered "Picked for You"
/// recommendations (BACKLOG-U8) — resolved through Seerr, same reasoning as
/// [TraktRecommendationsProvider]: scrob's own response does carry a
/// poster/release-date/rating, but everything beyond the tmdb id is
/// resolved through Seerr's own TMDB-backed detail lookup instead, so this
/// row gets the same real availability/request status the Trakt row does
/// rather than a second, inconsistent data path.
///
/// Unlike [TraktRecommendationsProvider], there's no separate "account
/// connected" concept to depend on — scrob auth is a plain base URL + API
/// key read straight from [SettingsService] (see `ScrobClient`'s own doc
/// comment for why a static key, not a login flow, is the right model
/// here), so this only depends on [SeerrProvider].
///
/// Deliberately does **not** offer a "Mark as Watched" action the way the
/// Trakt row does (BACKLOG-U1) — scrob has no equivalent "add a bare watch
/// event with no specific playback" endpoint the way Trakt's history-add
/// does; its closest analog (`POST /media/collect`) means something
/// different (added to collection, not marked watched) and wasn't asked
/// for. Recommendation items open the plain `RequestDetailScreen`, same as
/// any other Seerr-backed row.
class ScrobRecommendationsProvider extends ChangeNotifier with DisposableChangeNotifierMixin {
  /// Same reasoning as `TraktRecommendationsProvider._maxItemsPerType` —
  /// each item is its own Seerr round-trip, capped so a long scrob
  /// recommendation list doesn't resolve dozens of detail calls for one row.
  static const _maxItemsPerType = 15;

  /// [profileId] (BACKLOG-Z2) — see `ScrobProfileProvider`'s own doc comment
  /// for why a constructor-time value is enough here, no live rebind hook.
  ScrobRecommendationsProvider({
    String? profileId,
    ScrobCapabilities? capabilities,
    @visibleForTesting http.Client? debugHttpClient,
  }) : _profileId = profileId,
       _capabilities = capabilities ?? ScrobCapabilities.instance,
       _debugHttpClient = debugHttpClient {
    _capabilities.addListener(_onCapabilitiesChanged);
  }

  final String? _profileId;
  final http.Client? _debugHttpClient;

  /// A stock Scrob has no `/media/recommended`; once the app has seen that, the row is hidden.
  final ScrobCapabilities _capabilities;

  void _onCapabilitiesChanged() {
    _applyAvailability();
    safeNotifyListeners();
  }

  @override
  void dispose() {
    _capabilities.removeListener(_onCapabilitiesChanged);
    super.dispose();
  }

  SeerrProvider? _seerr;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  List<DiscoverMediaItem> _movies = const [];
  List<DiscoverMediaItem> get movies => _movies;

  List<DiscoverMediaItem> _tv = const [];
  List<DiscoverMediaItem> get tv => _tv;

  String get _baseUrl => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobBaseUrl)
      : SettingsService.instance.read(SettingsService.scrobBaseUrlForProfile(_profileId));
  String get _apiKey => _profileId == null
      ? SettingsService.instance.read(SettingsService.scrobApiKey)
      : SettingsService.instance.read(SettingsService.scrobApiKeyForProfile(_profileId));

  /// The "Scrob Recommendations" toggle — the active profile's own, which is
  /// what Settings > Comments and the plugin both write (the global one is
  /// only used before a profile is active). This used to read the global
  /// pref always, so the Home row could never turn on.
  BoolPref get _togglePref => _profileId == null
      ? SettingsService.showScrobRecommendations
      : SettingsService.showScrobRecommendationsForProfile(_profileId);

  bool get isAvailable =>
      _baseUrl.isNotEmpty &&
      _apiKey.isNotEmpty &&
      (_seerr?.isConfigured ?? false) &&
      SettingsService.instance.read(_togglePref) &&
      _capabilities.isSupported(_baseUrl, ScrobFeature.recommendations);

  int _fetchGeneration = 0;

  /// Same before/after-comparison reasoning as
  /// `TraktRecommendationsProvider._lastKnownAvailable` — a plain re-read
  /// of `isAvailable` inside `onDependenciesChanged` can't tell "just
  /// became available" from "was already available," since `SeerrProvider`
  /// has already mutated by the time it notifies. Tracked separately so a
  /// cold start with everything already configured still triggers the
  /// initial fetch.
  bool _lastKnownAvailable = false;

  void onDependenciesChanged(SeerrProvider seerr) {
    _seerr = seerr;
    _applyAvailability();
  }

  /// Call after the scrob base URL/API key/toggle changes — none of those
  /// live on a `ChangeNotifier` this provider depends on, so
  /// `onDependenciesChanged` alone won't fire for them.
  void onToggleChanged() => _applyAvailability();

  String? _lastDiagnostics;

  /// Why the Home row is or isn't available — yes/no only, never the URL or
  /// key. Logged when it changes, so a bug report says which condition is
  /// missing instead of "the row doesn't show".
  void _logAvailability() {
    final line =
        'profile=${_profileId ?? "none"} scrobUrlSet=${_baseUrl.isNotEmpty} scrobKeySet=${_apiKey.isNotEmpty} '
        'seerrConfigured=${_seerr?.isConfigured ?? false} toggleOn=${SettingsService.instance.read(_togglePref)} '
        '-> available=$isAvailable';
    if (line == _lastDiagnostics) return;
    _lastDiagnostics = line;
    appLogger.d('ScrobRecommendationsProvider: $line');
  }

  /// When the last fetch failed (scrob down or erroring), so a later
  /// dependency change can retry instead of leaving the row empty until the
  /// app restarts — at most once per [_retryAfter].
  DateTime? _failedAt;
  static const _retryAfter = Duration(minutes: 2);

  void _applyAvailability() {
    _logAvailability();
    final nowAvailable = isAvailable;
    final retryAfterFailure =
        nowAvailable &&
        _failedAt != null &&
        _movies.isEmpty &&
        _tv.isEmpty &&
        DateTime.now().difference(_failedAt!) > _retryAfter;
    if (nowAvailable && (!_lastKnownAvailable || retryAfterFailure)) {
      unawaited(refresh());
    } else if (!nowAvailable && (_movies.isNotEmpty || _tv.isNotEmpty)) {
      _movies = const [];
      _tv = const [];
      safeNotifyListeners();
    }
    _lastKnownAvailable = nowAvailable;
  }

  Future<void> refresh() async {
    if (!isAvailable) return;
    final seerr = _seerr;
    if (seerr == null) return;
    final client = ScrobClient(
      baseUrl: _baseUrl,
      apiKey: _apiKey,
      capabilities: _capabilities,
      httpClient: _debugHttpClient,
    );
    final generation = ++_fetchGeneration;
    _isLoading = true;
    safeNotifyListeners();
    try {
      final recommendations = await client.getRecommended();
      if (generation != _fetchGeneration) return;
      appLogger.d(
        'ScrobRecommendationsProvider: scrob returned ${recommendations.length} recommendations '
        '(${recommendations.where((r) => !r.isShow).length} movies, ${recommendations.where((r) => r.isShow).length} shows)',
      );
      // Movies and shows side by side, each a few lookups at a time (SP-06):
      // one Seerr call after another made this row seconds late.
      final resolved = await Future.wait([
        _resolve(seerr, recommendations.where((r) => !r.isShow), generation: generation),
        _resolve(seerr, recommendations.where((r) => r.isShow), generation: generation),
      ]);
      if (generation != _fetchGeneration) return;
      final [movies, tv] = resolved;
      _movies = movies;
      _tv = tv;
      _failedAt = null;
      appLogger.d(
        'ScrobRecommendationsProvider: ${movies.length} movies and ${tv.length} shows left to request '
        '(titles already in the library, or that Seerr could not look up, are dropped)',
      );
    } catch (e, st) {
      _failedAt = DateTime.now();
      appLogger.w('ScrobRecommendationsProvider: refresh failed', error: e, stackTrace: st);
    } finally {
      client.dispose();
      if (generation == _fetchGeneration) {
        _isLoading = false;
        safeNotifyListeners();
      }
    }
  }

  static const _lookupConcurrency = 4;

  Future<List<DiscoverMediaItem>> _resolve(
    SeerrProvider seerr,
    Iterable<ScrobRecommendation> recommendations, {
    required int generation,
  }) async {
    var owned = 0;
    var failed = 0;
    Future<DiscoverMediaItem?> requestable(ScrobRecommendation rec) async {
      try {
        final detail = rec.isShow ? await seerr.getTvDetail(rec.tmdbId) : await seerr.getMovieDetail(rec.tmdbId);
        // Same reasoning as TraktRecommendationsProvider: a title already
        // sitting on the server (watched or not) isn't worth recommending
        // again — only surface titles genuinely worth requesting.
        final isOwned =
            detail?.item.requestStatus == RequestStatus.available ||
            detail?.item.requestStatus == RequestStatus.partiallyAvailable;
        if (detail == null) {
          failed++;
        } else if (isOwned) {
          owned++;
        } else {
          return detail.item.copyWith(source: DiscoverSource.scrobRecommendation);
        }
      } catch (e) {
        failed++;
        appLogger.d('ScrobRecommendationsProvider: failed to resolve tmdb=${rec.tmdbId}', error: e);
      }
      return null;
    }

    // Order is kept, however the lookups finish.
    final items = await collectInBatches(
      recommendations.toList(),
      concurrency: _lookupConcurrency,
      lookup: requestable,
      limit: _maxItemsPerType,
      isCancelled: () => generation != _fetchGeneration,
    );
    appLogger.d('ScrobRecommendationsProvider: resolved ${items.length}, already owned $owned, lookup failed $failed');
    return items;
  }
}
