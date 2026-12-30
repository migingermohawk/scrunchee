import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/services/trackers/tracker_id_resolver.dart';
import 'package:scrunchee/utils/external_ids.dart';

class _FakeMediaServerClient implements MediaServerClient {
  final Map<String, ExternalIds> externalIdsByItem;
  final List<String> externalIdCalls = [];

  _FakeMediaServerClient(this.externalIdsByItem);

  @override
  Future<ExternalIds> fetchExternalIds(String itemId) async {
    externalIdCalls.add(itemId);
    return externalIdsByItem[itemId] ?? const ExternalIds();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaItem _episode({int season = 2, int number = 6}) => MediaItem(
  id: 'episode-$season-$number',
  backend: MediaBackend.plex,
  kind: MediaKind.episode,
  title: 'Episode $number',
  grandparentId: 'show-1',
  parentIndex: season,
  index: number,
);

const _showIds = ExternalIds(tvdb: 81797, tmdb: 37854, imdb: 'tt0388629');

void main() {
  group('TrackerIdResolver', () {
    test('a movie resolves to its own external ids, fetched once', () async {
      final client = _FakeMediaServerClient({'movie-1': const ExternalIds(tmdb: 603, imdb: 'tt0133093')});
      final resolver = TrackerIdResolver(client);

      final first = await resolver.resolveForMovie('movie-1');
      final second = await resolver.resolveForMovie('movie-1');

      expect(first?.external.tmdb, 603);
      expect(second?.external.imdb, 'tt0133093');
      expect(client.externalIdCalls, ['movie-1']);
    });

    test('an item the server has no ids for resolves to null (and is remembered)', () async {
      final client = _FakeMediaServerClient({});
      final resolver = TrackerIdResolver(client);

      expect(await resolver.resolveForMovie('nothing'), isNull);
      expect(await resolver.resolveForMovie('nothing'), isNull);
      expect(client.externalIdCalls, ['nothing']);
    });

    test('an episode resolves to its show\'s ids, shared across the show\'s episodes', () async {
      final client = _FakeMediaServerClient({'show-1': _showIds});
      final resolver = TrackerIdResolver(client);

      final a = await resolver.resolveShowForEpisode(_episode(number: 6));
      final b = await resolver.resolveShowForEpisode(_episode(number: 7));

      expect(a?.external.tvdb, 81797);
      expect(b?.external.tmdb, 37854);
      expect(client.externalIdCalls, ['show-1']);
    });

    test('an episode with no show id resolves to null', () async {
      final resolver = TrackerIdResolver(_FakeMediaServerClient({}));
      final orphan = MediaItem(id: 'e', backend: MediaBackend.plex, kind: MediaKind.episode, title: 'E');
      expect(await resolver.resolveShowForEpisode(orphan), isNull);
    });

    test('a season rating resolves to the show\'s ids plus the season number', () async {
      final resolver = TrackerIdResolver(_FakeMediaServerClient({'show-1': _showIds}));
      final season = MediaItem(
        id: 'season-2',
        backend: MediaBackend.plex,
        kind: MediaKind.season,
        title: 'Season 2',
        parentId: 'show-1',
        index: 2,
      );

      final context = await resolver.resolveForRating(season);

      expect(context?.kind, MediaKind.season);
      expect(context?.season, 2);
      expect(context?.ids.external.tvdb, 81797);
    });

    test('an episode rating carries the season and episode numbers', () async {
      final resolver = TrackerIdResolver(_FakeMediaServerClient({'show-1': _showIds}));

      final context = await resolver.resolveForRating(_episode(season: 3, number: 9));

      expect(context?.kind, MediaKind.episode);
      expect(context?.season, 3);
      expect(context?.episodeNumber, 9);
    });

    test('ids handed over with prime are used without a fetch (SP-08)', () async {
      final client = _FakeMediaServerClient({'movie-1': const ExternalIds(tmdb: 1)});
      final resolver = TrackerIdResolver(client)..prime('movie-1', Future.value(const ExternalIds(tmdb: 603)));

      final ids = await resolver.resolveForMovie('movie-1');

      expect(ids?.external.tmdb, 603);
      expect(client.externalIdCalls, isEmpty);
    });

    test('clearing the cache fetches again', () async {
      final client = _FakeMediaServerClient({'movie-1': const ExternalIds(tmdb: 603)});
      final resolver = TrackerIdResolver(client);

      await resolver.resolveForMovie('movie-1');
      resolver.clearCache();
      await resolver.resolveForMovie('movie-1');

      expect(client.externalIdCalls, ['movie-1', 'movie-1']);
    });
  });
}
