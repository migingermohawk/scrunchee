import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../media/discover_media_item.dart';
import '../../media/episode_collection.dart';
import '../../media/ids.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../models/trackers/tracker_context.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/offline_mode_provider.dart';
import '../../providers/offline_watch_provider.dart';
import '../../utils/app_logger.dart';
import '../../utils/watch_state_notifier.dart';
import '../trackers/tracker.dart';
import '../trackers/tracker_coordinator.dart';
import '../trackers/tracker_exceptions.dart';
import '../trackers/tracker_registry.dart';
import '../trakt/trakt_tracker.dart';
import 'library_match_finder.dart';

enum WatchServiceStatus {
  /// Reached the service.
  done,

  /// Couldn't send now; queued for retry (offline library mark, Trakt queue).
  queued,

  /// Didn't apply (e.g. scrob can't unwatch a single episode).
  skipped,

  /// The service rejected it or the call errored.
  failed,

  /// Still running when the result was reported; it carries on in the
  /// background.
  pending,
}

/// One service's part of a mark: the library copy, or one tracker.
class WatchServiceOutcome {
  final String displayName;
  final WatchServiceStatus status;
  final bool isLibrary;
  final Object? error;

  const WatchServiceOutcome(this.displayName, this.status, {this.isLibrary = false, this.error});

  @override
  String toString() => '$displayName: ${status.name}';
}

class WatchStateResult {
  final List<WatchServiceOutcome> outcomes;

  const WatchStateResult(this.outcomes);

  static const empty = WatchStateResult([]);

  /// Nothing to send it to (no library copy, no tracker with watch state on).
  bool get isEmpty => outcomes.isEmpty;

  WatchServiceOutcome? get library => outcomes.where((o) => o.isLibrary).firstOrNull;
  bool get queuedOffline => library?.status == WatchServiceStatus.queued;
  bool get libraryChanged => library?.status == WatchServiceStatus.done || queuedOffline;
  Iterable<WatchServiceOutcome> get failures => outcomes.where((o) => o.status == WatchServiceStatus.failed);
  bool get allFailed => outcomes.isNotEmpty && outcomes.every((o) => o.status == WatchServiceStatus.failed);
}

/// Emitted after every manual mark, for listeners keyed by TMDB id
/// (`DiscoverWatchedCache`, the Trakt recommendations row).
class WatchMark {
  final int tmdbId;
  final bool isShow;
  final bool watched;

  /// Where the mark was made. Only Discovery marks are Discovery's own
  /// record (`DiscoverWatchedCache`'s marked-watched list, saved to the
  /// plugin); a library mark already lives on its server.
  final WatchOrigin origin;

  const WatchMark({required this.tmdbId, required this.isShow, required this.watched, required this.origin});
}

/// Where a non-manual library mark came from (see [WatchStateService.fanOutLibrary]).
enum AutomaticWatchOrigin {
  /// Playback crossed the watched threshold where no live scrobbler could
  /// follow it (external player, offline progress replay) — goes to trackers
  /// with Scrobble on.
  playback,

  /// A manual mark made offline, replayed once back online — goes to trackers
  /// whose watch-state scope covers library items.
  offlineReplay,
}

/// The one Mark as Watched/Unwatched path for the whole app (Feature 41 /
/// BACKLOG-AA26). Per mark:
/// 1. the library copy, through its server (Discovery titles look theirs up
///    by TMDB id);
/// 2. every tracker whose watch-state scope covers the mark's origin
///    (`Tracker.acceptsWatchMark`), with ids resolved once;
/// 3. a [WatchStateResult] naming each service's outcome, so one failure
///    doesn't hide or block the others.
class WatchStateService {
  WatchStateService({List<Tracker>? trackers, this.budget = const Duration(seconds: 8)}) : _trackersOverride = trackers;

  static WatchStateService instance = WatchStateService();

  final List<Tracker>? _trackersOverride;

  /// How long a mark waits for trackers before reporting; slower ones carry
  /// on in the background as [WatchServiceStatus.pending].
  final Duration budget;

  List<Tracker> get _trackers => _trackersOverride ?? TrackerRegistry.all;

  final StreamController<WatchMark> _marks = StreamController<WatchMark>.broadcast();
  Stream<WatchMark> get marks => _marks.stream;

  /// Whether a Discovery title has anywhere to be marked: a tracker whose
  /// watch-state scope covers Discovery, or a server that can find the
  /// library copy.
  bool hasDiscoverDestination(MultiServerProvider? multiServer) =>
      _trackers.any((t) => t.acceptsWatchMark(TrackerContext.fromTmdb(0, isShow: false))) ||
      canFindLibraryMatches(multiServer);

  // ---------------------------------------------------------------------
  // Manual marks
  // ---------------------------------------------------------------------

