import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';
import 'base_shared_preferences_service.dart';
import 'protected_text.dart';

/// Encrypts credentials before they are persisted in Drift config/token
/// columns. The database no longer stores raw server tokens; registries
/// decrypt at their boundaries and rewrite legacy plaintext values on read.
///
/// Security model: the key is stored in SharedPreferences. On Windows it is
/// sealed with DPAPI for the signed-in Windows user ([ProtectedText], SEC-06),
/// so a copy of the settings file and the database together no longer gives
/// the tokens away; a key saved plain by an older version is sealed the first
/// time it is read. Elsewhere it stays plain: Android's app sandbox (with
/// backup off) keeps it from other apps, so this is obfuscation-at-rest
/// against casual database inspection/export there.
class CredentialVault {
  CredentialVault._();

  static const String _keyPref = 'credential_vault_key_v1';
  static const String _prefix = 'enc:v1:';
  static final AesGcm _algorithm = AesGcm.with256bits();
  static Future<SecretKey>? _secretKey;

  static bool isProtected(String? value) => value != null && value.startsWith(_prefix);

  static Future<String> protect(String value) async {
    if (value.isEmpty || isProtected(value)) return value;
    final key = await _getSecretKey();
    final box = await _algorithm.encrypt(utf8.encode(value), secretKey: key);
    return '$_prefix${jsonEncode({'n': base64Encode(box.nonce), 'c': base64Encode(box.cipherText), 'm': base64Encode(box.mac.bytes)})}';
  }

  static Future<String> reveal(String value) async {
    if (!isProtected(value)) return value;
    final payload = jsonDecode(value.substring(_prefix.length)) as Map<String, dynamic>;
    final box = SecretBox(
      base64Decode(payload['c'] as String),
      nonce: base64Decode(payload['n'] as String),
      mac: Mac(base64Decode(payload['m'] as String)),
    );
    final clear = await _algorithm.decrypt(box, secretKey: await _getSecretKey());
    return utf8.decode(clear);
  }

  static Future<Map<String, Object?>> protectConnectionConfig(String kind, Map<String, Object?> config) async {
    final copy = Map<String, Object?>.from(config);
    final tokenKey = switch (kind) {
      'plex' => 'accountToken',
      'jellyfin' => 'accessToken',
      _ => null,
    };
    final token = tokenKey == null ? null : copy[tokenKey];
    if (token is String) copy[tokenKey!] = await protect(token);
    if (kind == 'plex') {
      copy['servers'] = await _protectPlexServers(copy['servers']);
    }
    return copy;
  }

  static Future<({Map<String, dynamic> config, bool migrated})> revealConnectionConfig(
    String kind,
    Map<String, dynamic> config,
  ) async {
    final copy = Map<String, dynamic>.from(config);
    final tokenKey = switch (kind) {
      'plex' => 'accountToken',
      'jellyfin' => 'accessToken',
      _ => null,
    };
    var migrated = false;
    final token = tokenKey == null ? null : copy[tokenKey];
    if (token is String && token.isNotEmpty) {
      migrated = !isProtected(token);
      copy[tokenKey!] = await reveal(token);
    }
    if (kind == 'plex') {
      final result = await _revealPlexServers(copy['servers']);
      copy['servers'] = result.servers;
      migrated = migrated || result.migrated;
    }
    return (config: copy, migrated: migrated);
  }

  static Future<Object?> _protectPlexServers(Object? rawServers) async {
    if (rawServers is! List) return rawServers;
    final servers = <Object?>[];
    for (final raw in rawServers) {
      if (raw is! Map) {
        servers.add(raw);
        continue;
      }
      final server = Map<String, Object?>.from(raw);
      final token = server['accessToken'];
      if (token is String) server['accessToken'] = await protect(token);
      servers.add(server);
    }
    return servers;
  }

  static Future<({Object? servers, bool migrated})> _revealPlexServers(Object? rawServers) async {
    if (rawServers is! List) return (servers: rawServers, migrated: false);
    var migrated = false;
    final servers = <Object?>[];
    for (final raw in rawServers) {
      if (raw is! Map) {
        servers.add(raw);
        continue;
      }
      final server = Map<String, dynamic>.from(raw);
      final token = server['accessToken'];
      if (token is String && token.isNotEmpty) {
        migrated = migrated || !isProtected(token);
        server['accessToken'] = await reveal(token);
      }
      servers.add(server);
    }
    return (servers: servers, migrated: migrated);
  }

  /// Where an unopenable key is kept: `credential_vault_key_v1.unopened`, or
  /// with a time added when that already holds another one.
  static Future<String> _keepUnopenedKey(SharedPreferencesWithCache prefs, String stored) async {
    var backup = unopenedKeyPref;
    final existing = prefs.getString(backup);
    if (existing != null && existing != stored) backup = '$backup.${DateTime.now().millisecondsSinceEpoch}';
    if (existing != stored) await prefs.setString(backup, stored);
    return backup;
  }

  /// The setting an unopenable vault key is copied to (never read back).
  static const String unopenedKeyPref = '$_keyPref.unopened';

  /// Forgets the key read so far, so a test can start again.
  @visibleForTesting
  static void resetForTesting() => _secretKey = null;

  static Future<SecretKey> _getSecretKey() {
    return _secretKey ??= () async {
      final prefs = await BaseSharedPreferencesService.sharedCache();
      final stored = prefs.getString(_keyPref);
      if (stored != null && stored.isNotEmpty) {
        final clear = ProtectedText.open(stored);
        if (clear != null) {
          final bytes = base64Decode(clear);
          // SEC-06: a key an older version saved plain is sealed now.
          if (ProtectedText.shouldSeal(stored)) await prefs.setString(_keyPref, ProtectedText.seal(clear));
          return SecretKey(bytes);
        }
        // Kept, never read back by the app: if Windows only failed this once,
        // the key can still be put back by hand and nothing is lost.
        final backup = await _keepUnopenedKey(prefs, stored);
        appLogger.w(
          'CredentialVault: the saved key could not be opened for this Windows user, '
          'so saved sign-ins have to be entered again. The old key is kept in the setting "$backup".',
        );
      }
      final bytes = List<int>.generate(32, (_) => Random.secure().nextInt(256));
      await prefs.setString(_keyPref, ProtectedText.seal(base64Encode(bytes)));
      return SecretKey(bytes);
    }();
  }
}
