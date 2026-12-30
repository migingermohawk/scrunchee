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

/// SP-07 (BACKLOG-AB14): the five-minute request poll used to announce a change every time,
/// which rebuilt Home and Discovery whole even when nothing had changed.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Map<String, Object?> request({int mediaStatus = 3, int sizeLeft = 50}) => {
    'id': 11,
    'status': 2,
    'createdAt': '2026-12-01T10:00:00.000Z',
    'media': {
      'tmdbId': 508965,
      'mediaType': 'movie',
      'status': mediaStatus,
      'downloadStatus': [
        {'size': 100, 'sizeLeft': sizeLeft},
      ],
    },
  };

  late List<Map<String, Object?>> served;

  SeerrProvider provider() {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    seerr.debugUseClient(
      SeerrClient(
        baseUrl: 'https://seerr.example.com',
        httpClient: MediaServerHttpClient(
          baseUrl: 'https://seerr.example.com',
          client: MockClient((req) async {
            if (req.url.path == '/api/v1/request') {
              return http.Response(jsonEncode({'results': served}), 200, headers: {'content-type': 'application/json'});
            }
            // No title details: the request stays as listed.
            return http.Response('{}', 404, headers: {'content-type': 'application/json'});
          }),
        ),
      ),
    );
    addTearDown(seerr.dispose);
    return seerr;
  }

  test('a poll that finds nothing new announces nothing and keeps the same list', () async {
    served = [request()];
    final seerr = provider();
    var notified = 0;
    seerr.addListener(() => notified++);

    await seerr.pollRequests();
    expect(notified, 1);
    final first = seerr.myRequests;
    final key = seerr.homeRowsKey;

    await seerr.pollRequests();
    expect(notified, 1);
    expect(identical(seerr.myRequests, first), isTrue);
    expect(seerr.homeRowsKey, key, reason: "Home's rows have nothing to rebuild for");
  });

  test('a poll that finds a change still announces it', () async {
    served = [request()];
    final seerr = provider();
    var notified = 0;
    seerr.addListener(() => notified++);
    await seerr.pollRequests();
    final key = seerr.homeRowsKey;

    served = [request(sizeLeft: 20)]; // the download moved on
    await seerr.pollRequests();
    expect(notified, 2);
    expect(seerr.myRequests.single.progress, closeTo(0.8, 0.001));
    expect(seerr.homeRowsKey, isNot(key));

    served = [request(mediaStatus: 5, sizeLeft: 0)]; // now available
    await seerr.pollRequests();
    expect(notified, 3);
  });

  group('sameRequests', () {
    final base = SeerrRequest(
      id: 1,
      media: const DiscoverMediaItem(
        tmdbId: 2,
        title: 'A',
        mediaType: DiscoverMediaKind.movie,
        requestStatus: RequestStatus.processing,
      ),
      status: RequestStatus.processing,
      approvalStatus: RequestApprovalStatus.approved,
      requestedAt: DateTime.utc(2026, 12),
      progress: 0.5,
    );

    test('equal content in new objects is the same', () {
      expect(SeerrProvider.sameRequests([base], [base.withMedia(base.media)]), isTrue);
    });

    test('a different status, progress, title or order is not', () {
      expect(SeerrProvider.sameRequests([base], [base.withStatus(RequestStatus.available)]), isFalse);
      expect(
        SeerrProvider.sameRequests(
          [base],
          [
            SeerrRequest(
              id: 1,
              media: base.media,
              status: base.status,
              approvalStatus: base.approvalStatus,
              requestedAt: base.requestedAt,
              progress: 0.6,
            ),
          ],
        ),
        isFalse,
      );
      const renamed = DiscoverMediaItem(
        tmdbId: 2,
        title: 'B',
        mediaType: DiscoverMediaKind.movie,
        requestStatus: RequestStatus.processing,
      );
      expect(SeerrProvider.sameRequests([base], [base.withMedia(renamed)]), isFalse);
      final other = SeerrRequest(
        id: 3,
        media: base.media,
        status: base.status,
        approvalStatus: base.approvalStatus,
        requestedAt: base.requestedAt,
      );
      expect(SeerrProvider.sameRequests([base, other], [other, base]), isFalse);
      expect(SeerrProvider.sameRequests([base], const []), isFalse);
    });
  });
}
