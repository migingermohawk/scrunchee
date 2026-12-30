import '../media/ids.dart';
import '../media/media_server_client.dart';
import '../providers/multi_server_provider.dart';

/// Whether any online media server has the title with this TMDB id (a movie or a show).
Future<bool> isInLibrary(MultiServerProvider servers, int tmdbId, {required bool isShow}) async {
  for (final id in servers.onlineServerIds) {
    final client = servers.getClientForServer(ServerId(id));
    if (client is! TmdbLookupClient) continue;
    try {
      if (await (client as TmdbLookupClient).findByTmdbId(tmdbId, isShow: isShow) != null) return true;
    } catch (_) {
      continue;
    }
  }
  return false;
}

/// Every TMDB id the online media servers have, for one kind (UI-04), from
/// the same once-per-session index [isInLibrary] reads. Throws a [StateError]
/// while no server that can answer is online, so the caller tries again
/// later instead of taking the library as empty.
Future<Set<int>> libraryTmdbIds(MultiServerProvider servers, {required bool isShow}) async {
  final ids = <int>{};
  var asked = false;
  for (final id in servers.onlineServerIds) {
    final client = servers.getClientForServer(ServerId(id));
    if (client is! TmdbLookupClient) continue;
    asked = true;
    ids.addAll(await (client as TmdbLookupClient).libraryTmdbIds(isShow: isShow));
  }
  if (!asked) throw StateError('no media server online that can list its library');
  return ids;
}
