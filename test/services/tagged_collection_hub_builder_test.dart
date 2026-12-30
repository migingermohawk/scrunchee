import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/exceptions/media_server_exceptions.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/tagged_collection_filter.dart';
import 'package:scrunchee/services/tagged_collection_hub_builder.dart';

JellyfinConnection _conn() => JellyfinConnection(
  id: 'srv-1/user-1',
  baseUrl: 'https://jf.example.com',
  serverName: 'Home',
  serverMachineId: 'srv-1',
  userId: 'user-1',
  userName: 'user5',
  accessToken: 'tok-abc',
  deviceId: 'dev-xyz',
  createdAt: DateTime.fromMillisecondsSinceEpoch(0),
);

void main() {
  group('fetchTaggedCollectionHubs (BACKLOG-P7 tags source)', () {
    Future<({List<MediaHub> hubs, Uri request})> runFor(TaggedCollectionContext context) async {
      Uri? itemsRequest;
      final mock = MockClient((req) async {
        itemsRequest = req.url;
        return http.Response(
          jsonEncode({
            'TotalRecordCount': 1,
            'Items': [
              {'Id': 'item-1', 'Name': 'Some Movie', 'Type': 'Movie'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      final hubs = await fetchTaggedCollectionHubs(
        client,
        context: context,
        source: TaggedRowSource.tags,
        tagName: 'user5',
        limit: 19,
      );
      return (hubs: hubs, request: itemsRequest!);
    }

    test('home context: splits into separate movies and TV rows, each restricted by type', () async {
      final requests = <Uri>[];
      final mock = MockClient((req) async {
        requests.add(req.url);
        return http.Response(
          jsonEncode({
            'TotalRecordCount': 1,
            'Items': [
              {'Id': 'item-1', 'Name': 'Some Item', 'Type': 'Movie'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      final hubs = await fetchTaggedCollectionHubs(
        client,
        context: TaggedCollectionContext.home,
        source: TaggedRowSource.tags,
        tagName: 'user5',
        limit: 19,
      );

      expect(hubs, hasLength(2));
      expect(hubs[0].title, "User5's Movies");
      expect(hubs[0].id, '${taggedRowHubIdPrefix}user5.movies');
      expect(hubs[1].title, "User5's TV Shows");
      expect(hubs[1].id, '${taggedRowHubIdPrefix}user5.tv');

      expect(requests, hasLength(2));
      expect(requests[0].queryParameters['IncludeItemTypes'], 'Movie');
      expect(requests[1].queryParameters['IncludeItemTypes'], 'Series');
    });

    test('home context: only the kind with results produces a row', () async {
      final mock = MockClient((req) async {
        final wantsSeries = req.url.queryParameters['IncludeItemTypes'] == 'Series';
        return http.Response(
          jsonEncode({
            'TotalRecordCount': wantsSeries ? 0 : 1,
            'Items': wantsSeries
                ? []
                : [
                    {'Id': 'item-1', 'Name': 'Some Movie', 'Type': 'Movie'},
                  ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      final hubs = await fetchTaggedCollectionHubs(
        client,
        context: TaggedCollectionContext.home,
        source: TaggedRowSource.tags,
        tagName: 'user5',
        limit: 19,
      );
      expect(hubs, hasLength(1));
      expect(hubs.single.title, "User5's Movies");
    });

    test('movies-library context: title is "{Tag}\'s Movies", restricted to Movie', () async {
      final (:hubs, :request) = await runFor(TaggedCollectionContext.libraryMovies);
      expect(hubs.single.title, "User5's Movies");
      expect(request.queryParameters['IncludeItemTypes'], 'Movie');
    });

    test('tv-library context: title is "{Tag}\'s TV Shows", restricted to Series', () async {
      final (:hubs, :request) = await runFor(TaggedCollectionContext.libraryTv);
      expect(hubs.single.title, "User5's TV Shows");
      expect(request.queryParameters['IncludeItemTypes'], 'Series');
    });

    test('library context: libraryId is threaded through as ParentId', () async {
      Uri? itemsRequest;
      final mock = MockClient((req) async {
        itemsRequest = req.url;
        return http.Response(
          jsonEncode({
            'TotalRecordCount': 1,
            'Items': [
              {'Id': 'item-1', 'Name': 'Some Movie', 'Type': 'Movie'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      await fetchTaggedCollectionHubs(
        client,
        context: TaggedCollectionContext.libraryMovies,
        source: TaggedRowSource.tags,
        tagName: 'user5',
        limit: 19,
        libraryId: 'lib-movies-2',
      );
      expect(itemsRequest!.queryParameters['ParentId'], 'lib-movies-2');
    });

    test('home context: libraryId is ignored — no ParentId on either request', () async {
      final requests = <Uri>[];
      final mock = MockClient((req) async {
        requests.add(req.url);
        return http.Response(
          jsonEncode({
            'TotalRecordCount': 1,
            'Items': [
              {'Id': 'item-1', 'Name': 'Some Item', 'Type': 'Movie'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      await fetchTaggedCollectionHubs(
        client,
        context: TaggedCollectionContext.home,
        source: TaggedRowSource.tags,
        tagName: 'user5',
        limit: 19,
        libraryId: 'lib-movies-2',
      );
      for (final req in requests) {
        expect(req.queryParameters.containsKey('ParentId'), isFalse);
      }
    });

    test('empty tag name returns no hubs without making a request', () async {
      final mock = MockClient((req) async {
        fail('should not make a request for an empty tag');
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      final hubs = await fetchTaggedCollectionHubs(
        client,
        context: TaggedCollectionContext.home,
        source: TaggedRowSource.tags,
        tagName: '',
      );
      expect(hubs, isEmpty);
    });

    test('zero matching items returns no hubs (not an empty-shelf row)', () async {
      final mock = MockClient((req) async {
        return http.Response(
          jsonEncode({'TotalRecordCount': 0, 'Items': []}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
      addTearDown(client.close);
      final hubs = await fetchTaggedCollectionHubs(
        client,
        context: TaggedCollectionContext.home,
        source: TaggedRowSource.tags,
        tagName: 'nonexistent',
      );
      expect(hubs, isEmpty);
    });
  });

  for (final source in [TaggedRowSource.collections, TaggedRowSource.playlists]) {
    group('fetchTaggedCollectionHubs, ${source.name} source', () {
      final rowIds = [for (var i = 0; i < 9; i++) 'row-$i'];

      http.Response json(Object body) =>
          http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});

      /// Answers the list request with the nine tagged rows, and each row's
      /// page request through [page].
      Future<List<MediaHub>> fetch(Future<http.Response> Function(String rowId) page) {
        final mock = MockClient((req) async {
          if (req.url.queryParameters.containsKey('Recursive')) {
            return json({
              'Items': [
                for (final id in rowIds)
                  {
                    'Id': id,
                    'Name': 'Title of $id',
                    'Type': source == TaggedRowSource.playlists ? 'Playlist' : 'BoxSet',
                    'Tags': ['home'],
                  },
              ],
            });
          }
          final rowId = source == TaggedRowSource.playlists
              ? req.url.pathSegments[req.url.pathSegments.length - 2]
              : req.url.queryParameters['ParentId']!;
          return page(rowId);
        });
        final client = JellyfinClient.forTesting(connection: _conn(), httpClient: mock);
        addTearDown(client.close);
        return fetchTaggedCollectionHubs(
          client,
          context: TaggedCollectionContext.home,
          source: source,
          limit: 19,
          serverId: 'srv-1',
        );
      }

      http.Response oneItem(String rowId, {int total = 1}) => json({
        'TotalRecordCount': total,
        'Items': [
          {'Id': 'item-of-$rowId', 'Name': 'Some Movie', 'Type': 'Movie'},
        ],
      });

      test('loads rows together, never more than four at once', () async {
        var inFlight = 0;
        var peak = 0;
        final hubs = await fetch((rowId) async {
          inFlight++;
          if (inFlight > peak) peak = inFlight;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          inFlight--;
          return oneItem(rowId);
        });
        expect(peak, 4);
        expect(hubs, hasLength(9));
      });

      test('keeps the list order when later rows answer first', () async {
        final answered = <String>[];
        final hubs = await fetch((rowId) async {
          await Future<void>.delayed(Duration(milliseconds: 5 * (9 - rowIds.indexOf(rowId))));
          answered.add(rowId);
          return oneItem(rowId, total: 30);
        });
        expect(answered.first, isNot('row-0'));
        expect(hubs.map((h) => h.id), [for (final id in rowIds) '$taggedRowHubIdPrefix$id']);
        expect(hubs.map((h) => h.identifier), hubs.map((h) => h.id));
        expect(hubs.map((h) => h.title), [for (final id in rowIds) 'Title of $id']);
        expect(hubs.first.items.single.id, 'item-of-row-0');
        expect(hubs.first.size, 30);
        expect(hubs.first.more, isTrue);
        expect(hubs.first.serverId, 'srv-1');
      });

      test('drops rows with no items', () async {
        final hubs = await fetch(
          (rowId) async =>
              rowId == 'row-0' || rowId == 'row-5' ? json({'TotalRecordCount': 0, 'Items': []}) : oneItem(rowId),
        );
        expect(hubs.map((h) => h.id), [
          for (final i in [1, 2, 3, 4, 6, 7, 8]) '${taggedRowHubIdPrefix}row-$i',
        ]);
      });

      test('an error from one row fails the whole call', () async {
        final result = fetch((rowId) async => rowId == 'row-6' ? http.Response('nope', 500) : oneItem(rowId));
        await expectLater(result, throwsA(isA<MediaServerHttpException>()));
      });
    });
  }
}
