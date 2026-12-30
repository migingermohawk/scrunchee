import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/companion_remote/lan_discovery_service.dart';
import 'package:scrunchee/services/companion_remote/remote_auth_context.dart';
import 'package:scrunchee/services/companion_remote/remote_auth_service.dart';
import 'package:scrunchee/services/companion_remote/remote_pairing.dart';

RemoteAuthContext _context(int keyByte, {String clientId = 'tv-client-id'}) => RemoteAuthContext(
  id: 'context-$keyByte',
  backend: 'test',
  connectionId: 'connection-$keyByte',
  homeSecret: const [],
  discoveryKey: List<int>.filled(32, keyByte),
  clientIdentifier: clientId,
  userUuid: '',
  allowedUserUuids: const [],
);

Datagram _datagram(List<int> bytes, {String from = '192.0.2.20'}) =>
    Datagram(Uint8List.fromList(bytes), InternetAddress(from), LanDiscoveryService.discoveryPort);

void main() {
  late LanDiscoveryService discovery;

  setUp(() => discovery = LanDiscoveryService());
  tearDown(() => discovery.dispose());

  group('SEC-08: the remote beacon', () {
    Future<List<int>> beacon(RemoteAuthContext context) =>
        discovery.buildBeaconPacket(context, 'Living room TV', 'Android TV', 48632, const ['192.0.2.20']);

    test('carries no name, platform, client id or address in clear', () async {
      final packet = utf8.decode(await beacon(_context(1)));
      final json = jsonDecode(packet) as Map<String, dynamic>;

      expect(json.keys, unorderedEquals(['app', 'v', 'homeHash', 'box']));
      for (final secret in ['Living room TV', 'Android TV', 'tv-client-id', '192.0.2.20', '48632']) {
        expect(packet, isNot(contains(secret)));
      }
    });

    test('looks different every time, so it is not a fixed id', () async {
      final first = jsonDecode(utf8.decode(await beacon(_context(1))))['box'];
      final second = jsonDecode(utf8.decode(await beacon(_context(1))))['box'];
      expect(first, isNot(second));
    });

    test('a device with the same key lists the host', () async {
      await discovery.handleDatagramForTesting(_datagram(await beacon(_context(1))), [_context(1)]);

      final host = discovery.currentHostsForTesting.single;
      expect(host.name, 'Living room TV');
      expect(host.platform, 'Android TV');
      expect(host.clientId, 'tv-client-id');
      expect(host.addresses, ['192.0.2.20:48632']);
      expect(host.authContextId, 'context-1');
    });

    test('a device with another key, or a changed beacon, lists nothing', () async {
      final packet = await beacon(_context(1));
      await discovery.handleDatagramForTesting(_datagram(packet), [_context(2)]);
      expect(discovery.currentHostsForTesting, isEmpty);

      final json = jsonDecode(utf8.decode(packet)) as Map<String, dynamic>;
      final box = base64Decode(json['box'] as String)..[20] ^= 1;
      final changed = utf8.encode(jsonEncode({...json, 'box': base64Encode(box)}));
      await discovery.handleDatagramForTesting(_datagram(changed), [_context(1)]);
      expect(discovery.currentHostsForTesting, isEmpty);
    });

    test('an old signed beacon from a device that has not updated is still read', () async {
      final context = _context(1);
      final auth = RemoteAuthService.instance;
      final homeHash = auth.computeDiscoveryTag(context.discoveryKey);
      final fields = {
        'v': 1,
        'homeHash': homeHash,
        'name': 'Old TV',
        'platform': 'Android TV',
        'clientId': 'old-client-id',
        'port': 48632,
        'ips': ['192.0.2.30'],
      };
      final hmac = auth.computeBeaconHmac(
        discoveryKey: context.discoveryKey,
        version: 1,
        homeHash: homeHash,
        name: 'Old TV',
        platform: 'Android TV',
        clientId: 'old-client-id',
        port: 48632,
        ips: const ['192.0.2.30'],
      );
      final packet = utf8.encode(jsonEncode({'app': 'scrunchee', ...fields, 'hmac': hmac}));

      await discovery.handleDatagramForTesting(_datagram(packet, from: '192.0.2.30'), [context]);
      expect(discovery.currentHostsForTesting.single.name, 'Old TV');
    });
  });

  group('SEC-04: devices showing a pairing code', () {
    List<int> pairingBeacon(String deviceId, {String name = 'Living room TV'}) => utf8.encode(
      jsonEncode({
        'app': 'scrunchee',
        'v': 1,
        'pairing': true,
        ...PairingIdentity(deviceId: deviceId, name: name, platform: 'Android TV').toMessage(),
        'port': 48632,
        'ips': ['192.0.2.20'],
      }),
    );

    test('one address can list at most ${LanDiscoveryService.maxPairingHostsPerSender}', () async {
      for (var i = 0; i < 5; i++) {
        await discovery.handleDatagramForTesting(_datagram(pairingBeacon('fake-$i'), from: '192.0.2.66'), const []);
      }
      expect(discovery.currentPairingHosts, hasLength(LanDiscoveryService.maxPairingHostsPerSender));

      await discovery.handleDatagramForTesting(_datagram(pairingBeacon('real-tv')), const []);
      expect(discovery.currentPairingHosts.map((h) => h.deviceId), contains('real-tv'));
    });

    test('the list stops at ${LanDiscoveryService.maxPairingHosts}', () async {
      for (var i = 0; i < 20; i++) {
        await discovery.handleDatagramForTesting(_datagram(pairingBeacon('tv-$i'), from: '10.0.1.$i'), const []);
      }
      expect(discovery.currentPairingHosts, hasLength(LanDiscoveryService.maxPairingHosts));
    });

    test('another address cannot rename a listed device', () async {
      await discovery.handleDatagramForTesting(_datagram(pairingBeacon('real-tv')), const []);
      await discovery.handleDatagramForTesting(
        _datagram(pairingBeacon('real-tv', name: 'Not your TV'), from: '192.0.2.66'),
        const [],
      );
      expect(discovery.currentPairingHosts.single.name, 'Living room TV');
    });
  });
}
