import '../../media/ids.dart';
import '../../media/media_item.dart';
import '../../media/media_server_client.dart';
import '../../providers/multi_server_provider.dart';
import '../../utils/app_logger.dart';

/// The library's own copy of a Discovery title, from the first online
/// server that can look titles up by TMDB id (Jellyfin). Null when not in
/// the library, no such server is online, or the lookup fails/times out.
/// Shared by `WatchStateService`, the Discovery long-press menu and
/// `DiscoverWatchedCache`.
Future<(MediaItem, MediaServerClient)?> findLibraryMatch(
  MultiServerProvider multiServer,
  int tmdbId, {
  required bool isShow,
  Duration timeout = const Duration(seconds: 5),
}) async {
  for (final serverId in multiServer.onlineServerIds) {
    final client = multiServer.getClientForServer(ServerId(serverId));
    if (client is! TmdbLookupClient) continue;
    try {
      final match = await (client as TmdbLookupClient).findByTmdbId(tmdbId, isShow: isShow).timeout(timeout);
      return match == null ? null : (match, client!);
    } catch (e) {
      appLogger.d('Library match lookup failed for tmdb:$tmdbId', error: e);
      return null;
    }
  }
  return null;
}

/// True when some online server can do [findLibraryMatch] lookups.
bool canFindLibraryMatches(MultiServerProvider? multiServer) =>
    multiServer != null &&
    multiServer.onlineServerIds.any(
      (serverId) => multiServer.getClientForServer(ServerId(serverId)) is TmdbLookupClient,
    );
