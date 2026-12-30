import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/models/plex/plex_config.dart';
import 'package:scrunchee/services/plex_api_cache.dart';
import 'package:scrunchee/services/plex_client.dart';

// BACKLOG-M2: live-verified against a real Plex server (2026-08-31) that
// GET /library/sections/{id}/all and GET /hubs never include Label on any
// item, but GET /library/metadata/{id1},{id2},...} does, per item. These
// tests exercise PlexClient.fetchLabelsBatched, which wraps that batched
// endpoint so grid/hub-row poster badges can be enriched after the fact.
void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    PlexApiCache.initialize(db);
  });

  tearDown(() async {
    await db.close();
  });

  PlexClient makeClient(Future<http.Response> Function(http.Request request) handler) {
    return PlexClient.forTesting(
      config: PlexConfig(
        baseUrl: 'https://plex.example.com',
        token: 'token',
        clientIdentifier: 'client-id',
        product: 'Scrunchee',
        version: '1',
      ),
      serverId: ServerId('server-id'),
      httpClient: MockClient(handler),
    );
  }

  http.Response metadataResponse(List<Map<String, Object?>> items) => http.Response(
    jsonEncode({
      'MediaContainer': {'Metadata': items},
    }),
    200,
    headers: {'content-type': 'application/json'},
  );

  test('implements ListLabelEnrichmentClient', () {
    final client = makeClient((_) async => http.Response('', 500));
    addTearDown(client.close);
    expect(client, isA<ListLabelEnrichmentClient>());
  });

  test('two concurrent requests for different items are combined into one batched HTTP call', () async {
    final requestedPaths = <String>[];
    final client = makeClient((request) async {
      requestedPaths.add(request.url.path);
      return metadataResponse([
        {
          'ratingKey': '1',
          'title': 'A',
          'Label': [
            {'id': 1, 'tag': 'Stream'},
          ],
        },
        {'ratingKey': '2', 'title': 'B', 'Label': []},
      ]);
    });
    addTearDown(client.close);

    final future1 = client.fetchLabelsBatched('1');
    final future2 = client.fetchLabelsBatched('2');
    final results = await Future.wait([future1, future2]);

    expect(requestedPaths, hasLength(1), reason: 'both requests should collapse into one HTTP call');
    expect(requestedPaths.single, '/library/metadata/1,2');
    expect(results[0], ['Stream']);
    expect(results[1], isEmpty);
  });

  test('an item missing from the response resolves to an empty list, not an error', () async {
    final client = makeClient((request) async => metadataResponse([]));
    addTearDown(client.close);

    final labels = await client.fetchLabelsBatched('999');

    expect(labels, isEmpty);
  });

  test('multiple concurrent listeners for the same ratingKey both resolve', () async {
    final client = makeClient(
      (request) async => metadataResponse([
        {
          'ratingKey': '5',
          'title': 'A',
          'Label': [
            {'id': 1, 'tag': 'Stream'},
          ],
        },
      ]),
    );
    addTearDown(client.close);

    final results = await Future.wait([client.fetchLabelsBatched('5'), client.fetchLabelsBatched('5')]);

    expect(results[0], ['Stream']);
    expect(results[1], ['Stream']);
  });

  test('requests made after a batch has already flushed start a fresh batch', () async {
    var callCount = 0;
    final client = makeClient((request) async {
      callCount++;
      return metadataResponse([
        {'ratingKey': '1', 'title': 'A', 'Label': []},
      ]);
    });
    addTearDown(client.close);

    await client.fetchLabelsBatched('1');
    await client.fetchLabelsBatched('1');

    expect(
      callCount,
      2,
      reason: 'the second call happens after the first batch already flushed, so it needs its own request',
    );
  });

  test('an HTTP error fails every pending completer in that batch, not just one', () async {
    final client = makeClient((request) async => http.Response('server error', 500));
    addTearDown(client.close);

    final future1 = client.fetchLabelsBatched('1');
    final future2 = client.fetchLabelsBatched('2');

    await expectLater(future1, throwsA(anything));
    await expectLater(future2, throwsA(anything));
  });
}
