import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/seerr_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/utils/media_server_http_client.dart';

import '../test_helpers/prefs.dart';

/// UI-16: with owned titles hidden, Trending and Popular came out short. The
/// provider reads further pages until a row has its row length (10 by
/// default) after the same filters, up to page 6.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  /// Four titles a page: page p has ids p*10+1 … p*10+4.
  List<Map<String, Object?>> pageOf(int page) => [
    for (var i = 1; i <= 4; i++) {'id': page * 10 + i, 'title': 'Film ${page * 10 + i}'},
  ];

  ({SeerrProvider seerr, Map<String, int> lastPage}) provider({required Set<int> owned}) {
    final lastPage = <String, int>{};
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    seerr.libraryIndex = ({required isShow}) async => isShow ? <int>{} : owned;
    seerr.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient((req) async {
            final page = int.tryParse(req.url.queryParameters['page'] ?? '') ?? 1;
            final path = req.url.path;
            if (path == '/api/v1/discover/movies') {
              lastPage[path] = page > (lastPage[path] ?? 0) ? page : lastPage[path]!;
              return http.Response(
                jsonEncode({'results': pageOf(page)}),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(jsonEncode({'results': []}), 200, headers: {'content-type': 'application/json'});
          }),
        ),
      ),
    );
    addTearDown(seerr.dispose);
    return (seerr: seerr, lastPage: lastPage);
  }

  test('a row short after the filters reads more pages, up to page 6', () async {
    // Three of every four titles are owned: one a page is left.
    final p = provider(
      owned: {
        for (var page = 1; page <= 9; page++) ...[page * 10 + 1, page * 10 + 2, page * 10 + 3],
      },
    );
    await p.seerr.loadLibraryIndex();
    await p.seerr.refresh();

    expect(p.lastPage['/api/v1/discover/movies'], 6);
    expect(p.seerr.prepareForDiscovery(p.seerr.discoverMovies).map((i) => i.tmdbId), [14, 24, 34, 44, 54, 64]);
  });

  test('stops as soon as the row is full', () async {
    // One of every four owned: three a page, so page 4 fills a row of 10.
    final p = provider(owned: {for (var page = 1; page <= 9; page++) page * 10 + 1});
    await p.seerr.loadLibraryIndex();
    await p.seerr.refresh();

    expect(p.lastPage['/api/v1/discover/movies'], 4);
    expect(p.seerr.prepareForDiscovery(p.seerr.discoverMovies), hasLength(12));
  });

  test('titles the rows hide themselves (watched) count too', () async {
    final p = provider(owned: const {});
    // Every title but those ending in 4 is "watched".
    p.seerr.rowFilter = (items) => items.where((i) => i.tmdbId % 10 == 4).toList();
    await p.seerr.loadLibraryIndex();
    await p.seerr.refresh();

    expect(p.lastPage['/api/v1/discover/movies'], 6);
  });

  test('a full row reads nothing more than before', () async {
    final p = provider(owned: const {});
    await p.seerr.loadLibraryIndex();
    await p.seerr.refresh();

    // 4 a page: pages 1–3 give 12, already past the row length.
    expect(p.lastPage['/api/v1/discover/movies'], 3);
  });
}
