import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/companion_remote/remote_command.dart';
import 'package:scrunchee/services/companion_remote/companion_remote_peer_service.dart';
import 'package:scrunchee/services/companion_remote/remote_auth_context.dart';
import 'package:scrunchee/services/companion_remote/remote_listener_guard.dart';
import 'package:scrunchee/services/companion_remote/remote_pairing.dart';
import 'package:scrunchee/services/companion_remote/spake2.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../../test_helpers/prefs.dart';

const _tv = PairingIdentity(deviceId: 'tv-id', name: 'Living room TV', platform: 'Android TV');
const _phone = PairingIdentity(deviceId: 'phone-id', name: 'Phone', platform: 'Android');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('pairing over the receiver\'s WebSocket', () {
    late CompanionRemotePeerService host;
    late PairingCodeSession session;
    late List<PairedDevice> saved;
    late String address;

    setUp(() async {
      saved = [];
      session = PairingCodeSession(
        host: _tv,
        onPaired: (d) async => saved.add(d),
        attemptTimeout: const Duration(milliseconds: 400),
      );
      host = CompanionRemotePeerService()..pairingSession = session;
      final result = await host.createSessionForContexts('Living room TV', 'Android TV', const []);
      address = '127.0.0.1:${result.port}';
    });

    tearDown(() async {
      await host.disconnect();
      host.dispose();
    });

    test('the right code pairs both devices with the same key', () async {
      final onPhone = await pairWithHost(addresses: [address], code: session.code, me: _phone);

      expect(onPhone.name, 'Living room TV');
      expect(onPhone.peerDeviceId, 'tv-id');
      await pumpEventQueue();
      expect(saved, hasLength(1));
      expect(saved.single.name, 'Phone');
      expect(saved.single.peerDeviceId, 'phone-id');
      expect(saved.single.secret, onPhone.secret);
      expect(session.isOpen, isFalse);
    });

    test('a wrong code fails, nothing is saved, and the code changes', () async {
      final before = session.code;
      final wrong = before == '000000' ? '000001' : '000000';

      await expectLater(
        pairWithHost(addresses: [address], code: wrong, me: _phone),
        throwsA(isA<PairingException>().having((e) => e.reason, 'reason', PairingFailure.wrongCode)),
      );
      await pumpEventQueue();
      expect(saved, isEmpty);
      expect(session.code, isNot(before));
      expect(session.isOpen, isTrue);
    });

    test('nothing pairs once the code is closed', () async {
      session.close();
      await expectLater(
        pairWithHost(addresses: [address], code: session.code, me: _phone),
        throwsA(isA<PairingException>().having((e) => e.reason, 'reason', PairingFailure.closed)),
      );
      expect(saved, isEmpty);
    });

    /// A raw connection that has had its challenge, with every later message queued.
    Future<({WebSocket socket, _Inbox messages})> connect() async {
      final socket = await WebSocket.connect('ws://$address/ws');
      final messages = _Inbox(socket);
      final challenge = jsonDecode(await messages.next as String) as Map<String, dynamic>;
      expect(challenge['type'], 'challenge');
      return (socket: socket, messages: messages);
    }

    test('SEC-03: a device that sends too much before signing in is dropped', () async {
      final before = session.code;
      final c = await connect();
      c.socket.add('x' * (RemoteListenerLimits.preAuthBytes + 1024));
      await c.messages.closed.timeout(const Duration(seconds: 3));
      expect(session.isOpen, isTrue);
      expect(session.code, before, reason: 'junk is not a guess');
      expect(await pairWithHost(addresses: [address], code: session.code, me: _phone), isA<PairedDevice>());
    });

    test('SEC-03: only ${RemoteListenerLimits.pendingConnections} connections may wait to sign in', () async {
      final open = [for (var i = 0; i < RemoteListenerLimits.pendingConnections; i++) await connect()];
      await expectLater(WebSocket.connect('ws://$address/ws'), throwsA(isA<WebSocketException>()));

      await open.first.socket.close();
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final next = await connect();
      expect(next.socket.readyState, WebSocket.open);
      for (final c in [...open.skip(1), next]) {
        await c.socket.close();
      }
    });

    test('SEC-04: a phone that never confirms loses its attempt, and the next one can pair', () async {
      final before = session.code;
      final c = await connect();
      final share = base64Encode(Spake2.client('000000').message);
      c.socket.add(jsonEncode({'type': 'pair', 'v': pairingProtocolVersion, ..._phone.toMessage(), 'share': share}));
      final challenge = jsonDecode(await c.messages.next as String) as Map<String, dynamic>;
      expect(challenge['type'], 'pairChallenge');

      // No pairConfirm: the host gives up after its attempt timeout.
      final failed = jsonDecode(await c.messages.next.timeout(const Duration(seconds: 3)) as String);
      expect(failed, {'type': 'pairFailed', 'reason': 'timedOut'});
      expect(session.code, isNot(before), reason: 'the attempt was a guess');
      expect(session.isOpen, isTrue);

      final onPhone = await pairWithHost(addresses: [address], code: session.code, me: _phone);
      expect(onPhone.peerDeviceId, 'tv-id');
    });

    test('an unreachable address is a network failure', () async {
      await expectLater(
        pairWithHost(addresses: ['127.0.0.1:1'], code: '123456', me: _phone),
        throwsA(isA<PairingException>().having((e) => e.reason, 'reason', PairingFailure.network)),
      );
    });
  });

  test('SEC-03: a device that signs in can then send more than the pre-sign-in limit', () async {
    final context = RemoteAuthContext(
      id: 'context-1',
      backend: 'test',
      connectionId: 'connection-1',
      homeSecret: List<int>.filled(32, 3),
      discoveryKey: const [],
      clientIdentifier: 'host-client',
      userUuid: 'profile-1',
      allowedUserUuids: const ['profile-1'],
    );
    final host = CompanionRemotePeerService();
    final remote = CompanionRemotePeerService();
    addTearDown(() async {
      await remote.disconnect();
      remote.dispose();
      await host.disconnect();
      host.dispose();
    });
    final result = await host.createSessionForContexts('TV', 'Android TV', [context]);
    final received = host.onCommandReceived.firstWhere((c) => c.type == RemoteCommandType.search);

    await remote
        .joinSessionWithContexts('Phone', 'Android', '127.0.0.1:${result.port}', [context], authContextId: context.id)
        .timeout(const Duration(seconds: 5));
    final text = 'x' * (RemoteListenerLimits.preAuthBytes * 2);
    remote.sendCommand(RemoteCommand(type: RemoteCommandType.search, data: {'text': text}));

    final command = await received.timeout(const Duration(seconds: 5));
    expect(command.data?['text'], text);
  });

  group('PairingCodeSession', () {
    Map<String, dynamic> junk() => {
      'type': 'pair',
      'v': pairingProtocolVersion,
      ..._phone.toMessage(),
      'share': 'AAAA',
    };
    Map<String, dynamic> pair() => {
      'type': 'pair',
      'v': pairingProtocolVersion,
      ..._phone.toMessage(),
      'share': base64Encode(Spake2.client('123456').message),
    };

    test('SEC-04: failures count per device; others can still pair, and junk is not a guess', () async {
      final session = PairingCodeSession(host: _tv, onPaired: (_) async {});
      final code = session.code;
      for (var i = 0; i < PairingCodeSession.maxAttempts; i++) {
        expect((await session.begin(junk(), source: '192.0.2.9')).failure, PairingFailure.protocol);
      }
      expect(session.isOpen, isTrue);
      expect(session.code, code, reason: 'a malformed message tells the sender nothing about the code');
      expect((await session.begin(pair(), source: '192.0.2.9')).failure, PairingFailure.closed);
      expect((await session.begin(pair(), source: '192.0.2.2')).exchange, isNotNull);
    });

    test('SEC-04: wrong guesses from one device lock only that device', () async {
      final session = PairingCodeSession(host: _tv, onPaired: (_) async {});
      for (var i = 0; i < PairingCodeSession.maxAttempts; i++) {
        (await session.begin(pair(), source: '192.0.2.9')).exchange!.abandon();
      }
      expect((await session.begin(pair(), source: '192.0.2.9')).failure, PairingFailure.closed);
      expect(session.isOpen, isTrue);
      expect((await session.begin(pair(), source: '192.0.2.2')).exchange, isNotNull);
    });

    test('closes after ${PairingCodeSession.maxTotalGuesses} wrong guesses from all devices together', () async {
      final session = PairingCodeSession(host: _tv, onPaired: (_) async {});
      for (var i = 0; i < PairingCodeSession.maxTotalGuesses; i++) {
        expect(session.isOpen, isTrue);
        (await session.begin(pair(), source: '10.0.0.${i ~/ PairingCodeSession.maxAttempts}')).exchange!.abandon();
      }
      expect(session.isOpen, isFalse);
    });

    test('SEC-04: an attempt that is not confirmed in time counts as a guess and frees the code', () async {
      final session = PairingCodeSession(
        host: _tv,
        onPaired: (_) async {},
        attemptTimeout: const Duration(milliseconds: 50),
      );
      final first = (await session.begin(pair(), source: '192.0.2.9')).exchange!;
      final code = session.code;
      expect((await session.begin(pair(), source: '192.0.2.2')).failure, PairingFailure.busy);
      await first.timedOut.timeout(const Duration(seconds: 2));
      expect(session.code, isNot(code));
      expect(await first.confirm({'confirm': 'AAAA'}), pairFailedMessage(PairingFailure.protocol));
      expect((await session.begin(pair(), source: '192.0.2.2')).exchange, isNotNull);
    });

    test('one attempt at a time: a second one is told the device is busy', () async {
      final session = PairingCodeSession(host: _tv, onPaired: (_) async {});

      final first = (await session.begin(pair()));
      expect(first.exchange, isNotNull);
      final code = session.code;

      final second = (await session.begin(pair()));
      expect(second.exchange, isNull);
      expect(second.failure, PairingFailure.busy);
      expect(session.code, code, reason: 'a refused attempt is not a guess');

      first.exchange!.abandon();
      expect(session.code, isNot(code), reason: 'the abandoned attempt was a guess');
      expect((await session.begin(pair())).exchange, isNotNull);
    });

    test('an attempt has 10 s to be confirmed by default', () {
      expect(PairingCodeSession(host: _tv, onPaired: (_) async {}).attemptTimeout, const Duration(seconds: 10));
    });

    test('SP-22: a second attempt is busy while the first one\'s maths runs', () async {
      final session = PairingCodeSession(host: _tv, onPaired: (_) async {});
      final first = session.begin(pair(), source: '192.0.2.9');
      final second = await session.begin(pair(), source: '192.0.2.2');
      expect(second.failure, PairingFailure.busy);
      expect((await first).exchange, isNotNull);
    });

    test('expires after its lifetime', () {
      var now = DateTime(2026, 11, 11, 12);
      final session = PairingCodeSession(host: _tv, onPaired: (_) async {}, clock: () => now);
      expect(session.isOpen, isTrue);
      now = now.add(const Duration(minutes: 3));
      expect(session.isOpen, isFalse);
    });

    test('codes are six digits', () {
      for (var i = 0; i < 50; i++) {
        expect(PairingCodeSession(host: _tv, onPaired: (_) async {}).code, matches(RegExp(r'^\d{6}$')));
      }
    });
  });

  group('PairedDeviceStore', () {
    PairedDevice device(String id, String peer) => PairedDevice(
      id: id,
      peerDeviceId: peer,
      name: 'TV',
      platform: 'Android TV',
      secret: List<int>.filled(32, 7),
      pairedAt: DateTime.utc(2026, 11, 11),
    );

    test('saves, replaces a re-pair of the same device, and removes', () async {
      await PairedDeviceStore.save(device('a', 'tv'));
      await PairedDeviceStore.save(device('b', 'desk'));
      await PairedDeviceStore.save(device('c', 'tv'));
      expect((await PairedDeviceStore.load()).map((d) => d.id), ['b', 'c']);
      expect((await PairedDeviceStore.load()).first.secret, List<int>.filled(32, 7));

      await PairedDeviceStore.remove('b');
      expect((await PairedDeviceStore.load()).map((d) => d.id), ['c']);
    });

    test('the local pairing id is created once', () async {
      final id = await PairedDeviceStore.localDeviceId();
      expect(id, isNotEmpty);
      expect(await PairedDeviceStore.localDeviceId(), id);
    });
  });
}

/// The messages a test connection receives, in order.
class _Inbox {
  _Inbox(WebSocket socket) {
    socket.listen(
      (message) => _waiters.isNotEmpty ? _waiters.removeAt(0).complete(message) : _queued.add(message),
      onDone: () {
        if (!_closed.isCompleted) _closed.complete();
        for (final waiter in _waiters) {
          waiter.completeError(StateError('connection closed'));
        }
        _waiters.clear();
      },
    );
  }

  final _queued = <Object?>[];
  final _waiters = <Completer<Object?>>[];
  final _closed = Completer<void>();

  Future<void> get closed => _closed.future;

  Future<Object?> get next {
    if (_queued.isNotEmpty) return Future.value(_queued.removeAt(0));
    if (_closed.isCompleted) return Future.error(StateError('connection closed'));
    final waiter = Completer<Object?>();
    _waiters.add(waiter);
    return waiter.future;
  }
}
