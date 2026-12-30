import '../../utils/external_ids.dart';

/// What a [TrackerContext] points at. Movies and episodes come from playback
/// and single-item marks; seasons and whole shows come from manual marks
/// (a library show/season, or a Discovery TV title, which is always a whole
/// show).
enum TrackerMediaKind { movie, episode, season, show }

/// Where a watch mark came from — a library item (Jellyfin/Plex) or a
/// Discovery catalog title. Each tracker's watch-state scope
/// (`WatchStateScope`) decides which of these it accepts.
enum WatchOrigin { library, discovery }

/// Immutable context passed from the coordinator / `WatchStateService` to
/// each tracker.
///
/// Carries the backend external IDs (tvdb/tmdb/imdb). For episodes, seasons
/// and shows [external] is the show-level id set.
class TrackerContext {
  final ExternalIds external;

  final TrackerMediaKind kind;
  final int? season;
  final int? episodeNumber;

  /// Server item id of the thing being marked. Used only for logging — not
  /// sent to any tracker. Null for Discovery titles.
  final String? ratingKey;

  /// Library globalKey the item belongs to, or null when the metadata didn't
  /// carry library info (always null for Discovery titles).
  final String? libraryGlobalKey;

  final WatchOrigin origin;

  const TrackerContext._({
    required this.external,
    required this.kind,
    required this.ratingKey,
    required this.libraryGlobalKey,
    this.origin = WatchOrigin.library,
    this.season,
    this.episodeNumber,
  });

  factory TrackerContext.movie({
    required ExternalIds external,
    required String? ratingKey,
    required String? libraryGlobalKey,
    WatchOrigin origin = WatchOrigin.library,
  }) {
    return TrackerContext._(
      external: external,
      kind: TrackerMediaKind.movie,
      ratingKey: ratingKey,
      libraryGlobalKey: libraryGlobalKey,
      origin: origin,
    );
  }

  factory TrackerContext.episode({
    required ExternalIds external,
    required String? ratingKey,
    required String? libraryGlobalKey,
    required int season,
    required int episodeNumber,
  }) {
    return TrackerContext._(
      external: external,
      kind: TrackerMediaKind.episode,
      ratingKey: ratingKey,
      libraryGlobalKey: libraryGlobalKey,
      season: season,
      episodeNumber: episodeNumber,
    );
  }

  factory TrackerContext.season({
    required ExternalIds external,
    required String? ratingKey,
    required String? libraryGlobalKey,
    required int season,
  }) {
    return TrackerContext._(
      external: external,
      kind: TrackerMediaKind.season,
      ratingKey: ratingKey,
      libraryGlobalKey: libraryGlobalKey,
      season: season,
    );
  }

  factory TrackerContext.show({
    required ExternalIds external,
    required String? ratingKey,
    required String? libraryGlobalKey,
    WatchOrigin origin = WatchOrigin.library,
  }) {
    return TrackerContext._(
      external: external,
      kind: TrackerMediaKind.show,
      ratingKey: ratingKey,
      libraryGlobalKey: libraryGlobalKey,
      origin: origin,
    );
  }

  /// A Discovery catalog title — only a TMDB id, always a movie or a whole
  /// show.
  factory TrackerContext.fromTmdb(int tmdbId, {required bool isShow}) {
    final external = ExternalIds(tmdb: tmdbId);
    return isShow
        ? TrackerContext.show(
            external: external,
            ratingKey: null,
            libraryGlobalKey: null,
            origin: WatchOrigin.discovery,
          )
        : TrackerContext.movie(
            external: external,
            ratingKey: null,
            libraryGlobalKey: null,
            origin: WatchOrigin.discovery,
          );
  }

  bool get isMovie => kind == TrackerMediaKind.movie;
  bool get isEpisode => kind == TrackerMediaKind.episode;
  bool get isSeason => kind == TrackerMediaKind.season;
  bool get isShow => kind == TrackerMediaKind.show;
}
