import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/services/scrob/scrob_client.dart';
import 'package:scrunchee/services/trackers/tracker_exceptions.dart';

void main() {
  group('ScrobClient.getComments', () {
    test('sends media_type/tmdb_id/api_key and parses a real-shaped response', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode([
              {
                'id': 9,
                'user_id': 2,
                'username': 'Alex',
                'display_name': 'Alex',
                'avatar_url': null,
                'user_is_public': true,
                'content': 'I liked this better than the first one',
                'is_spoiler': false,
                'created_at': '2026-09-07T14:27:36.198181+00:00',
                'updated_at': null,
              },
            ]),
            200,
          );
        }),
      );

      final comments = await client.getComments(mediaType: 'movie', tmdbId: 404368);

      expect(sent!.url.path, '/api/proxy/comments');
      expect(sent!.url.queryParameters['media_type'], 'movie');
      expect(sent!.url.queryParameters['tmdb_id'], '404368');
      expect(sent!.url.queryParameters['api_key'], 'test-key');

      expect(comments, hasLength(1));
      expect(comments.first.displayName, 'Alex');
      expect(comments.first.userIsPublic, isTrue);
      expect(comments.first.content, 'I liked this better than the first one');
      expect(comments.first.updatedAt, isNull);

      client.dispose();
    });

    test('includes season/episode number when provided', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response('[]', 200);
        }),
      );

      await client.getComments(mediaType: 'episode', tmdbId: 1, seasonNumber: 2, episodeNumber: 5);

      expect(sent!.url.queryParameters['season_number'], '2');
      expect(sent!.url.queryParameters['episode_number'], '5');

      client.dispose();
    });

    test('omits season/episode number when null', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response('[]', 200);
        }),
      );

      await client.getComments(mediaType: 'movie', tmdbId: 1);

      expect(sent!.url.queryParameters.containsKey('season_number'), isFalse);
      expect(sent!.url.queryParameters.containsKey('episode_number'), isFalse);

      client.dispose();
    });

    test('returns an empty list for an empty array response', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('[]', 200)),
      );

      final comments = await client.getComments(mediaType: 'movie', tmdbId: 1);

      expect(comments, isEmpty);
      client.dispose();
    });

    test('throws TrackerApiException on a non-200 response', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('redirect', 302)),
      );

      await expectLater(client.getComments(mediaType: 'movie', tmdbId: 1), throwsA(isA<TrackerApiException>()));

      client.dispose();
    });
  });

  group('ScrobClient.getFollowingUserIds', () {
    test('resolves own id via /profile/search (is_self), then reads the following preview', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        username: 'claude',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/proxy/profile/search') {
            expect(request.url.queryParameters['q'], 'claude');
            return http.Response(
              jsonEncode({
                'results': [
                  {'id': 4, 'username': 'claude', 'is_self': true},
                ],
              }),
              200,
            );
          }
          if (request.url.path == '/api/proxy/profile/4') {
            return http.Response(
              jsonEncode({
                'id': 4,
                'following': [
                  {'id': 2, 'display_name': 'Alex'},
                  {'id': 3, 'display_name': 'GeneralBovid'},
                ],
              }),
              200,
            );
          }
          return http.Response('not found', 404);
        }),
      );

      final ids = await client.getFollowingUserIds();

      expect(ids, {2, 3});
      client.dispose();
    });

    test('returns empty when no username is configured', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('should not be called', 500)),
      );

      final ids = await client.getFollowingUserIds();

      expect(ids, isEmpty);
      client.dispose();
    });

    test('returns empty when search finds no self-flagged exact match', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        username: 'claude',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/proxy/profile/search') {
            return http.Response(jsonEncode({'results': []}), 200);
          }
          return http.Response('not found', 404);
        }),
      );

      final ids = await client.getFollowingUserIds();

      expect(ids, isEmpty);
      client.dispose();
    });

    test('returns empty when the profile has no following field', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        username: 'claude',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/proxy/profile/search') {
            return http.Response(
              jsonEncode({
                'results': [
                  {'id': 4, 'username': 'claude', 'is_self': true},
                ],
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'id': 4}), 200);
        }),
      );

      final ids = await client.getFollowingUserIds();

      expect(ids, isEmpty);
      client.dispose();
    });
  });

  group('ScrobClient.getFollowingProfiles (BACKLOG-U6)', () {
    test('resolves display name and avatar URL for each followed account', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        username: 'claude',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/proxy/profile/search') {
            return http.Response(
              jsonEncode({
                'results': [
                  {'id': 4, 'username': 'claude', 'is_self': true},
                ],
              }),
              200,
            );
          }
          if (request.url.path == '/api/proxy/profile/4') {
            return http.Response(
              jsonEncode({
                'id': 4,
                'following': [
                  {'id': 2, 'display_name': 'Alex', 'avatar_url': '/profile/avatar/2'},
                  {'id': 3, 'display_name': 'GeneralBovid', 'avatar_url': null},
                ],
              }),
              200,
            );
          }
          return http.Response('not found', 404);
        }),
      );

      final profiles = await client.getFollowingProfiles();

      expect(profiles, hasLength(2));
      expect(profiles[0].id, 2);
      expect(profiles[0].displayName, 'Alex');
      // Real bug fixed 2026-09-09: a relative /profile/avatar/{id} path must
      // be prefixed with the base URL, not passed straight to
      // CachedNetworkImageProvider - see resolveScrobAvatarUrl's own doc.
      expect(profiles[0].avatarUrl, 'http://scrob.example.com/api/proxy/profile/avatar/2?api_key=test-key');
      expect(profiles[1].avatarUrl, isNull);

      client.dispose();
    });
  });

  group('ScrobClient.getUserRating (BACKLOG-U6)', () {
    test('sends tmdb_id/media_type/api_key and parses a real-shaped response', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'id': 1,
              'media': {'id': 10, 'tmdb_id': 404368, 'type': 'movie', 'title': 'Some Movie'},
              'season_number': null,
              'episode_order': null,
              'user_id': 2,
              'rating': 8.5,
              'review': 'Great movie',
              'rated_at': '2026-09-01T00:00:00+00:00',
            }),
            200,
          );
        }),
      );

      final rating = await client.getUserRating(userId: 2, tmdbId: 404368, mediaType: 'movie');

      expect(sent!.url.path, '/api/proxy/profile/2/rating');
      expect(sent!.url.queryParameters['tmdb_id'], '404368');
      expect(sent!.url.queryParameters['media_type'], 'movie');
      expect(sent!.url.queryParameters['api_key'], 'test-key');
      expect(rating!.rating, 8.5);
      expect(rating.review, 'Great movie');

      client.dispose();
    });

    test('returns null (not an error) on a 404 - no rating exists', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('not found', 404)),
      );

      final rating = await client.getUserRating(userId: 2, tmdbId: 404368, mediaType: 'movie');

      expect(rating, isNull);
      client.dispose();
    });

    test('throws TrackerApiException on a genuine error status', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('forbidden', 403)),
      );

      await expectLater(
        client.getUserRating(userId: 2, tmdbId: 404368, mediaType: 'movie'),
        throwsA(isA<TrackerApiException>()),
      );

      client.dispose();
    });
  });

  group('ScrobClient.addToHistory (BACKLOG-AA19)', () {
    Future<http.Request> send({required bool isShow, int status = 201}) async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response('{}', status);
        }),
      );
      try {
        await client.addToHistory(tmdbId: 603, isShow: isShow);
      } finally {
        client.dispose();
      }
      return sent!;
    }

    test('a movie POSTs /history with media_type + tmdb_id', () async {
      final sent = await send(isShow: false);
      expect(sent.method, 'POST');
      expect(sent.url.path, '/api/proxy/history');
      expect(sent.url.queryParameters['api_key'], 'test-key');
      expect(jsonDecode(sent.body), {'media_type': 'movie', 'tmdb_id': 603});
    });

    test('a show POSTs /history/show-all with series_tmdb_id', () async {
      final sent = await send(isShow: true);
      expect(sent.url.path, '/api/proxy/history/show-all');
      expect(jsonDecode(sent.body), {'series_tmdb_id': 603});
    });

    test('throws on a non-2xx response', () async {
      await expectLater(send(isShow: false, status: 401), throwsA(isA<TrackerApiException>()));
    });
  });

  group('ScrobClient.submitRating (BACKLOG-U6)', () {
    test('POSTs rating/review as JSON and parses the response', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'id': 1,
              'media': {'id': 10, 'tmdb_id': 404368, 'type': 'movie', 'title': 'Some Movie'},
              'season_number': null,
              'episode_order': null,
              'user_id': 4,
              'rating': 9.0,
              'review': 'Loved it',
              'rated_at': '2026-09-09T00:00:00+00:00',
            }),
            200,
          );
        }),
      );

      final rating = await client.submitRating(tmdbId: 404368, mediaType: 'movie', rating: 9.0, review: 'Loved it');

      expect(sent!.method, 'POST');
      expect(sent!.url.path, '/api/proxy/ratings');
      expect(sent!.url.queryParameters['api_key'], 'test-key');
      final body = jsonDecode(sent!.body) as Map<String, dynamic>;
      expect(body['tmdb_id'], 404368);
      expect(body['media_type'], 'movie');
      expect(body['rating'], 9.0);
      expect(body['review'], 'Loved it');
      expect(rating.rating, 9.0);

      client.dispose();
    });

    test('omits review from the request body when null or empty', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'id': 1,
              'media': {'id': 10, 'tmdb_id': 404368, 'type': 'movie', 'title': 'Some Movie'},
              'season_number': null,
              'episode_order': null,
              'user_id': 4,
              'rating': 7.0,
              'review': null,
              'rated_at': '2026-09-09T00:00:00+00:00',
            }),
            200,
          );
        }),
      );

      await client.submitRating(tmdbId: 404368, mediaType: 'movie', rating: 7.0);

      final body = jsonDecode(sent!.body) as Map<String, dynamic>;
      expect(body.containsKey('review'), isFalse);

      client.dispose();
    });

    test('throws TrackerApiException on a non-200 response', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('bad request', 400)),
      );

      await expectLater(
        client.submitRating(tmdbId: 1, mediaType: 'movie', rating: 5.0),
        throwsA(isA<TrackerApiException>()),
      );

      client.dispose();
    });
  });

  group('ScrobClient.postComment (BACKLOG-U5 v2)', () {
    test('POSTs media_type/tmdb_id/content/api_key and parses the created comment', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'id': 42,
              'user_id': 2,
              'username': 'Alex',
              'display_name': 'Alex',
              'avatar_url': null,
              'user_is_public': true,
              'content': 'great film',
              'is_spoiler': false,
              'created_at': '2026-09-10T00:00:00+00:00',
            }),
            200,
          );
        }),
      );

      final created = await client.postComment(mediaType: 'movie', tmdbId: 404368, content: 'great film');

      expect(sent!.method, 'POST');
      expect(sent!.url.path, '/api/proxy/comments');
      expect(sent!.url.queryParameters['api_key'], 'test-key');
      final body = jsonDecode(sent!.body) as Map<String, dynamic>;
      expect(body['media_type'], 'movie');
      expect(body['tmdb_id'], 404368);
      expect(body['content'], 'great film');
      expect(body['is_spoiler'], false);
      expect(body.containsKey('season_number'), isFalse);

      expect(created.id, 42);
      expect(created.content, 'great film');

      client.dispose();
    });

    test('throws TrackerApiException on a non-200 response', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response(jsonEncode({'detail': 'nope'}), 401)),
      );

      await expectLater(
        client.postComment(mediaType: 'movie', tmdbId: 1, content: 'x'),
        throwsA(isA<TrackerApiException>()),
      );

      client.dispose();
    });
  });

  group('ScrobClient.updateComment/deleteComment (BACKLOG-U5 v2)', () {
    test('updateComment PATCHes content/is_spoiler to /comments/{id}', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'id': 42, 'content': 'revised', 'is_spoiler': false}), 200);
        }),
      );

      await client.updateComment(commentId: 42, content: 'revised');

      expect(sent!.method, 'PATCH');
      expect(sent!.url.path, '/api/proxy/comments/42');
      final body = jsonDecode(sent!.body) as Map<String, dynamic>;
      expect(body['content'], 'revised');

      client.dispose();
    });

    test('deleteComment DELETEs /comments/{id}', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(jsonEncode({'message': 'Comment deleted'}), 200);
        }),
      );

      await client.deleteComment(42);

      expect(sent!.method, 'DELETE');
      expect(sent!.url.path, '/api/proxy/comments/42');

      client.dispose();
    });

    test('both throw TrackerApiException on a non-200 response', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response(jsonEncode({'detail': 'nope'}), 403)),
      );

      await expectLater(client.updateComment(commentId: 1, content: 'x'), throwsA(isA<TrackerApiException>()));
      await expectLater(client.deleteComment(1), throwsA(isA<TrackerApiException>()));

      client.dispose();
    });
  });

  group('ScrobClient.getProfile (BACKLOG-X2)', () {
    test('parses a real-shaped GET /profile/{id} response', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'id': 2,
              'username': 'alex',
              'display_name': 'Alex',
              'bio': 'Watching things.',
              'country': 'GB',
              'avatar_url': '/profile/avatar/2',
              'created_at': '2025-01-01T00:00:00+00:00',
              'movie_genres': ['Sci-Fi'],
              'show_genres': ['Drama'],
              'total_watched': 120,
              'total_collected': 200,
              'movies_watched': 80,
              'shows_watched': 40,
              'total_rated': 30,
              'recently_watched_movies': [
                {
                  'tmdb_id': 404368,
                  'media_type': 'movie',
                  'title': 'Some Movie',
                  'poster_path': '/a.jpg',
                  'watched_at': '2026-09-01T00:00:00+00:00',
                },
              ],
              'recently_watched_shows': [
                {
                  'tmdb_id': 1,
                  'media_type': 'episode',
                  'title': 'Episode Title',
                  'poster_path': '/b.jpg',
                  'watched_at': '2026-09-02T00:00:00+00:00',
                  'show_title': 'Some Show',
                  'show_tmdb_id': 999,
                  'season_number': 1,
                  'episode_number': 3,
                },
              ],
              'top_rated_movies': [
                {
                  'tmdb_id': 2,
                  'media_type': 'movie',
                  'title': 'Top Movie',
                  'poster_path': '/c.jpg',
                  'user_rating': 9.5,
                },
              ],
              'top_rated_shows': [],
              'recent_comments': [
                {
                  'id': 5,
                  'content': 'Loved it',
                  'media_type': 'movie',
                  'tmdb_id': 2,
                  'title': 'Top Movie',
                  'poster_path': '/c.jpg',
                  'created_at': '2026-09-03T00:00:00+00:00',
                },
              ],
              'follower_count': 3,
              'following_count': 2,
              'followers': [
                {'id': 10, 'display_name': 'Friend A', 'avatar_url': null},
              ],
              'following': [
                {'id': 11, 'display_name': 'Friend B', 'avatar_url': '/profile/avatar/11'},
              ],
              'is_following': false,
            }),
            200,
          );
        }),
      );

      final profile = await client.getProfile(2);

      expect(sent!.url.path, '/api/proxy/profile/2');
      expect(sent!.url.queryParameters['api_key'], 'test-key');

      expect(profile!.displayName, 'Alex');
      expect(profile.bio, 'Watching things.');
      expect(profile.avatarUrl, 'http://scrob.example.com/api/proxy/profile/avatar/2?api_key=test-key');
      expect(profile.totalWatched, 120);
      expect(profile.recentlyWatchedMovies, hasLength(1));
      expect(profile.recentlyWatchedShows.single.showTitle, 'Some Show');
      expect(profile.recentlyWatchedShows.single.openTmdbId, 999);
      expect(profile.topRatedMovies.single.userRating, 9.5);
      expect(profile.recentComments.single.content, 'Loved it');
      expect(profile.followerCount, 3);
      expect(
        profile.following.single.avatarUrl,
        'http://scrob.example.com/api/proxy/profile/avatar/11?api_key=test-key',
      );

      client.dispose();
    });

    // Unlike getUserRating, a 403 here means "this profile is private" - a
    // real, expected outcome a profile screen needs to render, not an
    // exceptional failure - so it's null too, not a thrown exception.
    test('returns null (not an error) on a 404 or 403', () async {
      for (final status in [404, 403]) {
        final client = ScrobClient(
          baseUrl: 'http://scrob.example.com',
          apiKey: 'test-key',
          httpClient: MockClient((request) async => http.Response('nope', status)),
        );
        expect(await client.getProfile(2), isNull);
        client.dispose();
      }
    });

    test('throws TrackerApiException on a genuine error status', () async {
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async => http.Response('error', 500)),
      );

      await expectLater(client.getProfile(2), throwsA(isA<TrackerApiException>()));
      client.dispose();
    });
  });

  group('ScrobClient.getProfileStats (BACKLOG-X2)', () {
    test('parses watch-time/genre fields from GET /profile/{id}/stats', () async {
      http.Request? sent;
      final client = ScrobClient(
        baseUrl: 'http://scrob.example.com',
        apiKey: 'test-key',
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            jsonEncode({
              'total_watch_minutes': 6000,
              'movie_watch_minutes': 4000,
              'show_watch_minutes': 2000,
              'top_movie_genres': [
                {'name': 'Action', 'count': 12},
                {'name': 'Drama', 'count': 8},
              ],
              'top_show_genres': [
                {'name': 'Comedy', 'count': 5},
              ],
              // Real responses also include activity timelines/rating
              // distributions this app doesn't chart - confirms those are
              // safely ignored rather than causing a parse failure.
              'activity': [
                {'month': '2026-08', 'movies': 3, 'episodes': 10},
              ],
            }),
            200,
          );
        }),
      );

      final stats = await client.getProfileStats(2);

      expect(sent!.url.path, '/api/proxy/profile/2/stats');
      expect(stats!.totalWatchMinutes, 6000);
      expect(stats.movieWatchMinutes, 4000);
      expect(stats.showWatchMinutes, 2000);
      expect(stats.topMovieGenres, hasLength(2));
      expect(stats.topMovieGenres.first.name, 'Action');
      expect(stats.topShowGenres.single.count, 5);

      client.dispose();
    });

    test('returns null (not an error) on a 404 or 403', () async {
      for (final status in [404, 403]) {
        final client = ScrobClient(
          baseUrl: 'http://scrob.example.com',
          apiKey: 'test-key',
          httpClient: MockClient((request) async => http.Response('nope', status)),
        );
        expect(await client.getProfileStats(2), isNull);
        client.dispose();
      }
    });
  });

  group('Discovery watch state (Feature 46)', () {
    ScrobClient clientReturning(int status, Object body, void Function(http.Request) onSend) => ScrobClient(
      baseUrl: 'http://scrob.example.com',
      apiKey: 'test-key',
      httpClient: MockClient((request) async {
        onSend(request);
        return http.Response(jsonEncode(body), status);
      }),
    );

    test('getWatchedIds parses all four id sets', () async {
      late http.Request sent;
      final client = clientReturning(200, {
        'movies': [1, 2],
        'shows': [3],
        'dropped_movies': [4],
        'dropped_shows': [5],
      }, (r) => sent = r);
      final ids = await client.getWatchedIds();
      expect(sent.url.path, '/api/proxy/history/watched-ids');
      expect(sent.url.queryParameters['api_key'], 'test-key');
      expect(ids.movies, {1, 2});
      expect(ids.shows, {3});
      expect(ids.droppedMovies, {4});
      expect(ids.droppedShows, {5});
    });

    test('getWatchedIds on an older scrob (404) is empty, not an error', () async {
      final ids = await clientReturning(404, {'detail': 'Not Found'}, (_) {}).getWatchedIds();
      expect(ids.movies, isEmpty);
      expect(ids.droppedShows, isEmpty);
    });

    test('dropTitle POSTs drop/movie or drop/show with tmdb_id', () async {
      final sent = <http.Request>[];
      final client = clientReturning(200, {'status': 'ok'}, sent.add);
      await client.dropTitle(tmdbId: 603, isShow: false);
      await client.dropTitle(tmdbId: 1399, isShow: true);
      expect(sent.map((r) => (r.method, r.url.path)), [
        ('POST', '/api/proxy/history/drop/movie'),
        ('POST', '/api/proxy/history/drop/show'),
      ]);
      expect(jsonDecode(sent.last.body), {'tmdb_id': 1399});
    });

    test('undropTitle DELETEs with tmdb_id in the query', () async {
      late http.Request sent;
      await clientReturning(200, {'status': 'ok'}, (r) => sent = r).undropTitle(tmdbId: 1399, isShow: true);
      expect(sent.method, 'DELETE');
      expect(sent.url.path, '/api/proxy/history/drop/show');
      expect(sent.url.queryParameters['tmdb_id'], '1399');
    });

    test('dropTitle failure throws', () async {
      final client = clientReturning(500, {'detail': 'boom'}, (_) {});
      expect(client.dropTitle(tmdbId: 1, isShow: false), throwsA(isA<TrackerApiException>()));
    });

    test('getWatchers hits /media/series/{id}/watchers and resolves avatars', () async {
      late http.Request sent;
      final client = clientReturning(200, {
        'watchers': [
          {
            'id': 2,
            'username': 'bob',
            'display_name': 'Bobby',
            'avatar_url': '/profile/avatar/2',
            'last_watched_at': '2026-10-01T20:00:00',
          },
          {'id': 3, 'username': 'carol', 'display_name': null, 'avatar_url': null, 'last_watched_at': null},
        ],
      }, (r) => sent = r);
      final watchers = await client.getWatchers(tmdbId: 1399, isShow: true);
      expect(sent.url.path, '/api/proxy/media/series/1399/watchers');
      expect(watchers.map((w) => w.displayName), ['Bobby', 'carol']);
      expect(watchers.first.avatarUrl, isNotNull);
      expect(watchers.first.avatarUrl, 'http://scrob.example.com/api/proxy/profile/avatar/2?api_key=test-key');
      expect(watchers.first.lastWatchedAt, DateTime(2026, 10, 1, 20));
      expect(watchers.last.avatarUrl, isNull);
    });

    test('getWatchers on an older scrob (404) is empty', () async {
      final watchers = await clientReturning(404, {
        'detail': 'Not Found',
      }, (_) {}).getWatchers(tmdbId: 1, isShow: false);
      expect(watchers, isEmpty);
    });
  });
}
