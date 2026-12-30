import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../utils/app_logger.dart';
import '../../utils/udp_broadcast_sockets.dart';
import 'remote_auth_context.dart';
import 'remote_auth_service.dart';
import 'remote_pairing.dart';

/// A host discovered on the LAN via UDP broadcast.
class DiscoveredHost {
  final String authContextId;
  final String clientId;
  final String name;
  final String platform;
  final int port;
  final List<String> ips;
  DateTime lastSeen;

  DiscoveredHost({
    required this.authContextId,
    required this.clientId,
    required this.name,
    required this.platform,
    required this.port,
    required this.ips,
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now();

  List<String> get addresses => ips.map((ip) => '$ip:$port').toList();
}

/// UDP-based LAN discovery for companion remote.
///
/// Hosts broadcast authenticated beacons; clients listen and filter
/// by matching Plex home membership.
class LanDiscoveryService {
  static const int discoveryPort = 48633;
  static const int _broadcastIntervalSeconds = 3;
  static const int _staleTimeoutSeconds = 10;

  /// Signed beacons with the name and ids in clear, still read from devices
  /// that haven't updated. Pairing beacons keep this number: they have no
  /// key to seal with, and only go out while a pairing code is showing.
  static const int _beaconVersion = 1;

  /// Sealed beacons (SEC-08): only the rotating tag is in clear.
  static const int _sealedBeaconVersion = 2;

  /// Devices showing a pairing code that are listed at once (SEC-04). Their
  /// beacons can't be signed, so the list must not grow without limit.
  static const int maxPairingHosts = 8;

  /// Of those, how many one sender address may add.
  static const int maxPairingHostsPerSender = 2;

  // Broadcaster state (host)
  UdpBroadcastSocketSet? _broadcastSockets;
  Timer? _broadcastTimer;

  // Listener state (client)
  RawDatagramSocket? _listenSocket;
  StreamSubscription<RawSocketEvent>? _listenSubscription;
  Timer? _staleCleanupTimer;
  final Map<String, DiscoveredHost> _discoveredHosts = {};
  final _hostsController = StreamController<List<DiscoveredHost>>.broadcast();
  // Bumped whenever listening starts or stops, so a bind that finishes late
  // closes its socket instead of replacing (and leaking past) a newer one.
  int _listenGeneration = 0;
  final Map<String, PairingHost> _pairingHosts = {};
  // The address each pairing host's beacon came from, by device id.
  final Map<String, String> _pairingHostSenders = {};
  final _pairingHostsController = StreamController<List<PairingHost>>.broadcast();

  /// Whether the broadcaster is currently active.
  bool get isBroadcasting => _broadcastTimer != null;

  /// Whether the listener is currently active (set as soon as listening starts,
  /// before the socket has finished binding).
  bool get isListening => _staleCleanupTimer != null;

  /// Receiving devices that are showing a pairing code (Feature 77). These
  /// beacons are not signed (there is no shared key yet); a fake one gains
  /// nothing, because pairing only succeeds with the code the real device shows.
  Stream<List<PairingHost>> get pairingHosts => _pairingHostsController.stream;

  List<PairingHost> get currentPairingHosts => _pairingHosts.values.toList();

  // ── Host: Broadcasting ──

  Future<void> startBroadcasting({
    required List<int> discoveryKey,
    required String deviceName,
    required String platform,
    required String clientId,
    required int wsPort,
    required List<String> ips,
  }) async {
    return startBroadcastingForContexts(
      contexts: [
        RemoteAuthContext(
          id: clientId,
          backend: 'legacy',
          connectionId: clientId,
          homeSecret: const [],
          discoveryKey: discoveryKey,
          clientIdentifier: clientId,
          userUuid: '',
          allowedUserUuids: const [],
        ),
      ],
      deviceName: deviceName,
      platform: platform,
      wsPort: wsPort,
      ips: ips,
    );
  }

  Future<void> startBroadcastingForContexts({
    required List<RemoteAuthContext> contexts,
    required String deviceName,
    required String platform,
    required int wsPort,
    required List<String> ips,
    PairingIdentity? pairing,
  }) async {
    await stopBroadcasting();
    if (contexts.isEmpty && pairing == null) return;

    try {
      _broadcastSockets = await UdpBroadcastSockets.bind();
      if (_broadcastSockets!.isEmpty) return;

      appLogger.d('LanDiscovery: Broadcasting started on port $discoveryPort');

      // Send immediately, then periodically
      void sendAll() {
        for (final context in contexts) {
          unawaited(_sendBeacon(context, deviceName, platform, wsPort, ips));
        }
        if (pairing != null) _sendPairingBeacon(pairing, wsPort, ips);
      }

      sendAll();
      _broadcastTimer = Timer.periodic(const Duration(seconds: _broadcastIntervalSeconds), (_) => sendAll());
    } catch (e) {
      appLogger.e('LanDiscovery: Failed to start broadcasting', error: e);
      await stopBroadcasting();
    }
  }

  Future<void> _sendBeacon(
    RemoteAuthContext context,
    String deviceName,
    String platform,
    int wsPort,
    List<String> ips,
  ) async {
    final broadcastSockets = _broadcastSockets;
    if (broadcastSockets == null || broadcastSockets.isEmpty) return;

    try {
      final data = await buildBeaconPacket(context, deviceName, platform, wsPort, ips);
      // Broadcasting may have stopped while the beacon was sealed.
      if (!identical(_broadcastSockets, broadcastSockets)) return;
      broadcastSockets.send(data, UdpBroadcastSockets.limitedBroadcastAddress, discoveryPort);
    } catch (e) {
      appLogger.e('LanDiscovery: Failed to send beacon', error: e);
    }
  }

  /// The beacon for [context] (SEC-08): the device name, platform, client id,
  /// port and addresses are sealed with the discovery key, so other devices on
  /// the network (a café's Wi-Fi, say) see only a tag that changes every few
  /// minutes.
  @visibleForTesting
  Future<List<int>> buildBeaconPacket(
    RemoteAuthContext context,
    String deviceName,
    String platform,
    int wsPort,
    List<String> ips,
  ) async {
    final auth = RemoteAuthService.instance;
    final homeHash = auth.computeDiscoveryTag(context.discoveryKey);
    final box = await auth.sealBeacon(
      discoveryKey: context.discoveryKey,
      homeHash: homeHash,
      fields: {
        'name': deviceName,
        'platform': platform,
        'clientId': context.clientIdentifier,
        'port': wsPort,
        'ips': ips,
      },
    );
    return utf8.encode(jsonEncode({'app': 'scrunchee', 'v': _sealedBeaconVersion, 'homeHash': homeHash, 'box': box}));
  }

  void _sendPairingBeacon(PairingIdentity pairing, int wsPort, List<String> ips) {
    final broadcastSockets = _broadcastSockets;
    if (broadcastSockets == null || broadcastSockets.isEmpty) return;
    try {
      final packet = jsonEncode({
        'app': 'scrunchee',
        'v': _beaconVersion,
        'pairing': true,
        ...pairing.toMessage(),
        'port': wsPort,
        'ips': ips,
      });
      broadcastSockets.send(utf8.encode(packet), UdpBroadcastSockets.limitedBroadcastAddress, discoveryPort);
    } catch (e) {
      appLogger.e('LanDiscovery: Failed to send pairing beacon', error: e);
    }
  }

  Future<void> stopBroadcasting() async {
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
    await _broadcastSockets?.close();
    _broadcastSockets = null;
    appLogger.d('LanDiscovery: Broadcasting stopped');
  }

  // ── Client: Listening ──

  /// Start listening for host beacons.
  /// Returns a stream of currently-visible hosts, updated on each beacon or stale cleanup.
  Stream<List<DiscoveredHost>> startListening({required List<int> discoveryKey}) {
    return startListeningForContexts([
      RemoteAuthContext(
        id: '',
        backend: 'legacy',
        connectionId: '',
        homeSecret: const [],
        discoveryKey: discoveryKey,
        clientIdentifier: '',
        userUuid: '',
        allowedUserUuids: const [],
      ),
    ]);
  }

  Stream<List<DiscoveredHost>> startListeningForContexts(List<RemoteAuthContext> contexts) {
    _stopListeningInternal();
    _discoveredHosts.clear();
    _pairingHosts.clear();
    _pairingHostSenders.clear();

    _bindListener(contexts);

    // Periodically remove stale hosts
    _staleCleanupTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      final now = DateTime.now();
      final staleIds = <String>[];
      for (final entry in _discoveredHosts.entries) {
        if (now.difference(entry.value.lastSeen).inSeconds > _staleTimeoutSeconds) {
          staleIds.add(entry.key);
        }
      }
      if (staleIds.isNotEmpty) {
        for (final id in staleIds) {
          _discoveredHosts.remove(id);
        }
        _emitHosts();
      }
      final stalePairing = [
        for (final entry in _pairingHosts.entries)
          if (now.difference(entry.value.lastSeen).inSeconds > _staleTimeoutSeconds) entry.key,
      ];
      if (stalePairing.isNotEmpty) {
        stalePairing.forEach(_pairingHosts.remove);
        stalePairing.forEach(_pairingHostSenders.remove);
        _pairingHostsController.add(currentPairingHosts);
      }
    });

    return _hostsController.stream;
  }

