import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// SPAKE2 (RFC 9382) for pairing two devices with a short code.
///
/// The code is low-entropy (six digits), so it is never used as a key and
/// nothing derived from it alone goes over the network. Each side sends one
/// blinded Diffie-Hellman share; someone who intercepts the exchange learns
/// nothing they can test codes against offline, and an active attacker gets
/// exactly one guess per run. The host rotates its code after every attempt
/// that does not end in a pairing.
///
/// The group is the 2048-bit MODP group 14 (RFC 3526, a safe prime p = 2q + 1
/// with g = 2 generating the subgroup of order q). The blinding elements M and
/// N are hashes squared into that subgroup, so nobody knows their discrete
/// logarithms. Exponents are 256 bits, enough for 128-bit security in a
/// safe-prime group.
class Spake2 {
  Spake2._(this.isClient, this._w, this._x, this._share);

  /// The device that typed the code (A in RFC 9382).
  factory Spake2.client(String code, {Random? random}) => _start(true, code, random);

  /// The device that showed the code (B in RFC 9382).
  factory Spake2.host(String code, {Random? random}) => _start(false, code, random);

  static Spake2 _start(bool isClient, String code, Random? random) {
    final w = _passwordScalar(code);
    final x = _randomExponent(random ?? Random.secure());
    final blind = (isClient ? _m : _n).modPow(w, p);
    final share = (g.modPow(x, p) * blind) % p;
    return Spake2._(isClient, w, x, share);
  }

  static final BigInt p = BigInt.parse(
    'FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74020BBEA63B139B22514A08798E3404DD'
    'EF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7ED'
    'EE386BFB5A899FA5AE9F24117C4B1FE649286651ECE45B3DC2007CB8A163BF0598DA48361C55D39A69163FA8FD24CF5F'
    '83655D23DCA3AD961C62F356208552BB9ED529077096966D670C354E4ABC9804F1746C08CA18217C32905E462E36CE3B'
    'E39E772C180E86039B2783A2EC07A28FB5C55DF06F4C52C9DE2BCBF6955817183995497CEA956AE515D2261898FA0510'
    '15728E5A8AACAA68FFFFFFFFFFFFFFFF',
    radix: 16,
  );
  static final BigInt q = (p - BigInt.one) >> 1;
  static final BigInt g = BigInt.two;

  /// Bytes in an encoded group element.
  static const int elementLength = 256;

  static final BigInt _m = _hashToGroup('scrunchee-spake2-M');
  static final BigInt _n = _hashToGroup('scrunchee-spake2-N');

  final bool isClient;
  final BigInt _w;
  final BigInt _x;
  final BigInt _share;

  /// This side's message to send to the other device.
  Uint8List get message => _encode(_share);

  /// Completes the exchange with the other device's [peerMessage].
  ///
  /// [clientIdentity] and [hostIdentity] bind the names each side shows, so
  /// someone in the middle cannot change them. Throws [FormatException] when
  /// the peer's message is not a valid group element.
  Spake2Result finish(List<int> peerMessage, {required List<int> clientIdentity, required List<int> hostIdentity}) {
    final peer = decodeElement(peerMessage);
    final peerBlind = (isClient ? _n : _m).modPow(_w, p);
    final unblinded = (peer * peerBlind.modInverse(p)) % p;
    final k = unblinded.modPow(_x, p);
    if (k <= BigInt.one) throw const FormatException('Degenerate shared secret');

    final clientShare = isClient ? _share : peer;
    final hostShare = isClient ? peer : _share;
    final transcript = BytesBuilder(copy: false)
      ..add(_lengthPrefixed(clientIdentity))
      ..add(_lengthPrefixed(hostIdentity))
      ..add(_lengthPrefixed(_encode(clientShare)))
      ..add(_lengthPrefixed(_encode(hostShare)))
      ..add(_lengthPrefixed(_encode(k)))
      ..add(_lengthPrefixed(_encodeScalar(_w)));
    final tt = transcript.takeBytes();

    final hash = crypto.sha256.convert(tt).bytes;
    final ke = hash.sublist(0, 16);
    final ka = hash.sublist(16, 32);
    final confirmationKeys = hkdfSha256(ka, info: utf8.encode('ConfirmationKeys'), length: 32);
    final clientConfirmKey = confirmationKeys.sublist(0, 16);
    final hostConfirmKey = confirmationKeys.sublist(16, 32);
    final clientConfirm = crypto.Hmac(crypto.sha256, clientConfirmKey).convert(tt).bytes;
    final hostConfirm = crypto.Hmac(crypto.sha256, hostConfirmKey).convert(tt).bytes;

    return Spake2Result._(
      sharedKey: hkdfSha256(ke, info: utf8.encode('scrunchee-paired-device-v1'), length: 32),
      confirmation: Uint8List.fromList(isClient ? clientConfirm : hostConfirm),
      expectedPeerConfirmation: Uint8List.fromList(isClient ? hostConfirm : clientConfirm),
    );
  }

