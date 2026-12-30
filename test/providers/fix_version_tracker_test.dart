import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scrunchee/providers/fix_version_tracker.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String state;
  late List<Uri> calls;
  late List<String> notified;
  late DateTime now;

  ScrunchSyncClient fakePlugin(String serverId) => ScrunchSyncClient(
    baseUrl: 'http://jf.test',
    accessToken: 't',
    deviceId: 'd',
    httpClient: MockClient((request) async {
      calls.add(request.url);
      return http.Response(jsonEncode({'State': state}), 200);
    }),
  );

  FixVersionTracker build() {
    final manager = MultiServerManager();
    return FixVersionTracker(
      MultiServerProvider(manager, DataAggregationService(manager)),
      profileId: 'p1',
      client: fakePlugin,
      notify: notified.add,
      now: () => now,
    );
  }

  const ticket = FixVersionTicket(isMovie: false, instanceId: 2, arrItemId: 7, episodeIds: [11, 12]);

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    state = 'searching';
    calls = [];
    notified = [];
    now = DateTime(2026, 10, 16, 12);
  });

  test('a pending fix is kept until Jellyfin has the new file, then announced', () async {
    final tracker = build();
    await tracker.add(serverId: 's1', title: 'Andor S01E03', ticket: ticket);

    await tracker.poll();
    expect(tracker.pending, hasLength(1));
    expect(calls.single.queryParameters, {
      'isMovie': 'false',
      'instanceId': '2',
      'arrItemId': '7',
      'episodeIds': '11,12',
    });

    state = 'imported';
    await tracker.poll();
    expect(notified, isEmpty);

    state = 'ready';
    await tracker.poll();
    expect(tracker.pending, isEmpty);
    expect(notified.single, contains('Andor S01E03'));
    expect(SettingsService.instance.read(SettingsService.pendingFixVersionsForProfile('p1')), isEmpty);
    tracker.dispose();
  });

  test('pending fixes survive a restart', () async {
    final first = build();
    await first.add(
      serverId: 's1',
      title: 'Heat',
      ticket: const FixVersionTicket(isMovie: true, instanceId: 1, arrItemId: 5),
    );
    first.dispose();

    final reopened = build();
    expect(reopened.pending.single.title, 'Heat');
    expect(reopened.pending.single.ticket.isMovie, isTrue);
    expect(reopened.pending.single.ticket.arrItemId, 5);
    reopened.dispose();
  });

  test('gives up quietly after two days', () async {
    final tracker = build();
    await tracker.add(serverId: 's1', title: 'Heat', ticket: ticket);
    now = now.add(FixVersionTracker.giveUpAfter + const Duration(minutes: 1));
    await tracker.poll();
    expect(tracker.pending, isEmpty);
    expect(calls, isEmpty);
    expect(notified, isEmpty);
    tracker.dispose();
  });

  group('FixVersionResult', () {
    test('reads each step and the ticket', () {
      final result = FixVersionResult.fromResponse(
        200,
        jsonEncode({
          'Blocklisted': false,
          'Deleted': true,
          'Searching': true,
          'Ticket': {'IsMovie': true, 'InstanceId': 1, 'ArrItemId': 9, 'EpisodeIds': []},
        }),
      );
      expect(result.ok, isTrue);
      expect(result.blocklisted, isFalse);
      expect(result.ticket?.arrItemId, 9);
    });

    test('a refusal carries the plugin text', () {
      final result = FixVersionResult.fromResponse(403, '"Fix this version" isn\'t enabled for this profile.');
      expect(result.ok, isFalse);
      expect(result.error, "Fix this version isn't enabled for this profile.");
    });

    test('a half-finished fix is not ok', () {
      final result = FixVersionResult.fromResponse(
        200,
        jsonEncode({'Deleted': true, 'Searching': false, 'Error': 'File deleted, but starting the search failed.'}),
      );
      expect(result.ok, isFalse);
      expect(result.deleted, isTrue);
    });
  });
}
