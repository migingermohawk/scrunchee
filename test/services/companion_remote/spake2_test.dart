import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/companion_remote/spake2.dart';

void main() {
  final clientId = utf8.encode('phone');
  final hostId = utf8.encode('tv');

  ({Spake2Result client, Spake2Result host}) run(String clientCode, String hostCode) {
    final client = Spake2.client(clientCode);
    final host = Spake2.host(hostCode);
    return (
      client: client.finish(host.message, clientIdentity: clientId, hostIdentity: hostId),
      host: host.finish(client.message, clientIdentity: clientId, hostIdentity: hostId),
    );
  }

  test('the group is the RFC 3526 2048-bit safe prime with g = 2 of order q', () {
    expect(Spake2.p.bitLength, 2048);
    expect(BigInt.from(3).modPow(Spake2.p - BigInt.one, Spake2.p), BigInt.one);
    expect(Spake2.g.modPow(Spake2.q, Spake2.p), BigInt.one);
  });

  test('the same code gives both sides the same key, and each accepts the other', () {
    final r = run('482913', '482913');
    expect(r.client.sharedKey, r.host.sharedKey);
    expect(r.client.sharedKey, hasLength(32));
    expect(r.host.verifyPeer(r.client.confirmation), isTrue);
    expect(r.client.verifyPeer(r.host.confirmation), isTrue);
  });

  test('SP-22: run in background isolates, the two sides still agree', () async {
    final client = await Spake2InBackground.client('482913');
    final host = await Spake2InBackground.host(
      '482913',
      client.message,
      clientIdentity: utf8.encode('phone'),
      hostIdentity: utf8.encode('tv'),
    );
    final onPhone = await Spake2InBackground.finish(
      client,
      host.message,
      clientIdentity: utf8.encode('phone'),
      hostIdentity: utf8.encode('tv'),
    );
    expect(onPhone.sharedKey, host.result.sharedKey);
    expect(host.result.verifyPeer(onPhone.confirmation), isTrue);
    expect(onPhone.verifyPeer(host.result.confirmation), isTrue);
  });

  test('SP-22: a bad share fails in the background isolate as it does in place', () async {
    await expectLater(
      Spake2InBackground.host(
        '482913',
        List<int>.filled(Spake2.elementLength, 0),
        clientIdentity: [1],
        hostIdentity: [2],
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('a wrong code gives different keys, and both confirmations fail', () {
    final r = run('482913', '482914');
    expect(r.client.sharedKey, isNot(r.host.sharedKey));
    expect(r.host.verifyPeer(r.client.confirmation), isFalse);
    expect(r.client.verifyPeer(r.host.confirmation), isFalse);
  });

  test('changed names are caught: the identities are bound into the confirmation', () {
    final client = Spake2.client('111111');
    final host = Spake2.host('111111');
    final c = client.finish(host.message, clientIdentity: clientId, hostIdentity: hostId);
    final h = host.finish(client.message, clientIdentity: utf8.encode('someone else'), hostIdentity: hostId);
    expect(h.verifyPeer(c.confirmation), isFalse);
  });

  test('every run uses fresh randomness', () {
    expect(Spake2.client('123456').message, isNot(Spake2.client('123456').message));
  });

  test('invalid elements from the other side are rejected', () {
    final host = Spake2.host('123456');
    Uint8List element(BigInt v) {
      final out = Uint8List(Spake2.elementLength);
      var x = v;
      for (var i = out.length - 1; i >= 0; i--) {
        out[i] = (x & BigInt.from(0xff)).toInt();
        x >>= 8;
      }
      return out;
    }

    void rejects(List<int> bytes) =>
        expect(() => host.finish(bytes, clientIdentity: clientId, hostIdentity: hostId), throwsFormatException);

    rejects(element(BigInt.zero));
    rejects(element(BigInt.one));
    rejects(element(Spake2.p - BigInt.one));
    rejects(Uint8List(10));
    // p - 2 is not a quadratic residue mod this p (p ≡ 7 mod 8, so -2 is not), so it is outside the subgroup.
    rejects(element(Spake2.p - BigInt.two));
  });
}
