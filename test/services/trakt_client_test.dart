import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/services/trackers/tracker_exceptions.dart';
import 'package:scrunchee/services/trackers/tracker_session.dart';
import 'package:scrunchee/services/trakt/trakt_client.dart';

int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

TrackerSession _session({
  String accessToken = 'access-old',
  String refreshToken = 'refresh-old',
  int? expiresAt,
  String? username = 'alice',
}) {
  final now = _now();
  return TrackerSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    expiresAt: expiresAt ?? now - 60,
    scope: 'public',
    createdAt: now - 3600,
    username: username,
  );
}

String _tokenBody({String accessToken = 'access-new', String refreshToken = 'refresh-new'}) {
  return json.encode({
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_in': 86400,
    'scope': 'public',
    'created_at': _now(),
  });
}

void main() {
  group('TraktClient refresh', () {
    test('publishes refreshed tokens before retrying the API request', () async {
      final updates = <TrackerSession>[];
      final requests = <http.Request>[];
      final client = TraktClient(
        _session(),
        onSessionInvalidated: () => fail('refresh should not invalidate the session'),
        onSessionUpdated: updates.add,
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/oauth/token') {
            expect(json.decode(request.body), containsPair('refresh_token', 'refresh-old'));
            return http.Response(_tokenBody(), 200);
          }
          if (request.url.path == '/users/settings') {
            expect(request.headers['Authorization'], 'Bearer access-new');
            return http.Response(
              json.encode({
                'user': {'username': 'alice'},
              }),
              200,
            );
          }
          fail('Unexpected request: ${request.method} ${request.url}');
        }),
      );

      await client.getUserSettings();

      expect(requests.map((r) => r.url.path), ['/oauth/token', '/users/settings']);
      expect(updates, hasLength(1));
      expect(updates.single.accessToken, 'access-new');
      expect(updates.single.refreshToken, 'refresh-new');
      expect(updates.single.username, 'alice');
      expect(client.session.accessToken, 'access-new');

      client.dispose();
    });

    test('uses a newer broadcast session when another client refreshed first', () async {
      final releaseRefreshResponse = Completer<void>();
      var invalidated = 0;
      late final TraktClient client;
      client = TraktClient(
        _session(),
        onSessionInvalidated: () => invalidated++,
        onSessionUpdated: (_) {},
        httpClient: MockClient((request) async {
          expect(request.url.path, '/oauth/token');
          expect(json.decode(request.body), containsPair('refresh_token', 'refresh-old'));
          await releaseRefreshResponse.future;
          return http.Response(json.encode({'error': 'invalid_grant'}), 400);
        }),
      );

      final refresh = client.refresh();
      client.updateSession(_session(accessToken: 'access-new', refreshToken: 'refresh-new', expiresAt: _now() + 86400));
      releaseRefreshResponse.complete();

      final session = await refresh;

      expect(session.accessToken, 'access-new');
      expect(session.refreshToken, 'refresh-new');
      expect(invalidated, 0);

      client.dispose();
    });

    test('coalesces simultaneous refreshes for the same refresh token across clients', () async {
      final releaseRefreshResponse = Completer<void>();
      final updates = <String>[];
      var refreshPosts = 0;
      Future<http.Response> handleRequest(http.Request request) async {
        expect(request.url.path, '/oauth/token');
        refreshPosts++;
        await releaseRefreshResponse.future;
        return http.Response(_tokenBody(), 200);
      }

      final first = TraktClient(
        _session(),
        onSessionInvalidated: () => fail('first client should not invalidate'),
        onSessionUpdated: (session) => updates.add('first:${session.refreshToken}'),
        httpClient: MockClient(handleRequest),
      );
      final second = TraktClient(
        _session(),
        onSessionInvalidated: () => fail('second client should not invalidate'),
        onSessionUpdated: (session) => updates.add('second:${session.refreshToken}'),
        httpClient: MockClient(handleRequest),
      );

      final firstRefresh = first.refresh();
      final secondRefresh = second.refresh();
      await Future<void>.delayed(Duration.zero);
      releaseRefreshResponse.complete();

      final sessions = await Future.wait([firstRefresh, secondRefresh]);

      expect(refreshPosts, 1);
      expect(sessions.map((s) => s.refreshToken), ['refresh-new', 'refresh-new']);
      expect(updates, ['first:refresh-new', 'second:refresh-new']);

      first.dispose();
      second.dispose();
    });

    test('keeps the session connected after retryable refresh failures', () async {
      var invalidated = 0;
      final client = TraktClient(
        _session(),
        onSessionInvalidated: () => invalidated++,
        onSessionUpdated: (_) {},
        httpClient: MockClient((request) async => http.Response('temporary outage', 500)),
      );

      await expectLater(client.refresh(), throwsA(isA<TrackerAuthException>()));

      expect(invalidated, 0);
      expect(client.session.refreshToken, 'refresh-old');

      client.dispose();
    });

    test('invalidates the session after permanent refresh failures', () async {
      var invalidated = 0;
      final client = TraktClient(
        _session(),
        onSessionInvalidated: () => invalidated++,
        onSessionUpdated: (_) => fail('failed refresh should not publish a session'),
        httpClient: MockClient((request) async => http.Response(json.encode({'error': 'invalid_grant'}), 400)),
      );

      await expectLater(client.refresh(), throwsA(isA<TrackerAuthException>()));

      expect(invalidated, 1);
      expect(client.session.refreshToken, 'refresh-old');

      client.dispose();
    });

    test('coalesced waiters invalidate after permanent refresh failures', () async {
      final releaseRefreshResponse = Completer<void>();
      var ownerInvalidated = 0;
      var waiterInvalidated = 0;
      var refreshPosts = 0;

      Future<http.Response> handleRequest(http.Request request) async {
        expect(request.url.path, '/oauth/token');
        refreshPosts++;
        await releaseRefreshResponse.future;
        return http.Response(json.encode({'error': 'invalid_grant'}), 400);
      }

      final owner = TraktClient(
        _session(),
        onSessionInvalidated: () => ownerInvalidated++,
        onSessionUpdated: (_) => fail('failed refresh should not publish owner session'),
        httpClient: MockClient(handleRequest),
      );
      final waiter = TraktClient(
        _session(),
        onSessionInvalidated: () => waiterInvalidated++,
        onSessionUpdated: (_) => fail('failed refresh should not publish waiter session'),
        httpClient: MockClient(handleRequest),
      );

      final ownerRefresh = owner.refresh();
      final waiterRefresh = waiter.refresh();
      final ownerExpectation = expectLater(ownerRefresh, throwsA(isA<TrackerAuthException>()));
      final waiterExpectation = expectLater(waiterRefresh, throwsA(isA<TrackerAuthException>()));
      await Future<void>.delayed(Duration.zero);
      releaseRefreshResponse.complete();

      await ownerExpectation;
      await waiterExpectation;

      expect(refreshPosts, 1);
      expect(ownerInvalidated, 1);
      expect(waiterInvalidated, 1);

      owner.dispose();
      waiter.dispose();
    });
  });

  group('TraktClient cache-control (BACKLOG-U4 follow-up)', () {
    test('every request sends Cache-Control: no-store, overriding Trakt\'s own 8-hour cache header', () async {
      // Found live 2026-09-02: Trakt's real GET responses carry
      // `Cache-Control: max-age=28800, public` -- Android's platform HTTP
      // client (Cronet) honored that and served a stale cached comments
      // list minutes after a real, confirmed DELETE against one of the
      // comments in it. This header forces every request to bypass any
      // client-side HTTP cache regardless of what the server says.
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.headers['Cache-Control'], 'no-store');
          return http.Response(
            json.encode({
              'user': {'username': 'alice'},
            }),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      await client.getUserSettings();
    });
  });

  group('TraktClient recommendations (BACKLOG-U1)', () {
    test('getMovieRecommendations parses items and drops ones with no tmdb id', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/recommendations/movies');
          expect(request.method, 'GET');
          return http.Response(
            json.encode([
              {
                'title': 'Movie With TMDB',
                'year': 2020,
                'ids': {'trakt': 1, 'slug': 'movie-with-tmdb', 'imdb': 'tt1', 'tmdb': 100},
              },
              {
                'title': 'Movie Without TMDB',
                'year': 2021,
                'ids': {'trakt': 2, 'slug': 'movie-without-tmdb'},
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieRecommendations();

      expect(result, hasLength(1));
      expect(result.single.title, 'Movie With TMDB');
      expect(result.single.ids.tmdb, 100);
    });

    test('getShowRecommendations hits the shows endpoint', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/recommendations/shows');
          return http.Response(
            json.encode([
              {
                'title': 'Show With TMDB',
                'year': 2019,
                'ids': {'trakt': 3, 'slug': 'show-with-tmdb', 'tmdb': 200},
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getShowRecommendations();

      expect(result, hasLength(1));
      expect(result.single.ids.tmdb, 200);
    });

    test('returns an empty list on a non-list response body', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode({}), 200)),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieRecommendations();

      expect(result, isEmpty);
    });
  });

  group('TraktClient comments (BACKLOG-U2)', () {
    Map<String, dynamic> commentJson({int id = 1, int parentId = 0, int? userRating, bool spoiler = false}) => {
      'id': id,
      'parent_id': parentId,
      'created_at': '2026-01-01T00:00:00.000Z',
      'comment': 'Great movie!',
      'spoiler': spoiler,
      'review': false,
      'replies': 2,
      'likes': 5,
      'language': 'en',
      'user_rating': userRating,
      'user': {
        'username': 'alice',
        'name': 'Alice',
        'ids': {'trakt': 42, 'slug': 'alice'},
      },
    };

    test('getMovieComments hits the movie comments endpoint with the given sort', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/movies/100/comments/likes');
          expect(request.url.queryParameters['extended'], 'images');
          return http.Response(json.encode([commentJson(userRating: 8)]), 200);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('100', sort: 'likes');

      expect(result.comments, hasLength(1));
      expect(result.comments.single.userRating, 8);
      expect(result.comments.single.user.username, 'alice');
      expect(result.comments.single.user.ids.trakt, 42);
    });

    test('getMovieComments defaults to newest-first', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/movies/100/comments/newest');
          return http.Response(json.encode([commentJson()]), 200);
        }),
      );
      addTearDown(client.dispose);

      await client.getMovieComments('100');
    });

    test('getMovieComments defaults to page 1, limit 20, and passes through explicit page/limit', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.queryParameters['page'], '1');
          expect(request.url.queryParameters['limit'], '20');
          return http.Response(json.encode([commentJson()]), 200);
        }),
      );
      addTearDown(client.dispose);
      await client.getMovieComments('100');

      final client2 = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.queryParameters['page'], '3');
          expect(request.url.queryParameters['limit'], '10');
          return http.Response(json.encode([commentJson()]), 200);
        }),
      );
      addTearDown(client2.dispose);
      await client2.getMovieComments('100', page: 3, limit: 10);
    });

    test('getShowComments hits the show comments endpoint with the given sort', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/shows/200/comments/newest');
          return http.Response(json.encode([commentJson()]), 200);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getShowComments('200', sort: 'newest');

      expect(result.comments, hasLength(1));
    });

    test('getCommentReplies hits the replies endpoint', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/comments/9/replies');
          return http.Response(json.encode([commentJson(id: 10, parentId: 9)]), 200);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getCommentReplies(9);

      expect(result, hasLength(1));
      expect(result.single.isReply, isTrue);
    });

    test("parses a real comment whose commenter's ids has no trakt field (Se7en, found live 2026-09-02)", () async {
      // Real payload from GET /movies/tt0114369/comments/likes — Trakt's
      // own schema documents user.ids.trakt as always-present, but this
      // commenter's ids object only has `slug`. Previously crashed
      // TraktComment.fromJson and silently emptied the whole list.
      final realComment = {
        'id': 145635,
        'comment':
            'I remember seeing this when it first came out, it was unique, it was groundbreaking, it was well '
            'directed and well acted.',
        'spoiler': false,
        'review': false,
        'parent_id': 0,
        'created_at': '2017-10-17T17:59:40.000Z',
        'updated_at': '2017-10-17T17:59:40.000Z',
        'replies': 0,
        'likes': 44,
        'user_rating': 7,
        'language': 'en',
        'user_stats': {'rating': 7, 'play_count': 1, 'completed_count': 1},
        'user': {
          'username': 'getsmartt',
          'private': false,
          'deleted': false,
          'name': 'GetSmartt',
          'vip': true,
          'vip_ep': false,
          'director': false,
          'ids': {'slug': 'getsmartt'},
          'images': {
            'avatar': {'full': 'https://example.com/avatar.png'},
          },
        },
      };
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode([realComment]), 200)),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('tt0114369');

      expect(result.comments, hasLength(1));
      expect(result.comments.single.user.ids.trakt, isNull);
      expect(result.comments.single.user.username, 'getsmartt');
    });

    test('skips one malformed comment instead of dropping the whole list', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          return http.Response(
            json.encode([
              {'this is': 'not a valid comment'},
              commentJson(id: 2),
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('100');

      expect(result.comments, hasLength(1));
      expect(result.comments.single.id, 2);
    });

    test('returns an empty page on a non-list comments response body', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode({}), 200)),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('100');

      expect(result.comments, isEmpty);
      expect(result.hasMore, isFalse);
    });

    test('hasMore comes from X-Pagination-Page-Count, not the item count of the page', () async {
      // Real device bug (2026-09-02, "not all comments loading"): Trakt
      // returns fewer items than the requested `limit` even on non-final
      // pages, so a length-based hasMore heuristic gave up too early.
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          return http.Response(
            json.encode(List.generate(3, (i) => commentJson(id: i))),
            200,
            headers: {'x-pagination-page': '1', 'x-pagination-page-count': '7'},
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('100', limit: 20);

      expect(result.comments, hasLength(3));
      expect(result.hasMore, isTrue);
    });

    test('hasMore is false on the last page per X-Pagination-Page-Count', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          return http.Response(
            json.encode([commentJson()]),
            200,
            headers: {'x-pagination-page': '7', 'x-pagination-page-count': '7'},
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('100', page: 7, limit: 20);

      expect(result.hasMore, isFalse);
    });

    test('hasMore falls back to a length-based guess when pagination headers are missing', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode([commentJson()]), 200)),
      );
      addTearDown(client.dispose);

      final result = await client.getMovieComments('100');

      expect(result.hasMore, isTrue);
    });

    test('getFriendAndFollowingTraktIds unions friends and following, deduped', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/users/me/friends') {
            return http.Response(
              json.encode([
                {
                  'user': {
                    'username': 'bob',
                    'ids': {'trakt': 1},
                  },
                },
              ]),
              200,
            );
          }
          if (request.url.path == '/users/me/following') {
            return http.Response(
              json.encode([
                {
                  'user': {
                    'username': 'bob',
                    'ids': {'trakt': 1},
                  },
                },
                {
                  'user': {
                    'username': 'carol',
                    'ids': {'trakt': 2},
                  },
                },
              ]),
              200,
            );
          }
          return http.Response('not found', 404);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getFriendAndFollowingTraktIds();

      expect(result, {1, 2});
    });

    test('getFriendAndFollowingTraktIds returns an empty set when both calls fail', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response('nope', 403)),
      );
      addTearDown(client.dispose);

      final result = await client.getFriendAndFollowingTraktIds();

      expect(result, isEmpty);
    });
  });

  group('TraktClient.resolveTraktPathId (BACKLOG-U2 follow-up)', () {
    test('returns trakt/slug/imdb directly, with no HTTP call at all', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => fail('should not make any request')),
      );
      addTearDown(client.dispose);

      expect(await client.resolveTraktPathId(const TraktIds(trakt: 42), isShow: false), '42');
      expect(await client.resolveTraktPathId(const TraktIds(slug: 'se7en-1995'), isShow: false), 'se7en-1995');
      expect(await client.resolveTraktPathId(const TraktIds(imdb: 'tt0114369'), isShow: false), 'tt0114369');
    });

    test('resolves a tmdb-only movie id via /search/tmdb (Trakt does not accept a bare tmdb id directly)', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/search/tmdb/1480574');
          expect(request.url.queryParameters['type'], 'movie');
          return http.Response(
            json.encode([
              {
                'type': 'movie',
                'movie': {
                  'title': 'Just Play Dead',
                  'ids': {'trakt': 1213316, 'tmdb': 1480574, 'imdb': 'tt36948232', 'slug': 'just-play-dead-2026'},
                },
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.resolveTraktPathId(const TraktIds(tmdb: 1480574), isShow: false);

      expect(result, '1213316');
    });

    test('resolves a tvdb-only show id via /search/tvdb', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/search/tvdb/121361');
          expect(request.url.queryParameters['type'], 'show');
          return http.Response(
            json.encode([
              {
                'type': 'show',
                'show': {
                  'title': 'Game of Thrones',
                  'ids': {'trakt': 1390, 'tvdb': 121361},
                },
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.resolveTraktPathId(const TraktIds(tvdb: 121361), isShow: true);

      expect(result, '1390');
    });

    test('returns null when nothing resolves', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode([]), 200)),
      );
      addTearDown(client.dispose);

      expect(await client.resolveTraktPathId(const TraktIds(tmdb: 999), isShow: false), isNull);
      expect(await client.resolveTraktPathId(const TraktIds(), isShow: false), isNull);
    });
  });

  group('TraktClient like/unlike (BACKLOG-U2 follow-up)', () {
    test('likeComment posts to /comments/:id/like', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/comments/145635/like');
          return http.Response('', 204);
        }),
      );
      addTearDown(client.dispose);

      await client.likeComment(145635);
    });

    test('unlikeComment sends DELETE to /comments/:id/like', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.method, 'DELETE');
          expect(request.url.path, '/comments/145635/like');
          return http.Response('', 204);
        }),
      );
      addTearDown(client.dispose);

      await client.unlikeComment(145635);
    });
  });

  group('TraktClient.resolveTraktId (BACKLOG-U4)', () {
    test('returns ids.trakt directly when present, with no HTTP call', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => fail('should not make any request')),
      );
      addTearDown(client.dispose);

      final result = await client.resolveTraktId(const TraktIds(trakt: 42), isShow: false);

      expect(result, 42);
    });

    test('resolves a tmdb-only id via /search/tmdb', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/search/tmdb/1480574');
          return http.Response(
            json.encode([
              {
                'type': 'movie',
                'movie': {
                  'title': 'Just Play Dead',
                  'ids': {'trakt': 1213316, 'tmdb': 1480574},
                },
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.resolveTraktId(const TraktIds(tmdb: 1480574), isShow: false);

      expect(result, 1213316);
    });

    test('resolves an imdb-only id via /search/imdb (unlike resolveTraktPathId, which uses it directly)', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/search/imdb/tt0114369');
          return http.Response(
            json.encode([
              {
                'type': 'movie',
                'movie': {
                  'title': 'Se7en',
                  'ids': {'trakt': 650, 'imdb': 'tt0114369'},
                },
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.resolveTraktId(const TraktIds(imdb: 'tt0114369'), isShow: false);

      expect(result, 650);
    });

    test('returns null when nothing resolves', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode([]), 200)),
      );
      addTearDown(client.dispose);

      expect(await client.resolveTraktId(const TraktIds(tmdb: 999), isShow: false), isNull);
      expect(await client.resolveTraktId(const TraktIds(), isShow: false), isNull);
    });
  });

  group('TraktClient comment posting/deleting (BACKLOG-U4)', () {
    test('postComment sends the movie ids/comment/spoiler body and parses the created comment', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/comments');
          final body = json.decode(request.body) as Map<String, dynamic>;
          expect(body['comment'], 'Great movie!');
          expect(body['spoiler'], isFalse);
          expect(body['movie'], {
            'ids': {'trakt': 650},
          });
          return http.Response(
            json.encode({
              'id': 1,
              'parent_id': 0,
              'created_at': '2026-01-01T00:00:00.000Z',
              'comment': 'Great movie!',
              'spoiler': false,
              'review': false,
              'replies': 0,
              'likes': 0,
              'language': 'en',
              'user': {
                'username': 'alice',
                'ids': {'trakt': 1},
              },
            }),
            201,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.postComment(traktId: 650, isShow: false, comment: 'Great movie!', spoiler: false);

      expect(result.comment, 'Great movie!');
    });

    test('postComment uses "show" instead of "movie" when isShow', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          final body = json.decode(request.body) as Map<String, dynamic>;
          expect(body.containsKey('show'), isTrue);
          expect(body.containsKey('movie'), isFalse);
          return http.Response(
            json.encode({
              'id': 2,
              'parent_id': 0,
              'created_at': '2026-01-01T00:00:00.000Z',
              'comment': 'Great show!',
              'spoiler': false,
              'review': false,
              'replies': 0,
              'likes': 0,
              'user': {
                'username': 'alice',
                'ids': {'trakt': 1},
              },
            }),
            201,
          );
        }),
      );
      addTearDown(client.dispose);

      await client.postComment(traktId: 1390, isShow: true, comment: 'Great show!', spoiler: false);
    });

    test('deleteComment sends DELETE to /comments/:id', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.method, 'DELETE');
          expect(request.url.path, '/comments/145635');
          return http.Response('', 204);
        }),
      );
      addTearDown(client.dispose);

      await client.deleteComment(145635);
    });
  });

  group('TraktClient own rating (BACKLOG-U4)', () {
    test('getOwnRating matches an entry in the full ratings list by id', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/sync/ratings/movies');
          return http.Response(
            json.encode([
              {
                'rating': 8,
                'movie': {
                  'ids': {'trakt': 650, 'imdb': 'tt0114369'},
                },
              },
              {
                'rating': 5,
                'movie': {
                  'ids': {'trakt': 999, 'imdb': 'tt9999999'},
                },
              },
            ]),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getOwnRating(const TraktIds(imdb: 'tt0114369'), isShow: false);

      expect(result, 8);
    });

    test('getOwnRating returns null when no entry matches', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async => http.Response(json.encode([]), 200)),
      );
      addTearDown(client.dispose);

      final result = await client.getOwnRating(const TraktIds(imdb: 'tt0114369'), isShow: false);

      expect(result, isNull);
    });

    test('setOwnRating posts the rating to /sync/ratings', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/sync/ratings');
          final body = json.decode(request.body) as Map<String, dynamic>;
          expect(body['movies'], [
            {
              'ids': {'tmdb': 807},
              'rating': 9,
            },
          ]);
          return http.Response('', 201);
        }),
      );
      addTearDown(client.dispose);

      await client.setOwnRating(const TraktIds(tmdb: 807), isShow: false, rating: 9);
    });
  });

  group('TraktClient friends activity (BACKLOG-U3)', () {
    Map<String, dynamic> friendEntryJson(int traktId, String username, {bool includeAvatar = true}) => {
      'friends_at': '2026-01-01T00:00:00.000Z',
      'user': {
        'username': username,
        'name': username,
        'ids': {'trakt': traktId, 'slug': username},
        if (includeAvatar)
          'images': {
            'avatar': {'full': 'https://example.com/$username.png'},
          },
      },
    };

    test('getFriendsAndFollowingProfiles dedupes a mutual friend across both lists', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/users/me/friends') {
            return http.Response(json.encode([friendEntryJson(1, 'alice'), friendEntryJson(2, 'bob')]), 200);
          }
          if (request.url.path == '/users/me/following') {
            return http.Response(json.encode([friendEntryJson(2, 'bob'), friendEntryJson(3, 'carol')]), 200);
          }
          return http.Response('', 404);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getFriendsAndFollowingProfiles();

      expect(result.map((u) => u.ids.trakt).toSet(), {1, 2, 3});
    });

    test('getFriendsAndFollowingProfiles skips a profile with no trakt id', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/users/me/friends') {
            return http.Response(
              json.encode([
                {
                  'friends_at': '2026-01-01T00:00:00.000Z',
                  'user': {
                    'username': 'noId',
                    'ids': {'slug': 'noid'},
                  },
                },
              ]),
              200,
            );
          }
          return http.Response(json.encode([]), 200);
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getFriendsAndFollowingProfiles();

      expect(result, isEmpty);
    });

    test('getWatchedMoviesMinimal picks the most recent watched_at per movie', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/users/42/watched/movies');
          expect(request.url.queryParameters['extended'], 'min');
          return http.Response(
            json.encode({
              '100': ['2025-01-01T00:00:00.000Z', '2026-03-01T00:00:00.000Z'],
              '200': ['2024-06-15T00:00:00.000Z'],
            }),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getWatchedMoviesMinimal('42');

      expect(result[100], DateTime.parse('2026-03-01T00:00:00.000Z'));
      expect(result[200], DateTime.parse('2024-06-15T00:00:00.000Z'));
    });

    test('getWatchedShowsMinimal flattens season/episode nesting to the latest watched_at per show', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/users/42/watched/shows');
          return http.Response(
            json.encode({
              '500': {
                '1': {
                  '1': ['2025-01-01T00:00:00.000Z'],
                  '2': ['2025-06-01T00:00:00.000Z'],
                },
                '2': {
                  '1': ['2024-01-01T00:00:00.000Z'],
                },
              },
            }),
            200,
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getWatchedShowsMinimal('42');

      expect(result[500], DateTime.parse('2025-06-01T00:00:00.000Z'));
    });

    test('getUserRatingsMovies parses movie id/rating pairs', () async {
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          expect(request.url.path, '/users/42/ratings/movies');
          expect(request.url.queryParameters['limit'], '250');
          return http.Response(
            json.encode([
              {
                'rated_at': '2026-01-01T00:00:00.000Z',
                'rating': 8,
                'type': 'movie',
                'movie': {
                  'title': 'A',
                  'ids': {'trakt': 100},
                },
              },
            ]),
            200,
            headers: {'x-pagination-page': '1', 'x-pagination-page-count': '1'},
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getUserRatingsMovies('42');

      expect(result, {100: 8});
    });

    test('getUserRatingsShows follows X-Pagination-Page-Count across multiple pages', () async {
      var calls = 0;
      final client = TraktClient(
        _session(expiresAt: _now() + 3600),
        onSessionInvalidated: () => fail('should not refresh'),
        httpClient: MockClient((request) async {
          calls++;
          final page = int.parse(request.url.queryParameters['page']!);
          final id = page == 1 ? 100 : 200;
          return http.Response(
            json.encode([
              {
                'rated_at': '2026-01-01T00:00:00.000Z',
                'rating': page,
                'type': 'show',
                'show': {
                  'title': 'S',
                  'ids': {'trakt': id},
                },
              },
            ]),
            200,
            headers: {'x-pagination-page': '$page', 'x-pagination-page-count': '2'},
          );
        }),
      );
      addTearDown(client.dispose);

      final result = await client.getUserRatingsShows('42');

      expect(calls, 2);
      expect(result, {100: 1, 200: 2});
    });
  });
}
