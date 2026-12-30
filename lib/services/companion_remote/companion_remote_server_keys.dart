import 'dart:async';
import 'dart:convert';

import '../../utils/log_redaction_manager.dart';
import '../protected_text.dart';
import '../settings_service.dart';

/// The Send to & Remote key Scrunchee Sync gives each signed-in user
/// (Feature 77), kept per server account (connection). Devices signed in as
/// the same user on the same server get the same key, so they find and trust
/// each other without pairing. Another user on the server cannot work it out.
class CompanionRemoteServerKeys {
  CompanionRemoteServerKeys._();

  static final _changes = StreamController<void>.broadcast();

  /// Fires when a server account's key arrives, changes or goes away.
  static Stream<void> get changes => _changes.stream;

  /// The key for [connectionId], or null when that server has no Scrunchee
  /// Sync (or one too old to hand out keys). On Windows the key is kept
  /// sealed for the Windows user (SEC-06); one an older version saved plain
  /// is sealed here.
  static List<int>? read(String connectionId) {
    final settings = SettingsService.instanceOrNull;
    final pref = SettingsService.companionRemoteKeyForConnection(connectionId);
    final stored = settings?.read(pref) ?? '';
    final raw = ProtectedText.open(stored) ?? '';
    if (raw.isEmpty) return null;
    if (ProtectedText.shouldSeal(stored)) unawaited(settings!.write(pref, ProtectedText.seal(raw)));
    try {
      final key = base64Decode(raw);
      return key.length >= 16 ? key : null;
    } catch (_) {
      return null;
    }
  }

  /// Stores what the plugin sent for [connectionId] (empty when it sent none).
  static Future<void> store(String connectionId, String key) async {
    final settings = SettingsService.instanceOrNull ?? await SettingsService.getInstance();
    final pref = SettingsService.companionRemoteKeyForConnection(connectionId);
    final trimmed = key.trim();
    LogRedactionManager.registerToken(trimmed);
    final stored = settings.read(pref);
    final unchanged = ProtectedText.open(stored) == trimmed;
    if (unchanged && !ProtectedText.shouldSeal(stored)) return;
    await settings.write(pref, ProtectedText.seal(trimmed));
    if (!unchanged) _changes.add(null);
  }
}
