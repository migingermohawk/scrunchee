import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../media/discover_media_item.dart';
import '../media/ids.dart';
import '../media/media_item.dart';
import '../utils/watch_state_notifier.dart';
import 'storage_service.dart';
import 'watch_state/watch_state_service.dart';
import '../utils/provider_extensions.dart';

/// UI entry points for watch-state changes. Marks go through
/// [WatchStateService] (library copy + every tracker with watch state on);
/// snackbars and refresh callbacks stay with the caller
/// (`showWatchStateResult`). Client `markWatched`/`markUnwatched` are
/// transport-only — they must never be called directly from UI code.
class WatchActions {
  WatchActions._();

  /// Marks a library [item] watched/unwatched. [offline] overrides the
  /// offline-mode read for callers that already know (e.g. screens rendering
  /// downloaded content).
  static Future<WatchStateResult> setWatched(
    BuildContext context,
    MediaItem item, {
    required bool watched,
    bool? offline,
  }) => WatchStateService.instance.markLibrary(context, item, watched: watched, offline: offline);

  /// Marks a Discovery title watched/unwatched (its library copy, if any,
  /// plus every tracker whose watch-state scope covers Discovery).
  static Future<WatchStateResult> setDiscoverWatched(
    BuildContext context,
    DiscoverMediaItem item, {
    required bool watched,
  }) => WatchStateService.instance.markDiscover(context, item, watched: watched);

  /// Removes [item] from Continue Watching without touching watch state.
  /// Throws when no client is bound for the item's server (mirrors the
  /// pre-existing menu behaviour so callers surface an error snackbar).
  ///
  /// Also records [item] in the client-side hidden-continue-watching list
  /// (BACKLOG-E30 follow-up): for a Jellyfin episode, the server-side
  /// PlaybackPositionTicks reset (in `client.removeFromContinueWatching`)
  /// only drops it from Resume — Jellyfin's separate NextUp computation
  /// keeps suggesting the same episode regardless, since NextUp is driven
  /// by watch history, not playback position. `DataAggregationService`
  /// filters this list back out of the merged Continue Watching result.
  /// Harmless no-op for Plex, whose native removal doesn't have this gap.
  static Future<void> removeFromContinueWatching(BuildContext context, MediaItem item) async {
    final client = context.getMediaClientForServer(ServerId(item.serverId!));
    await client.removeFromContinueWatching(item);
    await context.read<StorageService>().addHiddenContinueWatchingKey(item.globalKey);
    WatchStateNotifier().notifyRemovedFromContinueWatching(item: item);
  }
}
