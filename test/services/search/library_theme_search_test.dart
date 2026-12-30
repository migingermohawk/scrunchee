import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/search/library_theme_search.dart';
import 'package:scrunchee/services/search/phrase_query.dart';

MediaItem _item(String id, MediaKind kind, {int? tmdb, List<String>? genres}) => MediaItem(
  id: id,
  backend: MediaBackend.jellyfin,
  kind: kind,
  title: id,
  genres: genres,
  serverId: 'server_1',
  raw: tmdb == null
      ? null
      : {
          'ProviderIds': {'Tmdb': '$tmdb'},
        },
);

class _FakeThemeClient implements MediaServerClient, LibraryThemeClient {
  List<MediaItem> tagged = [];
  List<MediaItem> boxSets = [];
  Map<String, List<MediaItem>> children = {};
  Map<int, MediaItem> byTmdb = {};
  final List<List<String>> tagQueries = [];

  @override
  ServerId get serverId => ServerId('server_1');
  @override
  String? get serverName => 'Server';
  @override
  MediaBackend get backend => MediaBackend.jellyfin;
  @override
  ServerCapabilities get capabilities => ServerCapabilities.plex;

  @override
  Future<List<MediaItem>> fetchItemsByTags(
    List<String> tags, {
    required bool movies,
    required bool shows,
    bool byRating = false,
    int limit = 100,
  }) async {
    tagQueries.add(tags);
    return tagged.where((i) => (movies && i.kind == MediaKind.movie) || (shows && i.kind == MediaKind.show)).toList();
  }

  @override
  Future<List<MediaItem>> fetchItemsByTmdbIds(List<int> tmdbIds, {required bool isShow}) async => [
    for (final id in tmdbIds) ?byTmdb[id],
  ];

  @override
  Future<List<MediaItem>> fetchAllTaggedBoxSets() async => boxSets;

  @override
  Future<List<MediaItem>> fetchChildren(String parentId) async => children[parentId] ?? const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeThemeClient client;
  late MultiServerProvider multiServer;

  setUp(() {
    client = _FakeThemeClient();
    final manager = MultiServerManager()..debugRegisterClientForTesting(client);
    multiServer = MultiServerProvider(manager, DataAggregationService(manager));
  });

  tearDown(() => multiServer.dispose());

  group('collectionMatchesTheme', () {
    test('whole words only, any case', () {
      expect(collectionMatchesTheme('Halloween Collection', 'halloween'), isTrue);
      expect(collectionMatchesTheme('Christmas Favourites', 'christmas'), isTrue);
      expect(collectionMatchesTheme('Kids: Time Travel', 'time travel'), isTrue);
      expect(collectionMatchesTheme('Halloweentown Collection', 'halloween'), isFalse);
      expect(collectionMatchesTheme('Summer Holidays', 'christmas'), isFalse);
    });
  });

  group('searchLibraryTheme', () {
    test('tagged titles of the asked-for kind, plus matching collections', () async {
      client.tagged = [_item('Hocus Pocus', MediaKind.movie), _item('Wednesday', MediaKind.show)];
      client.boxSets = [
        MediaItem(id: 'bs1', backend: MediaBackend.jellyfin, kind: MediaKind.collection, title: 'Halloween Favourites'),
        MediaItem(id: 'bs2', backend: MediaBackend.jellyfin, kind: MediaKind.collection, title: 'Christmas'),
      ];
      client.children = {
        'bs1': [_item('Beetlejuice', MediaKind.movie), _item('Goosebumps', MediaKind.show)],
        'bs2': [_item('Elf', MediaKind.movie)],
      };

      final result = await searchLibraryTheme(multiServer, PhraseQuery.parse('show me Halloween movies'));

      expect(client.tagQueries.single, ['halloween', 'Halloween']);
      expect(result.tagged.map((i) => i.title), ['Hocus Pocus']);
      expect(result.collections.single.collection.title, 'Halloween Favourites');
      expect(result.collections.single.items.map((i) => i.title), ['Beetlejuice']);
    });

    test('genres in the phrase narrow the tagged titles', () async {
      client.tagged = [
        _item('Die Hard', MediaKind.movie, genres: ['Action', 'Thriller']),
        _item('Elf', MediaKind.movie, genres: ['Comedy', 'Family']),
      ];
      final result = await searchLibraryTheme(multiServer, PhraseQuery.parse('action christmas movies'));
      expect(result.tagged.map((i) => i.title), ['Die Hard']);
    });

    test('a genre-only phrase is left to Seerr', () async {
      final result = await searchLibraryTheme(multiServer, PhraseQuery.parse('recommend an action movie'));
      expect(result.isEmpty, isTrue);
      expect(client.tagQueries, isEmpty);
    });
  });

  test('resolveLibraryCopies swaps Seerr titles for library copies, keeps the rest', () async {
    client.byTmdb = {1: _item('Coraline (library)', MediaKind.movie, tmdb: 1)};
    final coraline = DiscoverMediaItem(tmdbId: 1, mediaType: DiscoverMediaKind.movie, title: 'Coraline');
    final missing = DiscoverMediaItem(tmdbId: 2, mediaType: DiscoverMediaKind.movie, title: 'Not on server');

    final (copies, unresolved) = await resolveLibraryCopies(multiServer, [coraline, missing]);

    expect(copies.map((i) => i.title), ['Coraline (library)']);
    expect(unresolved, [missing]);
  });
}
