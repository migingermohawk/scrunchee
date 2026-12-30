import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/connection/connection.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_library.dart';
import 'package:scrunchee/services/jellyfin_client.dart';
import 'package:scrunchee/services/search/result_library_names.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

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

MediaLibrary _library(String id, MediaKind kind) =>
    MediaLibrary(id: id, backend: MediaBackend.jellyfin, title: 'Library $id', kind: kind, serverId: 'srv-1');

MediaItem _item(String id, MediaKind kind) =>
    MediaItem(id: id, backend: MediaBackend.jellyfin, kind: kind, title: id, serverId: 'srv-1');

http.Response _ids(Iterable<String> ids) => http.Response(
  jsonEncode({
    'Items': [
      for (final id in ids) {'Id': id},
    ],
  }),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  late List<Uri> requests;

  setUp(() => requests = []);

  Future<(bool, Map<String, String>)> run({
    required List<MediaItem> items,
    required List<MediaLibrary> libraries,
    required Future<http.Response> Function(String libraryId) answer,
    AbortController? abort,
  }) async {
    final client = JellyfinClient.forTesting(
      connection: _conn(),
      httpClient: MockClient((req) async {
        requests.add(req.url);
        return answer(req.url.queryParameters['ParentId']!);
      }),
    );
    addTearDown(client.close);
    final names = <String, String>{};
    final complete = await findResultLibraries(
      items: items,
      libraries: libraries,
      query: 'dune',
      limit: 100,
      clientFor: (_) => client,
      abort: abort ?? AbortController(),
      onNames: names.addAll,
    );
    return (complete, names);
  }

  final twoMovie = [_library('a', MediaKind.movie), _library('b', MediaKind.movie)];

  test('the same film in two libraries gets two names', () async {
    final (complete, names) = await run(
      items: [_item('dune-hd', MediaKind.movie), _item('dune-4k', MediaKind.movie)],
      libraries: twoMovie,
      answer: (library) async => _ids([library == 'a' ? 'dune-hd' : 'dune-4k']),
    );

    expect(complete, isTrue);
    expect(names, {'srv-1:dune-hd': 'Library a', 'srv-1:dune-4k': 'Library b'});
    for (final request in requests) {
      expect(request.queryParameters['SearchTerm'], 'dune');
      expect(request.queryParameters['Recursive'], 'true');
      expect(request.queryParameters['Limit'], '100');
      expect(request.queryParameters['IncludeItemTypes'], 'Movie');
      expect(request.queryParameters['EnableImages'], 'false');
      expect(request.queryParameters['EnableUserData'], 'false');
      expect(request.queryParameters.containsKey('Fields'), isFalse);
    }
  });

  test('a kind with one library asks nothing and names nothing', () async {
    final (_, names) = await run(
      items: [_item('film', MediaKind.movie), _item('show', MediaKind.show)],
      libraries: [_library('a', MediaKind.movie), _library('s', MediaKind.show), _library('t', MediaKind.show)],
      answer: (library) async => _ids(library == 's' ? ['show'] : []),
    );

    expect(names, {'srv-1:show': 'Library s'});
    expect(requests.map((r) => r.queryParameters['ParentId']), unorderedEquals(['s', 't']));
    expect(requests.map((r) => r.queryParameters['IncludeItemTypes']).toSet(), {'Series'});
  });

  test('episodes are asked for when the results have them', () async {
    await run(
      items: [_item('ep', MediaKind.episode)],
      libraries: [_library('s', MediaKind.show), _library('t', MediaKind.show)],
      answer: (_) async => _ids(['ep']),
    );
    expect(requests.map((r) => r.queryParameters['IncludeItemTypes']).toSet(), {'Series,Episode'});
  });

  test('never more than four requests at once', () async {
    var inFlight = 0;
    var peak = 0;
    await run(
      items: [_item('film', MediaKind.movie)],
      libraries: [for (var i = 0; i < 9; i++) _library('$i', MediaKind.movie)],
      answer: (_) async {
        inFlight++;
        if (inFlight > peak) peak = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        inFlight--;
        return _ids([]);
      },
    );
    expect(peak, 4);
    expect(requests, hasLength(9));
  });

  test('a library that fails only leaves its own titles unnamed', () async {
    final (complete, names) = await run(
      items: [_item('one', MediaKind.movie), _item('two', MediaKind.movie)],
      libraries: twoMovie,
      answer: (library) async => library == 'a' ? http.Response('no', 500) : _ids(['two']),
    );
    expect(complete, isFalse);
    expect(names, {'srv-1:two': 'Library b'});
  });

  test('aborting stops further requests and hands over nothing', () async {
    final abort = AbortController();
    final (complete, names) = await run(
      items: [_item('film', MediaKind.movie)],
      libraries: [for (var i = 0; i < 9; i++) _library('$i', MediaKind.movie)],
      abort: abort,
      answer: (_) async {
        abort.abort();
        return _ids(['film']);
      },
    );
    expect(complete, isFalse);
    expect(names, isEmpty);
    expect(requests.length, lessThanOrEqualTo(4));
  });

  test('Plex results name their library themselves', () async {
    final (_, names) = await run(
      items: [
        MediaItem(
          id: '1',
          backend: MediaBackend.plex,
          kind: MediaKind.movie,
          title: 'Film',
          libraryId: 'b',
          serverId: 'srv-1',
        ),
      ],
      libraries: twoMovie,
      answer: (_) async => _ids([]),
    );
    expect(names, {'srv-1:1': 'Library b'});
  });
}
