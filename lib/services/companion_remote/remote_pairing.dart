import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:web_socket_channel/io.dart';

import '../../utils/app_logger.dart';
import '../protected_text.dart';
import '../settings_service.dart';
import 'spake2.dart';

/// Pairing two devices by code for Send to & Remote (Feature 77).
///
/// Used when the server has no Scrunchee Sync, so there is no shared secret to
/// start from. The receiving device (TV or desktop) shows a six-digit code;
/// the phone types it. [Spake2] turns the code into a 32-byte key that both
/// devices keep ([PairedDevice]); from then on that key works exactly like the
/// one Scrunchee Sync hands out: it signs the discovery beacons and
/// authenticates the connection.
///
/// Messages, over the receiving device's existing WebSocket and before any
/// authentication:
///   phone → `{type: pair, v, deviceId, name, platform, share}`
///   TV    → `{type: pairChallenge, deviceId, name, platform, share, confirm}`
///           or `{type: pairFailed, reason}`
///   phone → `{type: pairConfirm, confirm}` (or `{type: pairAbort}` when the
///           TV's confirmation shows the code was wrong)
///   TV    → `{type: paired}` or `{type: pairFailed, reason}`
const int pairingProtocolVersion = 1;

/// Who a device says it is during pairing. The values are bound into the
/// exchange, so the names each side saves are the ones the other side sent.
class PairingIdentity {
  const PairingIdentity({required this.deviceId, required this.name, required this.platform});

  /// This device's own identity, cut to the lengths the other side accepts.
  factory PairingIdentity.local({required String deviceId, required String name, required String platform}) {
    String cut(String v, int max) => v.length <= max ? v : v.substring(0, max);
    return PairingIdentity(deviceId: deviceId, name: cut(name, 128), platform: cut(platform, 64));
  }

  final String deviceId;
  final String name;
  final String platform;

  List<int> encode() {
    final out = BytesBuilder(copy: false);
    for (final field in [deviceId, name, platform]) {
      final bytes = utf8.encode(field);
      out.add([
        (bytes.length >> 24) & 0xff,
        (bytes.length >> 16) & 0xff,
        (bytes.length >> 8) & 0xff,
        bytes.length & 0xff,
      ]);
      out.add(bytes);
    }
    return out.takeBytes();
  }

  Map<String, dynamic> toMessage() => {'deviceId': deviceId, 'name': name, 'platform': platform};

  static PairingIdentity? fromMessage(Map<String, dynamic> json) {
    final deviceId = json['deviceId'];
    final name = json['name'];
    final platform = json['platform'];
    if (deviceId is! String || name is! String || platform is! String) return null;
    if (deviceId.isEmpty || deviceId.length > 128 || name.length > 128 || platform.length > 64) return null;
    return PairingIdentity(deviceId: deviceId, name: name, platform: platform);
  }
}

/// Another device this one has paired with by code.
class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.peerDeviceId,
    required this.name,
    required this.platform,
    required this.secret,
    required this.pairedAt,
  });

  /// This pairing's own id.
  final String id;

  /// The other device's pairing id ([PairedDeviceStore.localDeviceId] on that device).
  final String peerDeviceId;
  final String name;
  final String platform;

  /// The 32-byte key both devices agreed.
  final List<int> secret;
  final DateTime pairedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'peerDeviceId': peerDeviceId,
    'name': name,
    'platform': platform,
    'secret': base64Encode(secret),
    'pairedAt': pairedAt.toUtc().toIso8601String(),
  };

  static PairedDevice? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      final secret = base64Decode(json['secret'] as String);
      if (secret.length != 32) return null;
      return PairedDevice(
        id: json['id'] as String,
        peerDeviceId: json['peerDeviceId'] as String,
        name: json['name'] as String? ?? '',
        platform: json['platform'] as String? ?? '',
        secret: secret,
        pairedAt: DateTime.tryParse(json['pairedAt'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
    } catch (_) {
      return null;
    }
  }
}

