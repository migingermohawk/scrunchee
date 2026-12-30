import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/models/companion_remote/play_media_request.dart';
import 'package:scrunchee/models/companion_remote/remote_command.dart';
import 'package:scrunchee/services/companion_remote/companion_remote_receiver.dart';
import 'package:scrunchee/services/companion_remote/remote_play_media.dart';
import 'package:scrunchee/services/companion_remote/companion_remote_visibility.dart';
import 'package:scrunchee/services/companion_remote/send_to.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../../test_helpers/prefs.dart';

class _FakeClient implements MediaServerClient {
  final MediaItem? item;
  final bool throws;
  _FakeClient(this.item, {this.throws = false});

  @override
  Future<MediaItem?> fetchItem(String id) async {
    if (throws) throw Exception('boom');
    return item;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MediaItem _item(MediaKind kind, {String? serverId = 'srv', int? viewOffsetMs}) => MediaItem(
  id: 'item-1',
  backend: MediaBackend.jellyfin,
  kind: kind,
  title: 'Coraline',
  serverId: serverId,
  viewOffsetMs: viewOffsetMs,
);

const _request = PlayMediaRequest(serverId: 'srv', itemId: 'item-1', positionMs: 754000, title: 'Coraline');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlayMediaRequest', () {
    test('round-trips through the command data', () {
      final back = PlayMediaRequest.fromData(_request.toData());
      expect(back?.serverId, 'srv');
      expect(back?.itemId, 'item-1');
      expect(back?.positionMs, 754000);
      expect(back?.title, 'Coraline');
    });

    test('is null without a usable server or item id, and a bad position becomes zero', () {
      expect(PlayMediaRequest.fromData(null), isNull);
      expect(PlayMediaRequest.fromData({'serverId': '', 'itemId': 'x'}), isNull);
      expect(PlayMediaRequest.fromData({'serverId': 's', 'itemId': 5}), isNull);
      expect(PlayMediaRequest.fromData({'serverId': 's', 'itemId': 'x', 'positionMs': -4})?.positionMs, 0);
    });
  });

  group('the command on the wire', () {
    test('playMedia was appended after syncState, so older devices still decode every earlier command', () {
      // Later commands (tabDiscovery) go after it; the indices up to here never move.
      expect(RemoteCommandType.syncState.index, 39);
      expect(RemoteCommandType.playMedia.index, 40);
      final json = jsonDecode(
        jsonEncode(RemoteCommand(type: RemoteCommandType.playMedia, data: _request.toData()).toJson()),
      );
      expect(RemoteCommand.fromJson(json as Map<String, dynamic>).type, RemoteCommandType.playMedia);
    });

    test('the receiver hands a good playMedia to onPlayMedia and ignores a bad one', () {
      final receiver = CompanionRemoteReceiver.instance;
      final received = <PlayMediaRequest>[];
      receiver.onPlayMedia = received.add;
      addTearDown(() => receiver.onPlayMedia = null);

      receiver.handleCommand(RemoteCommand(type: RemoteCommandType.playMedia, data: _request.toData()), null);
      receiver.handleCommand(const RemoteCommand(type: RemoteCommandType.playMedia, data: {'serverId': 's'}), null);

      expect(received.map((r) => r.itemId), ['item-1']);
    });
  });

  group('resolveAndPlayMedia', () {
    test('plays a movie from the sender\'s position, not the account\'s own resume point', () async {
      MediaItem? played;
      final outcome = await resolveAndPlayMedia(
        client: _FakeClient(_item(MediaKind.movie, viewOffsetMs: 1000)),
        online: true,
        request: _request,
        play: (item) async => played = item,
      );
      expect(outcome, PlayMediaOutcome.started);
      expect(played?.viewOffsetMs, 754000);
    });

    test('an unknown or offline server is reported, nothing plays', () async {
      var plays = 0;
      Future<void> play(MediaItem _) async => plays++;
      expect(
        await resolveAndPlayMedia(client: null, online: true, request: _request, play: play),
        PlayMediaOutcome.serverUnavailable,
      );
      expect(
        await resolveAndPlayMedia(
          client: _FakeClient(_item(MediaKind.movie)),
          online: false,
          request: _request,
          play: play,
        ),
        PlayMediaOutcome.serverUnavailable,
      );
      expect(plays, 0);
    });

    test('a title the server lacks, a failing fetch, and a show are all reported without playing', () async {
      var plays = 0;
      Future<void> play(MediaItem _) async => plays++;
      expect(
        await resolveAndPlayMedia(client: _FakeClient(null), online: true, request: _request, play: play),
        PlayMediaOutcome.itemNotFound,
      );
      expect(
        await resolveAndPlayMedia(client: _FakeClient(null, throws: true), online: true, request: _request, play: play),
        PlayMediaOutcome.itemNotFound,
      );
      expect(
        await resolveAndPlayMedia(
          client: _FakeClient(_item(MediaKind.show)),
          online: true,
          request: _request,
          play: play,
        ),
        PlayMediaOutcome.notPlayable,
      );
      expect(plays, 0);
    });
  });

  group('sendToRequestFor', () {
    test('movies and episodes can be sent, from their resume point or the given position', () {
      expect(sendToRequestFor(_item(MediaKind.movie, viewOffsetMs: 5000))?.positionMs, 5000);
      expect(sendToRequestFor(_item(MediaKind.episode), position: const Duration(seconds: 90))?.positionMs, 90000);
      expect(sendToRequestFor(_item(MediaKind.movie))?.positionMs, 0);
    });

    test('shows, items with no server, and Discovery titles cannot', () {
      expect(sendToRequestFor(_item(MediaKind.show)), isNull);
      expect(sendToRequestFor(_item(MediaKind.movie, serverId: null)), isNull);
      expect(sendToRequestFor(_item(MediaKind.movie, serverId: '')), isNull);
    });
  });

  group('canSendTo', () {
    setUp(() async {
      resetSharedPreferencesForTest();
      SettingsService.resetForTesting();
      await SettingsService.getInstance();
    });

    Future<bool> check(
      WidgetTester tester, {
      required TargetPlatform platform,
      required bool online,
      MediaKind kind = MediaKind.movie,
    }) async {
      late bool result;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: Builder(
            builder: (context) {
              result = canSendTo(context, _item(kind), online: online);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle(); // MaterialApp animates a theme change
      return result;
    }

    testWidgets('offered on a phone, for an online movie, with Send to on (the default)', (tester) async {
      expect(await check(tester, platform: TargetPlatform.android, online: true), isTrue);
    });

    testWidgets('never for offline items, shows, desktops, or when switched off', (tester) async {
      expect(await check(tester, platform: TargetPlatform.android, online: false), isFalse);
      expect(await check(tester, platform: TargetPlatform.android, online: true, kind: MediaKind.show), isFalse);
      expect(await check(tester, platform: TargetPlatform.windows, online: true), isFalse);
      await SettingsService.instance.write(CompanionRemoteVisibility.activePref, false);
      expect(await check(tester, platform: TargetPlatform.android, online: true), isFalse);
    });
  });
}
