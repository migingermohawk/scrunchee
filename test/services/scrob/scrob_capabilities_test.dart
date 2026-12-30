import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/services/scrob/scrob_capabilities.dart';
import 'package:scrunchee/services/scrob/scrob_client.dart';

// A stock Scrob (upstream, without the Scrunchee fork) answers a missing route with
// `404 {"detail": "Not Found"}` and an endpoint that takes only a login token with
// `401 {"detail": "Not authenticated"}`. These bodies were recorded from a stock Scrob v2.34.2 and the
// fork, so the app can tell "this server does not have it" from a normal answer.
const _notFound = '{"detail":"Not Found"}';
const _notAuthenticated = '{"detail":"Not authenticated"}';
const _noRating = '{"detail":"Rating not found"}'; // the fork's own 404: nobody rated it
const _badKey = '{"detail":"Could not validate credentials"}'; // the fork, with a wrong API key

void main() {
  const url = 'http://scrob.example.com:7330';

  late String stored;
  late DateTime now;
  late ScrobCapabilities caps;

  setUp(() {
    stored = '';
    now = DateTime(2026, 10, 31, 12);
    caps = ScrobCapabilities(read: () => stored, write: (v) => stored = v, now: () => now);
  });

  group('what counts as "this server does not have it"', () {
    test('a missing route (404 Not Found) hides the features that read from it', () {
      for (final feature in [
        ScrobFeature.recommendations,
        ScrobFeature.watchedIds,
        ScrobFeature.watchers,
        ScrobFeature.friendRatings,
        ScrobFeature.followLists,
      ]) {
        caps.observe(url, feature, 404, _notFound);
        expect(caps.isSupported(url, feature), isFalse, reason: feature.name);
      }
    });

    test('405 also means the route is missing', () {
      caps.observe(url, ScrobFeature.watchers, 405, '{"detail":"Method Not Allowed"}');
      expect(caps.isSupported(url, ScrobFeature.watchers), isFalse);
    });

    test("the fork's own 404 (nobody rated it) is a real answer, not a missing feature", () {
      caps.observe(url, ScrobFeature.friendRatings, 404, _noRating);
      expect(caps.isSupported(url, ScrobFeature.friendRatings), isTrue);
    });

    test('"Not authenticated" to an API-key write means the server only takes a login token', () {
      caps.observe(url, ScrobFeature.commentWrite, 401, _notAuthenticated);
      expect(caps.isSupported(url, ScrobFeature.commentWrite), isFalse);
    });

    test('a wrong API key on the fork is a different problem and hides nothing', () {
      caps.observe(url, ScrobFeature.commentWrite, 401, _badKey);
      expect(caps.isSupported(url, ScrobFeature.commentWrite), isTrue);
    });

    test('an outage, a timeout or a server error says nothing either way', () {
      for (final code in [0, 429, 500, 502, 503]) {
        caps.observe(url, ScrobFeature.recommendations, code, 'oops');
      }
      caps.observe(url, ScrobFeature.recommendations, 404, 'not json at all');
      expect(caps.isSupported(url, ScrobFeature.recommendations), isTrue);
      expect(stored, isEmpty);
    });

    test('a 404 Not Found does not hide a write feature, and a 401 does not hide a read feature', () {
      caps.observe(url, ScrobFeature.commentWrite, 404, _notFound);
      caps.observe(url, ScrobFeature.recommendations, 401, _notAuthenticated);
      expect(caps.isSupported(url, ScrobFeature.commentWrite), isTrue);
      expect(caps.isSupported(url, ScrobFeature.recommendations), isTrue);
    });
  });

  group('remembering', () {
    test('a feature seen working again is offered again', () {
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      caps.observe(url, ScrobFeature.watchers, 200, '{"watchers":[]}');
      expect(caps.isSupported(url, ScrobFeature.watchers), isTrue);
      expect(stored, isEmpty);
    });

    test('it is per server: another address is another Scrob', () {
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      expect(caps.isSupported('http://other.example.com', ScrobFeature.watchers), isTrue);
    });

    test('the address is compared without case or a trailing slash', () {
      caps.observe('HTTP://Scrob.Example.com:7330/', ScrobFeature.watchers, 404, _notFound);
      expect(caps.isSupported(url, ScrobFeature.watchers), isFalse);
    });

    test('it is tried again after a day, so an upgraded Scrob is noticed', () {
      caps.observe(url, ScrobFeature.recommendations, 404, _notFound);
      now = now.add(const Duration(hours: 23));
      expect(caps.isSupported(url, ScrobFeature.recommendations), isFalse);
      now = now.add(const Duration(hours: 2));
      expect(caps.isSupported(url, ScrobFeature.recommendations), isTrue);
    });

    test('seeing it missing again does not push the recheck back', () {
      caps.observe(url, ScrobFeature.recommendations, 404, _notFound);
      now = now.add(const Duration(hours: 20));
      caps.observe(url, ScrobFeature.recommendations, 404, _notFound);
      now = now.add(const Duration(hours: 5));
      expect(caps.isSupported(url, ScrobFeature.recommendations), isTrue);
    });

    test('it is kept in the settings, so a restart still knows', () {
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      final afterRestart = ScrobCapabilities(read: () => stored, write: (_) {}, now: () => now);
      expect(afterRestart.isSupported(url, ScrobFeature.watchers), isFalse);
      expect(jsonDecode(stored), isA<Map>());
    });

    test('expired entries are dropped when it saves, so the setting does not grow', () {
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      now = now.add(const Duration(days: 3));
      caps.observe('http://other.example.com', ScrobFeature.recommendations, 404, _notFound);
      expect(stored, isNot(contains('scrob.example.com')));
    });

    test('damaged stored data is ignored', () {
      stored = '{not json';
      expect(caps.isSupported(url, ScrobFeature.watchers), isTrue);
      stored = '[1,2]';
      expect(caps.isSupported(url, ScrobFeature.watchers), isTrue);
    });

    test('missing() lists what is hidden, in a stable order', () {
      caps.observe(url, ScrobFeature.commentWrite, 401, _notAuthenticated);
      caps.observe(url, ScrobFeature.recommendations, 404, _notFound);
      expect(caps.missing(url), [ScrobFeature.recommendations, ScrobFeature.commentWrite]);
      expect(caps.missing('http://other.example.com'), isEmpty);
    });
  });

  group('forget ("Check again")', () {
    test('clears what was learned about that server only', () {
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      caps.observe('http://other.example.com', ScrobFeature.watchers, 404, _notFound);
      caps.forget(url);
      expect(caps.isSupported(url, ScrobFeature.watchers), isTrue);
      expect(caps.isSupported('http://other.example.com', ScrobFeature.watchers), isFalse);
    });
  });

  group('listeners', () {
    test('are told when something becomes hidden or is forgotten, not on every answer', () {
      var calls = 0;
      caps.addListener(() => calls++);
      caps.observe(url, ScrobFeature.watchers, 200, '{}'); // nothing to change
      caps.observe(url, ScrobFeature.watchers, 500, 'oops'); // says nothing
      expect(calls, 0);
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      expect(calls, 1);
      caps.observe(url, ScrobFeature.watchers, 404, _notFound); // already known
      expect(calls, 1);
      caps.forget(url);
      expect(calls, 2);
    });
  });

  group('ScrobClient reports what it sees (answers recorded from a stock Scrob)', () {
    ScrobClient clientAnswering(int status, String body) => ScrobClient(
      baseUrl: url,
      apiKey: 'key',
      capabilities: caps,
      httpClient: MockClient((_) async => http.Response(body, status)),
    );

    test('recommended: a stock Scrob has no such route', () async {
      final client = clientAnswering(404, _notFound);
      await expectLater(client.getRecommended(), throwsA(anything));
      expect(caps.isSupported(url, ScrobFeature.recommendations), isFalse);
      client.dispose();
    });

    test('watched ids and watchers: missing routes are noticed and still read as empty', () async {
      final client = clientAnswering(404, _notFound);
      expect((await client.getWatchedIds()).movies, isEmpty);
      expect(await client.getWatchers(tmdbId: 550, isShow: false), isEmpty);
      expect(caps.isSupported(url, ScrobFeature.watchedIds), isFalse);
      expect(caps.isSupported(url, ScrobFeature.watchers), isFalse);
      client.dispose();
    });

    test("a rating lookup: the fork's 'Rating not found' hides nothing, a stock 'Not Found' does", () async {
      final fork = clientAnswering(404, _noRating);
      expect(await fork.getUserRating(userId: 1, tmdbId: 550, mediaType: 'movie'), isNull);
      expect(caps.isSupported(url, ScrobFeature.friendRatings), isTrue);
      fork.dispose();

      final stock = clientAnswering(404, _notFound);
      expect(await stock.getUserRating(userId: 1, tmdbId: 550, mediaType: 'movie'), isNull);
      expect(caps.isSupported(url, ScrobFeature.friendRatings), isFalse);
      stock.dispose();
    });

    test('posting a comment needs the API key to be accepted', () async {
      final client = clientAnswering(401, _notAuthenticated);
      await expectLater(client.postComment(mediaType: 'movie', tmdbId: 550, content: 'x'), throwsA(anything));
      expect(caps.isSupported(url, ScrobFeature.commentWrite), isFalse);
      client.dispose();
    });

    test('a working answer from the fork clears a feature that had been hidden', () async {
      caps.observe(url, ScrobFeature.watchers, 404, _notFound);
      final client = clientAnswering(200, '{"watchers":[]}');
      await client.getWatchers(tmdbId: 550, isShow: false);
      expect(caps.isSupported(url, ScrobFeature.watchers), isTrue);
      client.dispose();
    });
  });
}