/// The devices this one is paired with, kept in the app's preferences (not in
/// backups: Android backup is off; sealed for the Windows user on Windows,
/// SEC-06; never in a settings export).
class PairedDeviceStore {
  PairedDeviceStore._();

  static final _changes = StreamController<void>.broadcast();

  /// Fires after a device is paired or removed.
  static Stream<void> get changes => _changes.stream;

  static Future<SettingsService> _settings() async =>
      SettingsService.instanceOrNull ?? await SettingsService.getInstance();

  static Future<List<PairedDevice>> load() async {
    final settings = await _settings();
    final stored = settings.read(SettingsService.companionRemotePairedDevices);
    // SEC-06: sealed for the Windows user there; a list an older version
    // saved plain is sealed now. One that can't be opened here is lost.
    final raw = ProtectedText.open(stored) ?? '[]';
    if (ProtectedText.shouldSeal(stored)) {
      await settings.write(SettingsService.companionRemotePairedDevices, ProtectedText.seal(raw));
    }
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final item in list)
          if (PairedDevice.fromJson(item) case final device?) device,
      ];
    } catch (e) {
      appLogger.w('CompanionRemote: paired devices could not be read', error: e);
      return const [];
    }
  }

  static Future<void> _write(List<PairedDevice> devices) async {
    await (await _settings()).write(
      SettingsService.companionRemotePairedDevices,
      ProtectedText.seal(jsonEncode([for (final d in devices) d.toJson()])),
    );
    _changes.add(null);
  }

  /// Saves [device], replacing an earlier pairing with the same device.
  static Future<void> save(PairedDevice device) async {
    final devices = (await load()).where((d) => d.peerDeviceId != device.peerDeviceId).toList()..add(device);
    await _write(devices);
  }

  static Future<void> remove(String id) async {
    final devices = await load();
    final remaining = devices.where((d) => d.id != id).toList();
    if (remaining.length != devices.length) await _write(remaining);
  }

  /// This install's pairing id, created on first use.
  static Future<String> localDeviceId() async {
    final settings = await _settings();
    final existing = settings.read(SettingsService.companionRemoteDeviceId);
    if (existing.isNotEmpty) return existing;
    final id = randomId();
    await settings.write(SettingsService.companionRemoteDeviceId, id);
    return id;
  }

  static String randomId([Random? random]) {
    final r = random ?? Random.secure();
    return base64UrlEncode(List<int>.generate(16, (_) => r.nextInt(256))).replaceAll('=', '');
  }
}

/// Why pairing did not finish.
enum PairingFailure {
  /// The other device is not showing a code (it closed, timed out, or too many tries).
  closed,

  /// The code did not match.
  wrongCode,

  /// No answer in time.
  timedOut,

  /// The device could not be reached.
  network,

  /// Another device is pairing with it right now.
  busy,

  /// The other device sent something unexpected.
  protocol,
}

class PairingException implements Exception {
  const PairingException(this.reason, [this.detail]);

  final PairingFailure reason;
  final String? detail;

  @override
  String toString() => 'PairingException(${reason.name}${detail == null ? '' : ': $detail'})';
}

/// The code a receiving device shows while it waits to be paired.
///
/// Every attempt that gets an answer is one guess: a wrong one replaces the
/// code. Failures are counted per device address (SEC-04): a device that has
/// failed [maxAttempts] times is refused, but the others can still pair, so
/// one device on the network can't use up everyone's tries. After
/// [maxTotalGuesses] wrong guesses from all devices together the session
/// closes. Only one attempt runs at a time, so parallel connections cannot
/// try several guesses against the same code, and an attempt that isn't
/// confirmed within [attemptTimeout] counts as a wrong guess and frees the
/// way for the next one. The maths runs in a background isolate (SP-22).
class PairingCodeSession {
  PairingCodeSession({
    required this.host,
    required this.onPaired,
    this.lifetime = const Duration(minutes: 2),
    this.attemptTimeout = const Duration(seconds: 10),
    Random? random,
    DateTime Function()? clock,
  }) : _random = random ?? Random.secure(),
       _clock = clock ?? DateTime.now {
    _code = _newCode();
    _expiresAt = _clock().add(lifetime);
  }

