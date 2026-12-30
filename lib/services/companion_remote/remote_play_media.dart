import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../media/ids.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../media/media_server_client.dart';
import '../../models/companion_remote/play_media_request.dart';
import '../../providers/multi_server_provider.dart';
import '../../utils/app_logger.dart';
import '../../utils/video_player_navigation.dart';

/// What happened to a "play this here" request from another device
/// (Feature 57 / BACKLOG-J1).
enum PlayMediaOutcome {
  started,

  /// This device isn't connected to (or can't reach) the title's server.
  serverUnavailable,

  /// The server doesn't have the title, or this account can't see it.
  itemNotFound,

  /// Not a movie or an episode.
  notPlayable,
}

/// The decision logic, with the real client and player passed in so it can be
/// tested: fetch the title from its server, check it is playable, and play it
/// from the sender's position.
Future<PlayMediaOutcome> resolveAndPlayMedia({
  required MediaServerClient? client,
  required bool online,
  required PlayMediaRequest request,
  required Future<void> Function(MediaItem item) play,
}) async {
  if (client == null || !online) return PlayMediaOutcome.serverUnavailable;
  MediaItem? item;
  try {
    item = await client.fetchItem(request.itemId);
  } catch (e) {
    appLogger.w('Send to: fetching ${request.itemId} failed', error: e);
    return PlayMediaOutcome.itemNotFound;
  }
  if (item == null) return PlayMediaOutcome.itemNotFound;
  if (item.kind != MediaKind.movie && item.kind != MediaKind.episode) return PlayMediaOutcome.notPlayable;
  // Start where the sender is, not where this account last left off.
  await play(item.copyWith(viewOffsetMs: request.positionMs));
  return PlayMediaOutcome.started;
}

/// Plays [request] on this device. [replacePlayer] swaps an open player for
/// the new title instead of stacking a second one.
Future<PlayMediaOutcome> playMediaFromRemote(
  BuildContext context,
  PlayMediaRequest request, {
  bool replacePlayer = false,
}) {
  final manager = context.read<MultiServerProvider>().serverManager;
  final serverId = ServerId(request.serverId);
  return resolveAndPlayMedia(
    client: manager.getClient(serverId),
    online: manager.isClientOnline(serverId),
    request: request,
    play: (item) async {
      if (!context.mounted) return;
      await navigateToVideoPlayer(context, metadata: item, usePushReplacement: replacePlayer, resolveWatchState: false);
    },
  );
}