  /// A library item (movie, episode, season or show). [offline] overrides
  /// the [OfflineModeProvider] read for callers that already know.
  Future<WatchStateResult> markLibrary(
    BuildContext context,
    MediaItem item, {
    required bool watched,
    bool? offline,
  }) async {
    final isOffline = offline ?? context.read<OfflineModeProvider>().isOffline;
    final serverId = item.serverId;
    if (serverId == null) return WatchStateResult.empty;

    if (isOffline) {
      final offlineWatch = context.read<OfflineWatchProvider>();
      if (watched) {
        await offlineWatch.markAsWatched(serverId: ServerId(serverId), itemId: item.id);
      } else {
        await offlineWatch.markAsUnwatched(serverId: ServerId(serverId), itemId: item.id);
      }
      // Trackers run when the queue replays (fanOutLibrary offlineReplay).
      return WatchStateResult([
        WatchServiceOutcome(item.serverName ?? 'Library', WatchServiceStatus.queued, isLibrary: true),
      ]);
    }

    final client = context.read<MultiServerProvider>().getClientForServer(ServerId(serverId));
    if (client == null) return WatchStateResult.empty;

    final libraryOutcome = await _markServerCopy(client, item, watched: watched);
    // Don't let the trackers and the library disagree.
    if (libraryOutcome.status == WatchServiceStatus.failed) return WatchStateResult([libraryOutcome]);

    final trackerOutcomes = await _fanOutServerItem(item, client, watched: watched, origin: WatchOrigin.library);
    return WatchStateResult([libraryOutcome, ...trackerOutcomes]);
  }

  /// A Discovery catalog title. Marks the library copy too when there is
  /// one; a failure there doesn't stop the trackers.
  Future<WatchStateResult> markDiscover(BuildContext context, DiscoverMediaItem item, {required bool watched}) async {
    final multiServer = context.read<MultiServerProvider>();
    final isShow = item.mediaType == DiscoverMediaKind.tv;
    final ctx = TrackerContext.fromTmdb(item.tmdbId, isShow: isShow);

    final match = await findLibraryMatch(multiServer, item.tmdbId, isShow: isShow);
    final results = await Future.wait([
      if (match != null) _markServerCopy(match.$2, match.$1, watched: watched).then((o) => [o]),
      markTrackers(ctx, watched: watched),
    ]);
    _emit(ctx, watched);
    return WatchStateResult([for (final r in results) ...r]);
  }

  /// Every tracker whose watch-state scope accepts [ctx] (already-resolved
  /// ids), one outcome each.
  Future<List<WatchServiceOutcome>> markTrackers(TrackerContext ctx, {required bool watched}) =>
      _fanOut([ctx], watched: watched, accepts: (t, c) => t.acceptsWatchMark(c));

  // ---------------------------------------------------------------------
  // Non-manual library marks
  // ---------------------------------------------------------------------

  /// Trackers only — the server already has the state. Trakt is skipped: its
  /// `WatchStateNotifier` listener already saw these changes.
  Future<void> fanOutLibrary(
    MediaItem item,
    MediaServerClient client, {
    required bool watched,
    required AutomaticWatchOrigin origin,
  }) async {
    try {
      await _fanOutServerItem(
        item,
        client,
        watched: watched,
        origin: WatchOrigin.library,
        accepts: (t, ctx) =>
            !t.receivesLibraryWatchEvents &&
            switch (origin) {
              AutomaticWatchOrigin.playback =>
                t.canScrobble && t.shouldScrobbleForLibrary(ctx.libraryGlobalKey) && t.supports(ctx),
              AutomaticWatchOrigin.offlineReplay => t.acceptsWatchMark(ctx),
            },
        waitForAll: true,
      );
    } catch (e) {
      appLogger.d('Trackers: ${origin.name} fan-out failed for ${item.id}', error: e);
    }
  }

  // ---------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------

  Future<WatchServiceOutcome> _markServerCopy(MediaServerClient client, MediaItem item, {required bool watched}) async {
    final name = client.serverName ?? item.serverName ?? 'Library';
    try {
      if (watched) {
        await client.markWatched(item);
      } else {
        await client.markUnwatched(item);
      }
      WatchStateNotifier().notifyWatched(
        item: item,
        isNowWatched: watched,
        cacheServerId: client.cacheServerId,
        trackersDispatched: true,
      );
      return WatchServiceOutcome(name, WatchServiceStatus.done, isLibrary: true);
    } catch (e) {
      appLogger.w('Watch state: server mark failed for ${item.id}', error: e);
      return WatchServiceOutcome(name, WatchServiceStatus.failed, isLibrary: true, error: e);
    }
  }