  /// Failed attempts one device address may make.
  static const int maxAttempts = 5;

  /// Wrong guesses from all devices before the session closes.
  static const int maxTotalGuesses = 20;

  final PairingIdentity host;
  final Future<void> Function(PairedDevice device) onPaired;
  final Duration lifetime;

  /// How long the phone has to confirm after it gets the challenge. The
  /// phone does its maths then, so an older phone on busy Wi-Fi gets room;
  /// a timeout still counts as a guess.
  final Duration attemptTimeout;
  final Random _random;
  final DateTime Function() _clock;
  final _changes = StreamController<void>.broadcast();

  late String _code;
  late DateTime _expiresAt;
  final Map<String, int> _failuresBySource = {};
  int _guesses = 0;
  bool _closed = false;
  PairedDevice? _paired;
  HostPairingExchange? _inFlight;
  // True while an attempt's maths runs, before its exchange exists.
  bool _starting = false;

  String get code => _code;
  DateTime get expiresAt => _expiresAt;

  /// The device that paired, once one has.
  PairedDevice? get paired => _paired;

  bool get isOpen => !_closed && _clock().isBefore(_expiresAt);

  /// Fires when the code changes or the session closes.
  Stream<void> get changes => _changes.stream;

  void close() {
    if (_closed) return;
    _closed = true;
    _inFlight?._cancelTimer();
    _changes.add(null);
  }

  String _newCode() => _random.nextInt(1000000).toString().padLeft(6, '0');

  /// Counts a failure for [source]. A [guess] (the device got a challenge for
  /// the current code) also replaces the code; a malformed message does not,
  /// since it tells the sender nothing about the code.
  void _recordFailure(String source, {required bool guess}) {
    _failuresBySource[source] = (_failuresBySource[source] ?? 0) + 1;
    if (_failuresBySource[source] == maxAttempts) {
      appLogger.w('CompanionRemote: pairing refused for $source after $maxAttempts failed attempts');
    }
    if (!guess || _closed) return;
    _guesses++;
    if (_guesses >= maxTotalGuesses) {
      appLogger.w('CompanionRemote: pairing closed after $maxTotalGuesses wrong guesses');
      close();
      return;
    }
    _code = _newCode();
    _expiresAt = _clock().add(lifetime);
    _changes.add(null);
  }

  /// Starts an exchange for a `pair` message from [source] (the device's
  /// address), or says why not: the session is closed or this device has used
  /// its tries, another attempt is running, or the message is bad (which
  /// counts against this device).
  Future<({HostPairingExchange? exchange, PairingFailure? failure})> begin(
    Map<String, dynamic> message, {
    String source = '',
  }) async {
    if (!isOpen) return (exchange: null, failure: PairingFailure.closed);
    if ((_failuresBySource[source] ?? 0) >= maxAttempts) return (exchange: null, failure: PairingFailure.closed);
    if (_inFlight != null || _starting) return (exchange: null, failure: PairingFailure.busy);
    final client = PairingIdentity.fromMessage(message);
    final shareB64 = message['share'];
    if (client == null || shareB64 is! String || message['v'] != pairingProtocolVersion) {
      _recordFailure(source, guess: false);
      return (exchange: null, failure: PairingFailure.protocol);
    }
    _starting = true;
    try {
      final share = base64Decode(shareB64);
      final maths = await Spake2InBackground.host(
        _code,
        share,
        clientIdentity: client.encode(),
        hostIdentity: host.encode(),
      );
      if (!isOpen) return (exchange: null, failure: PairingFailure.closed);
      return (
        exchange: _inFlight = HostPairingExchange._(this, source, client, maths.message, maths.result),
        failure: null,
      );
    } catch (e) {
      appLogger.w('CompanionRemote: pairing message rejected', error: e);
      _recordFailure(source, guess: false);
      return (exchange: null, failure: PairingFailure.protocol);
    } finally {
      _starting = false;
    }
  }

