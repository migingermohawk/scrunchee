import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/services/tmdb_client.dart';

TmdbClient _client(Map<String, Object?> body, {int status = 200}) =>
    TmdbClient(apiKey: 'k', httpClient: MockClient((_) async => http.Response(jsonEncode(body), status)));

void main() {
  test('uses description when present', () async {
    final c = _client({'description': 'Superhero studio.', 'headquarters': 'Burbank', 'origin_country': 'US'});
    expect(await c.fetchCompanySummary(id: 9001, isNetwork: false), 'Superhero studio.');
  });

  test('falls back to headquarters + country', () async {
    final c = _client({'description': '', 'headquarters': 'London', 'origin_country': 'GB'});
    expect(await c.fetchCompanySummary(id: 9002, isNetwork: true), 'Based in London, GB.');
  });

  test('null when nothing usable, and on HTTP error', () async {
    expect(await _client({'description': ''}).fetchCompanySummary(id: 9003, isNetwork: false), isNull);
    expect(await _client({}, status: 500).fetchCompanySummary(id: 9004, isNetwork: false), isNull);
  });
}