  Future<void> _bindListener(List<RemoteAuthContext> contexts) async {
    final generation = _listenGeneration;
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
        reusePort: true,
      );
      if (generation != _listenGeneration) {
        socket.close(); // Listening stopped or restarted while this bound.
        return;
      }
      _listenSocket = socket;

      appLogger.d('LanDiscovery: Listening on port $discoveryPort');

      _listenSubscription = _listenSocket!.listenDatagrams(
        (datagram) => unawaited(_handleDatagram(datagram, contexts)),
        debugLabel: 'LanDiscovery listener',
      );
    } catch (e) {
      appLogger.e('LanDiscovery: Failed to bind listener', error: e);
    }
  }

  /// Handles one received beacon, as the listener does.
  @visibleForTesting
  Future<void> handleDatagramForTesting(Datagram datagram, List<RemoteAuthContext> contexts) =>
      _handleDatagram(datagram, contexts);

  /// The hosts found so far.
  @visibleForTesting
  List<DiscoveredHost> get currentHostsForTesting => _discoveredHosts.values.toList();

  Future<void> _handleDatagram(Datagram datagram, List<RemoteAuthContext> contexts) async {
    try {
      final packet = utf8.decode(datagram.data);
      final json = jsonDecode(packet) as Map<String, dynamic>;

      if (json['app'] != 'scrunchee') return;
      if (json['pairing'] == true) {
        _handlePairingBeacon(json, datagram.address.address);
        return;
      }

      final version = json['v'] as int? ?? 0;
      if (version == _sealedBeaconVersion) {
        await _handleSealedBeacon(json, contexts);
        return;
      }
      final homeHash = json['homeHash'] as String? ?? '';
      final name = json['name'] as String? ?? '';
      final platform = json['platform'] as String? ?? '';
      final clientId = json['clientId'] as String? ?? '';
      final port = json['port'] as int? ?? 0;
      final ips = (json['ips'] as List<dynamic>?)?.cast<String>() ?? [];
      final hmac = json['hmac'] as String? ?? '';

      final auth = RemoteAuthService.instance;
      RemoteAuthContext? matchedContext;
      for (final context in contexts) {
        final discoveryKey = context.discoveryKey;
        if (!auth.verifyBeaconHmac(
          receivedHmac: hmac,
          discoveryKey: discoveryKey,
          version: version,
          homeHash: homeHash,
          name: name,
          platform: platform,
          clientId: clientId,
          port: port,
          ips: ips,
        )) {
          continue;
        }
        if (!auth.matchesDiscoveryTag(homeHash, discoveryKey)) {
          continue;
        }
        matchedContext = context;
        break;
      }
      if (matchedContext == null) {
        return; // Different home
      }

      _addHost(matchedContext, name: name, platform: platform, clientId: clientId, port: port, ips: ips);
    } catch (e) {
      // Ignore malformed packets
    }
  }

  Future<void> _handleSealedBeacon(Map<String, dynamic> json, List<RemoteAuthContext> contexts) async {
    final homeHash = json['homeHash'];
    final box = json['box'];
    if (homeHash is! String || box is! String) return;
    final generation = _listenGeneration;
    final auth = RemoteAuthService.instance;
    for (final context in contexts) {
      if (!auth.matchesDiscoveryTag(homeHash, context.discoveryKey)) continue;
      final fields = await auth.openBeacon(discoveryKey: context.discoveryKey, homeHash: homeHash, sealed: box);
      if (fields == null) continue;
      if (generation != _listenGeneration) return; // Listening stopped meanwhile.
      final name = fields['name'];
      final platform = fields['platform'];
      final clientId = fields['clientId'];
      final port = fields['port'];
      final ips = fields['ips'];
      if (name is! String || platform is! String || clientId is! String || port is! int || ips is! List) return;
      _addHost(
        context,
        name: name,
        platform: platform,
        clientId: clientId,
        port: port,
        ips: ips.whereType<String>().toList(),
      );
      return;
    }
  }

  void _addHost(
    RemoteAuthContext matchedContext, {
    required String name,
    required String platform,
    required String clientId,
    required int port,
    required List<String> ips,
  }) {
    // Valid beacon from same home. A device with two identities here (a
    // Scrunchee Sync key and a pairing) sends two beacons with different
    // client ids; list it once.
    for (final entry in _discoveredHosts.entries) {
      final other = entry.value;
      if (entry.key != clientId && other.port == port && other.ips.any(ips.contains)) {
        other.lastSeen = DateTime.now();
        return;
      }
    }
    final hostKey = clientId;
    if (_discoveredHosts.containsKey(hostKey)) {
      final existing = _discoveredHosts[hostKey]!;
      existing.lastSeen = DateTime.now();
      // Only emit if fields actually changed
      if (existing.name != name || existing.port != port) {
        _discoveredHosts[hostKey] = DiscoveredHost(
          authContextId: existing.authContextId,
          clientId: clientId,
          name: name,
          platform: platform,
          port: port,
          ips: ips,
        );
        _emitHosts();
      }
    } else {
      _discoveredHosts[hostKey] = DiscoveredHost(
        authContextId: matchedContext.id,
        clientId: clientId,
        name: name,
        platform: platform,
        port: port,
        ips: ips,
      );
      appLogger.d('LanDiscovery: Discovered host: $name ($platform) at ${ips.join(", ")}:$port');
      _emitHosts();
    }
  }

  void _handlePairingBeacon(Map<String, dynamic> json, String sender) {
    final identity = PairingIdentity.fromMessage(json);
    final port = json['port'];
    final ips = (json['ips'] as List<dynamic>?)?.whereType<String>().toList() ?? const <String>[];
    if (identity == null || port is! int || port <= 0 || port > 65535 || ips.isEmpty || ips.length > 16) return;
    final existing = _pairingHosts[identity.deviceId];
    if (existing != null && existing.name == identity.name && existing.port == port) {
      existing.lastSeen = DateTime.now();
      return;
    }
    if (existing != null) {
      // Only the address that listed a device may change it.
      if (_pairingHostSenders[identity.deviceId] != sender) return;
    } else {
      // SEC-04: unsigned beacons, so cap the list and what one address may add.
      if (_pairingHosts.length >= maxPairingHosts) return;
      if (_pairingHostSenders.values.where((s) => s == sender).length >= maxPairingHostsPerSender) return;
    }
    _pairingHostSenders[identity.deviceId] = sender;
    _pairingHosts[identity.deviceId] = PairingHost(
      deviceId: identity.deviceId,
      name: identity.name,
      platform: identity.platform,
      port: port,
      ips: ips,
    );
    _pairingHostsController.add(currentPairingHosts);
  }

  void _emitHosts() {
    _hostsController.add(_discoveredHosts.values.toList());
  }

  void stopListening() {
    _stopListeningInternal();
    _discoveredHosts.clear();
    _pairingHosts.clear();
    _pairingHostSenders.clear();
    _emitHosts();
    _pairingHostsController.add(const []);
  }

  void _stopListeningInternal() {
    _listenGeneration++;
    _staleCleanupTimer?.cancel();
    _staleCleanupTimer = null;
    _listenSubscription?.cancel();
    _listenSubscription = null;
    _listenSocket?.close();
    _listenSocket = null;
    appLogger.d('LanDiscovery: Listening stopped');
  }

  void dispose() {
    stopBroadcasting();
    stopListening();
    _hostsController.close();
    _pairingHostsController.close();
  }
}