  void _finish(HostPairingExchange exchange) {
    if (identical(_inFlight, exchange)) _inFlight = null;
  }
}

/// One phone's attempt to pair with a [PairingCodeSession].
class HostPairingExchange {
  HostPairingExchange._(this._session, this._source, this._client, Uint8List hostShare, this._result)
    : reply = {
        'type': 'pairChallenge',
        ..._session.host.toMessage(),
        'share': base64Encode(hostShare),
        'confirm': base64Encode(_result.confirmation),
      } {
    _timer = Timer(_session.attemptTimeout, _expire);
  }

  final PairingCodeSession _session;
  final String _source;
  final PairingIdentity _client;
  final Spake2Result _result;
  bool _finished = false;
  Timer? _timer;
  final _timedOut = Completer<void>();

  /// The `pairChallenge` to send back.
  final Map<String, dynamic> reply;

  /// Completes if the phone didn't confirm within the session's
  /// [PairingCodeSession.attemptTimeout]; the attempt then counts as a wrong guess.
  Future<void> get timedOut => _timedOut.future;

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _expire() {
    _timer = null;
    if (_finished) return;
    appLogger.w('CompanionRemote: pairing attempt from $_source timed out');
    abandon();
    _timedOut.complete();
  }

  /// Handles the phone's `pairConfirm`; returns the message to send back.
  Future<Map<String, dynamic>> confirm(Map<String, dynamic> message) async {
    if (_finished) return pairFailedMessage(PairingFailure.protocol);
    _finished = true;
    _cancelTimer();
    _session._finish(this);
    final confirmB64 = message['confirm'];
    List<int>? confirmation;
    if (confirmB64 is String) {
      try {
        confirmation = base64Decode(confirmB64);
      } catch (_) {}
    }
    if (!_session.isOpen) return pairFailedMessage(PairingFailure.closed);
    if (confirmation == null || !_result.verifyPeer(confirmation)) {
      _session._recordFailure(_source, guess: true);
      return pairFailedMessage(PairingFailure.wrongCode);
    }
    final device = PairedDevice(
      id: PairedDeviceStore.randomId(),
      peerDeviceId: _client.deviceId,
      name: _client.name,
      platform: _client.platform,
      secret: _result.sharedKey,
      pairedAt: DateTime.now(),
    );
    _session._paired = device;
    _pendingSave = device;
    _session.close();
    return const {'type': 'paired'};
  }

  PairedDevice? _pendingSave;

  /// Saves the new pairing. Called after `paired` has been sent, because
  /// saving restarts the receiver with the new key and closes this connection.
  Future<void> saveIfPaired() async {
    final device = _pendingSave;
    _pendingSave = null;
    if (device != null) await _session.onPaired(device);
  }

  /// The connection ended without a confirmation (or the phone gave up on a
  /// wrong code, or took too long): the attempt still counts as a guess.
  void abandon() {
    if (_finished) return;
    _finished = true;
    _cancelTimer();
    _session._finish(this);
    _session._recordFailure(_source, guess: true);
  }
}

Map<String, dynamic> pairFailedMessage(PairingFailure reason) => {'type': 'pairFailed', 'reason': reason.name};

/// A receiving device that is showing a pairing code, found on the network.
class PairingHost {
  PairingHost({
    required this.deviceId,
    required this.name,
    required this.platform,
    required this.port,
    required this.ips,
  });

  final String deviceId;
  final String name;
  final String platform;
  final int port;
  final List<String> ips;
  DateTime lastSeen = DateTime.now();

  List<String> get addresses => [for (final ip in ips) '$ip:$port'];
}