  Future<List<WatchServiceOutcome>> _fanOutServerItem(
    MediaItem item,
    MediaServerClient client, {
    required bool watched,
    required WatchOrigin origin,
    bool Function(Tracker, TrackerContext)? accepts,
    bool waitForAll = false,
  }) async {
    final kind = item.kind;
    if (kind != MediaKind.movie && kind != MediaKind.episode && kind != MediaKind.season && kind != MediaKind.show) {
      return const [];
    }
    final acceptsFn = accepts ?? (Tracker t, TrackerContext c) => t.acceptsWatchMark(c);
    // Cheap pre-check before any id lookups: a placeholder context with the
    // item's origin/library tells us whether any tracker is on at all.
    if (!_trackers.any((t) => t.isConnected)) return const [];

    final coordinator = TrackerCoordinator.instance;
    final resolver = coordinator.newResolver(client);
    final ctx = await coordinator.buildContext(item, resolver);
    if (ctx == null) {
      appLogger.d('Trackers: no external IDs for ${item.id}');
      return const [];
    }

    final wholeTrackers = _trackers.where((t) => acceptsFn(t, ctx));
    final contexts = <TrackerContext>[ctx];
    var outcomes = <WatchServiceOutcome>[];

    if (ctx.isShow || ctx.isSeason) {
      // Trackers that need episode-by-episode marks get the expansion; the
      // rest take the whole show/season in one call.
      final perEpisode = wholeTrackers.where((t) => !t.prefersWholeShow).toList();
      final native = wholeTrackers.where((t) => t.prefersWholeShow).toList();
      outcomes = await _fanOut(
        contexts,
        watched: watched,
        accepts: (t, c) => native.contains(t),
        waitForAll: waitForAll,
      );
      if (perEpisode.isNotEmpty) {
        final episodes = <MediaItem>[];
        if (ctx.isShow) {
          await collectEpisodesForShow(client, item.id, unwatchedOnly: false, out: episodes, fallback: item);
        } else {
          await collectEpisodesForSeason(client, item.id, unwatchedOnly: false, out: episodes, fallback: item);
        }
        final episodeContexts = <TrackerContext>[];
        for (final episode in episodes) {
          final epCtx = await coordinator.buildContext(episode, resolver);
          if (epCtx != null) episodeContexts.add(epCtx);
        }
        outcomes = [
          ...outcomes,
          ...await _fanOut(
            episodeContexts,
            watched: watched,
            accepts: (t, c) => perEpisode.contains(t),
            waitForAll: waitForAll,
          ),
        ];
      }
    } else {
      outcomes = await _fanOut(contexts, watched: watched, accepts: acceptsFn, waitForAll: waitForAll);
    }

    _emit(ctx, watched);
    return outcomes;
  }

  /// Runs each accepting tracker over [contexts] (in order) and reports one
  /// outcome per tracker. Each tracker is isolated — its failure doesn't
  /// stop the others.
  Future<List<WatchServiceOutcome>> _fanOut(
    List<TrackerContext> contexts, {
    required bool watched,
    required bool Function(Tracker, TrackerContext) accepts,
    bool waitForAll = false,
  }) async {
    if (contexts.isEmpty) return const [];
    final trackers = _trackers.where((t) => contexts.any((c) => accepts(t, c))).toList();
    final futures = trackers.map((t) async {
      var status = WatchServiceStatus.done;
      Object? error;
      for (final ctx in contexts) {
        if (!accepts(t, ctx)) continue;
        try {
          if (watched) {
            await t.markWatched(ctx);
          } else {
            await t.markUnwatched(ctx);
          }
        } on TraktQueuedException {
          status = WatchServiceStatus.queued;
        } on TrackerOperationUnsupported catch (e) {
          if (status == WatchServiceStatus.done) status = WatchServiceStatus.skipped;
          appLogger.d('${t.name}: $e');
        } catch (e) {
          status = WatchServiceStatus.failed;
          error = e;
          appLogger.d('${t.name}: ${watched ? 'markWatched' : 'markUnwatched'} failed', error: e);
        }
      }
      return WatchServiceOutcome(t.displayName, status, error: error);
    }).toList();

    if (waitForAll) return Future.wait(futures);
    return Future.wait([
      for (var i = 0; i < futures.length; i++)
        futures[i].timeout(
          budget,
          onTimeout: () => WatchServiceOutcome(trackers[i].displayName, WatchServiceStatus.pending),
        ),
    ]);
  }

  void _emit(TrackerContext ctx, bool watched) {
    final tmdb = ctx.external.tmdb;
    if (tmdb == null || !(ctx.isMovie || ctx.isShow)) return;
    _marks.add(WatchMark(tmdbId: tmdb, isShow: ctx.isShow, watched: watched, origin: ctx.origin));
  }

  @visibleForTesting
  static void debugReset([WatchStateService? service]) => instance = service ?? WatchStateService();
}