  /// Decodes and checks an element received from the other device: in range
  /// and in the order-q subgroup, so a crafted value cannot leak anything.
  static BigInt decodeElement(List<int> bytes) {
    if (bytes.length != elementLength) throw const FormatException('Wrong element length');
    var value = BigInt.zero;
    for (final b in bytes) {
      value = (value << 8) | BigInt.from(b);
    }
    if (value <= BigInt.one || value >= p - BigInt.one) throw const FormatException('Element out of range');
    if (value.modPow(q, p) != BigInt.one) throw const FormatException('Element not in the subgroup');
    return value;
  }

  static BigInt _passwordScalar(String code) {
    final digest = crypto.sha512.convert([...utf8.encode('scrunchee-spake2-w'), ..._lengthPrefixed(utf8.encode(code))]);
    return _toBigInt(digest.bytes) % q;
  }

  static BigInt _randomExponent(Random random) {
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final x = _toBigInt(bytes);
    return x == BigInt.zero ? BigInt.one : x;
  }

  static BigInt _hashToGroup(String label) {
    final expanded = <int>[];
    for (var counter = 0; expanded.length < elementLength + 64; counter++) {
      expanded.addAll(crypto.sha512.convert([...utf8.encode(label), counter]).bytes);
    }
    final h = _toBigInt(expanded) % p;
    return (h * h) % p;
  }

  static BigInt _toBigInt(List<int> bytes) {
    var value = BigInt.zero;
    for (final b in bytes) {
      value = (value << 8) | BigInt.from(b);
    }
    return value;
  }

  static Uint8List _encode(BigInt value) => _fixedBytes(value, elementLength);

  static Uint8List _encodeScalar(BigInt value) => _fixedBytes(value, elementLength);

  static Uint8List _fixedBytes(BigInt value, int length) {
    final out = Uint8List(length);
    var v = value;
    for (var i = length - 1; i >= 0; i--) {
      out[i] = (v & BigInt.from(0xff)).toInt();
      v = v >> 8;
    }
    return out;
  }

  static Uint8List _lengthPrefixed(List<int> bytes) {
    final out = Uint8List(8 + bytes.length);
    final view = ByteData.sublistView(out);
    view.setUint32(0, 0);
    view.setUint32(4, bytes.length);
    out.setAll(8, bytes);
    return out;
  }
}

/// What both sides know after a run of [Spake2].
class Spake2Result {
  Spake2Result._({required this.sharedKey, required this.confirmation, required Uint8List expectedPeerConfirmation})
    : _expectedPeerConfirmation = expectedPeerConfirmation;

  /// The long-term key the two devices keep. Only valid once the other side's
  /// confirmation has been checked with [verifyPeer].
  final Uint8List sharedKey;

  /// This side's confirmation, to send to the other device.
  final Uint8List confirmation;

  final Uint8List _expectedPeerConfirmation;

  /// Whether the other device used the same code (constant time).
  bool verifyPeer(List<int> peerConfirmation) {
    if (peerConfirmation.length != _expectedPeerConfirmation.length) return false;
    var diff = 0;
    for (var i = 0; i < peerConfirmation.length; i++) {
      diff |= peerConfirmation[i] ^ _expectedPeerConfirmation[i];
    }
    return diff == 0;
  }
}

/// HKDF-SHA256 (RFC 5869) with an empty salt, for up to 32 bytes of output.
Uint8List hkdfSha256(List<int> ikm, {required List<int> info, int length = 32, List<int> salt = const []}) {
  assert(length <= 32);
  final prk = crypto.Hmac(crypto.sha256, salt.isEmpty ? List<int>.filled(32, 0) : salt).convert(ikm).bytes;
  final okm = crypto.Hmac(crypto.sha256, prk).convert([...info, 1]).bytes;
  return Uint8List.fromList(okm.sublist(0, length));
}

/// SP-22: [Spake2]'s maths (a few 2048-bit powers) takes 10–40 ms on a
/// desktop and an estimated 100–300 ms on a TV box, so the app runs it in a
/// background isolate instead of on the thread that draws the screen.
abstract final class Spake2InBackground {
  /// [Spake2.client], off the UI thread.
  static Future<Spake2> client(String code) => Isolate.run(() => Spake2.client(code));

  /// [Spake2.host] and [Spake2.finish] in one go, off the UI thread: the host
  /// answers as soon as the phone's share arrives.
  static Future<({Uint8List message, Spake2Result result})> host(
    String code,
    List<int> peerMessage, {
    required List<int> clientIdentity,
    required List<int> hostIdentity,
  }) => Isolate.run(() {
    final spake = Spake2.host(code);
    final result = spake.finish(peerMessage, clientIdentity: clientIdentity, hostIdentity: hostIdentity);
    return (message: spake.message, result: result);
  });

  /// [Spake2.finish] for the phone's side, off the UI thread.
  static Future<Spake2Result> finish(
    Spake2 spake,
    List<int> peerMessage, {
    required List<int> clientIdentity,
    required List<int> hostIdentity,
  }) => Isolate.run(() => spake.finish(peerMessage, clientIdentity: clientIdentity, hostIdentity: hostIdentity));
}