/// Pairs with the device at [addresses] using the [code] it shows.
///
/// Tries each address in turn and returns the saved-to-be [PairedDevice]
/// describing the other device. Throws [PairingException].
Future<PairedDevice> pairWithHost({
  required List<String> addresses,
  required String code,
  required PairingIdentity me,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final normalizedCode = code.replaceAll(RegExp(r'\s'), '');
  IOWebSocketChannel? channel;
  for (final address in addresses) {
    try {
      final candidate = IOWebSocketChannel.connect(
        Uri.parse('ws://$address/ws'),
        connectTimeout: const Duration(seconds: 4),
      );
      await candidate.ready;
      channel = candidate;
      break;
    } catch (e) {
      appLogger.d('CompanionRemote: pairing could not reach $address', error: e);
    }
  }
  if (channel == null) throw const PairingException(PairingFailure.network);

  final Spake2 spake;
  try {
    spake = await Spake2InBackground.client(normalizedCode);
  } catch (e) {
    await channel.sink.close();
    throw PairingException(PairingFailure.protocol, e.toString());
  }
  final completer = Completer<PairedDevice>();
  PairingIdentity? host;
  Spake2Result? result;
  var challenged = false;

  void fail(PairingFailure reason, [String? detail]) {
    if (!completer.isCompleted) completer.completeError(PairingException(reason, detail));
  }

  final sub = channel.stream.listen(
    (data) {
      if (data is! String) return;
      final Map<String, dynamic> json;
      try {
        json = jsonDecode(data) as Map<String, dynamic>;
      } catch (_) {
        return fail(PairingFailure.protocol);
      }
      switch (json['type']) {
        case 'challenge':
          return; // The normal connection handshake; pairing does not use it.
        case 'pairChallenge':
          if (challenged) return fail(PairingFailure.protocol);
          challenged = true;
          final hostIdentity = host = PairingIdentity.fromMessage(json);
          final share = json['share'];
          final confirm = json['confirm'];
          if (hostIdentity == null || share is! String || confirm is! String) return fail(PairingFailure.protocol);
          unawaited(() async {
            final Spake2Result finished;
            final List<int> hostConfirmation;
            try {
              hostConfirmation = base64Decode(confirm);
              finished = await Spake2InBackground.finish(
                spake,
                base64Decode(share),
                clientIdentity: me.encode(),
                hostIdentity: hostIdentity.encode(),
              );
            } catch (e) {
              return fail(PairingFailure.protocol, e.toString());
            }
            if (completer.isCompleted) return;
            if (!finished.verifyPeer(hostConfirmation)) {
              channel!.sink.add(jsonEncode({'type': 'pairAbort'}));
              return fail(PairingFailure.wrongCode);
            }
            result = finished;
            channel!.sink.add(jsonEncode({'type': 'pairConfirm', 'confirm': base64Encode(finished.confirmation)}));
          }());
        case 'paired':
          if (host == null || result == null) return fail(PairingFailure.protocol);
          if (!completer.isCompleted) {
            completer.complete(
              PairedDevice(
                id: PairedDeviceStore.randomId(),
                peerDeviceId: host!.deviceId,
                name: host!.name,
                platform: host!.platform,
                secret: result!.sharedKey,
                pairedAt: DateTime.now(),
              ),
            );
          }
        case 'pairFailed':
          final reason = PairingFailure.values.asNameMap()[json['reason']] ?? PairingFailure.protocol;
          fail(reason);
      }
    },
    onError: (Object e) => fail(PairingFailure.network, e.toString()),
    onDone: () => fail(PairingFailure.network, 'closed'),
  );

  channel.sink.add(
    jsonEncode({'type': 'pair', 'v': pairingProtocolVersion, ...me.toMessage(), 'share': base64Encode(spake.message)}),
  );

  try {
    return await completer.future.timeout(
      timeout,
      onTimeout: () => throw const PairingException(PairingFailure.timedOut),
    );
  } finally {
    await sub.cancel();
    try {
      await channel.sink.close();
    } catch (_) {}
  }
}
