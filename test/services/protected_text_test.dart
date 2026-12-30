import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/base_shared_preferences_service.dart';
import 'package:scrunchee/services/companion_remote/companion_remote_server_keys.dart';
import 'package:scrunchee/services/companion_remote/remote_pairing.dart';
import 'package:scrunchee/services/credential_vault.dart';
import 'package:scrunchee/services/protected_text.dart';
import 'package:scrunchee/services/settings_export_service.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/tracker_account_store.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_session.dart';

import '../test_helpers/prefs.dart';

/// Stands in for DPAPI: reversible, marked, and refuses what it didn't seal.
class _FakeProtection implements ProtectionBackend {
  _FakeProtection({this.mark = 7});

  final int mark;

  @override
  List<int> protect(List<int> data) => [mark, for (final b in data) b ^ 0x5a];

  @override
  List<int> unprotect(List<int> data) {
    if (data.isEmpty || data.first != mark) throw StateError('sealed for another user');
    return [for (final b in data.skip(1)) b ^ 0x5a];
  }
}

/// Seals, but what it seals doesn't open again.
class _BrokenProtection implements ProtectionBackend {
  @override
  List<int> protect(List<int> data) => [1, 2, 3];

  @override
  List<int> unprotect(List<int> data) => [9];
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    CredentialVault.resetForTesting();
    ProtectedText.debugBackend = null;
  });

  tearDown(() {
    ProtectedText.debugBackend = null;
    CredentialVault.resetForTesting();
  });

  group('ProtectedText', () {
    test('where nothing seals (Android, Linux), values stay as they are', () {
      expect(ProtectedText.available, isFalse);
      expect(ProtectedText.seal('secret'), 'secret');
      expect(ProtectedText.open('secret'), 'secret');
      expect(ProtectedText.shouldSeal('secret'), isFalse);
    });

    test('on Windows a value is sealed, opens again, and the text is not in it', () {
      ProtectedText.debugBackend = _FakeProtection();
      final sealed = ProtectedText.seal('secret');
      expect(ProtectedText.isSealed(sealed), isTrue);
      expect(sealed, isNot(contains('secret')));
      expect(ProtectedText.open(sealed), 'secret');
      expect(ProtectedText.shouldSeal(sealed), isFalse);
    });

    test('a plain value from an older version still opens and is due for sealing', () {
      ProtectedText.debugBackend = _FakeProtection();
      expect(ProtectedText.open('old-secret'), 'old-secret');
      expect(ProtectedText.shouldSeal('old-secret'), isTrue);
      expect(ProtectedText.shouldSeal(''), isFalse);
    });

    test('a value sealed for another user or computer does not open', () {
      ProtectedText.debugBackend = _FakeProtection(mark: 1);
      final sealed = ProtectedText.seal('secret');
      ProtectedText.debugBackend = _FakeProtection(mark: 2);
      expect(ProtectedText.open(sealed), isNull);
      ProtectedText.debugBackend = null;
      expect(ProtectedText.open(sealed), isNull);
    });

    test('if a sealed value would not open again, the value is kept as it was', () {
      ProtectedText.debugBackend = _BrokenProtection();
      expect(ProtectedText.seal('secret'), 'secret');
    });
  });

  group('SEC-06 on Windows', () {
    test('the vault key an older version saved plain is sealed, and old tokens still open', () async {
      final token = await CredentialVault.protect('server-token');
      final prefs = await BaseSharedPreferencesService.sharedCache();
      final plainKey = prefs.getString('credential_vault_key_v1')!;
      expect(ProtectedText.isSealed(plainKey), isFalse);

      // The app updates on Windows.
      CredentialVault.resetForTesting();
      ProtectedText.debugBackend = _FakeProtection();
      expect(await CredentialVault.reveal(token), 'server-token');

      final stored = prefs.getString('credential_vault_key_v1')!;
      expect(ProtectedText.isSealed(stored), isTrue);
      expect(stored, isNot(contains(plainKey)));
      expect(ProtectedText.open(stored), plainKey);

      // And on the next start.
      CredentialVault.resetForTesting();
      expect(await CredentialVault.reveal(token), 'server-token');
    });

    test('a new vault key is sealed from the start', () async {
      ProtectedText.debugBackend = _FakeProtection();
      final token = await CredentialVault.protect('server-token');
      final prefs = await BaseSharedPreferencesService.sharedCache();
      expect(ProtectedText.isSealed(prefs.getString('credential_vault_key_v1')!), isTrue);
      CredentialVault.resetForTesting();
      expect(await CredentialVault.reveal(token), 'server-token');
    });

    test('a vault key that cannot be opened is kept aside before a new one is made', () async {
      ProtectedText.debugBackend = _FakeProtection(mark: 1);
      await CredentialVault.protect('server-token');
      final prefs = await BaseSharedPreferencesService.sharedCache();
      final unopenable = prefs.getString('credential_vault_key_v1')!;
      CredentialVault.resetForTesting();
      ProtectedText.debugBackend = _FakeProtection(mark: 2);

      await CredentialVault.protect('new-token');
      expect(prefs.getString(CredentialVault.unopenedKeyPref), unopenable);
      expect(prefs.getString('credential_vault_key_v1'), isNot(unopenable));

      // Windows can open the old one again: put it back by hand and the old token opens.
      ProtectedText.debugBackend = _FakeProtection(mark: 1);
      await prefs.setString('credential_vault_key_v1', prefs.getString(CredentialVault.unopenedKeyPref)!);
      CredentialVault.resetForTesting();
      expect(await CredentialVault.reveal(await _protectWithOldKey(unopenable)), 'check');
    });

    test('a second unopenable key does not overwrite the first one kept aside', () async {
      final prefs = await BaseSharedPreferencesService.sharedCache();
      ProtectedText.debugBackend = _FakeProtection(mark: 1);
      await CredentialVault.protect('a');
      final first = prefs.getString('credential_vault_key_v1')!;
      CredentialVault.resetForTesting();
      ProtectedText.debugBackend = _FakeProtection(mark: 2);
      await CredentialVault.protect('b');
      final second = prefs.getString('credential_vault_key_v1')!;
      CredentialVault.resetForTesting();
      ProtectedText.debugBackend = _FakeProtection(mark: 3);
      await CredentialVault.protect('c');

      expect(prefs.getString(CredentialVault.unopenedKeyPref), first);
      final others = prefs.keys.where((k) => k.startsWith('${CredentialVault.unopenedKeyPref}.'));
      expect(others.map(prefs.getString), [second]);
    });

    test('the key kept aside is never exported', () async {
      final prefs = await BaseSharedPreferencesService.sharedCache();
      await prefs.setString(CredentialVault.unopenedKeyPref, 'dpapi:v1:x');
      await prefs.setString('${CredentialVault.unopenedKeyPref}.123', 'dpapi:v1:y');
      final exported = SettingsExportService.buildExportMap(prefs)['prefs'] as Map<String, dynamic>;
      expect(exported.keys.where((k) => k.startsWith('credential_vault_key_v1')), isEmpty);
    });

    test('the Scrob keys and the Trakt client secret are sealed; old plain ones are read, then sealed', () async {
      final settings = SettingsService.instance;
      await settings.write(SettingsService.scrobApiKey, 'scrob-key'); // Plain, as before.
      ProtectedText.debugBackend = _FakeProtection();

      expect(settings.read(SettingsService.scrobApiKey), 'scrob-key');
      await pumpEventQueue();
      final prefs = await BaseSharedPreferencesService.sharedCache();
      expect(ProtectedText.isSealed(prefs.getString('scrob_api_key')!), isTrue);
      expect(settings.read(SettingsService.scrobApiKey), 'scrob-key');

      await settings.write(SettingsService.scrobApiKeyForProfile('profile-1'), 'profile-key');
      expect(ProtectedText.isSealed(prefs.getString('scrob_api_key_profile-1')!), isTrue);
      expect(settings.read(SettingsService.scrobApiKeyForProfile('profile-1')), 'profile-key');

      await settings.write(SettingsService.traktClientSecret, 'trakt-secret');
      expect(prefs.getString('trakt_client_secret'), isNot(contains('trakt-secret')));
      expect(settings.read(SettingsService.traktClientSecret), 'trakt-secret');
      expect(settings.read(SettingsService.scrobApiKeyForProfile('profile-2')), '', reason: 'unset stays empty');
    });

    test('a Trakt sign-in is stored sealed; an older plain one is loaded, then sealed', () async {
      final store = trackerAccountStore(TrackerService.trakt);
      const session = TrackerSession(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
        expiresAt: 4102444800,
        createdAt: 1,
      );
      await store.save('user-1', session); // Plain, as before.
      ProtectedText.debugBackend = _FakeProtection();

      expect((await store.load('user-1'))?.accessToken, 'access-1');
      final prefs = await BaseSharedPreferencesService.sharedCache();
      final stored = prefs.getString('user_user-1_trakt_session')!;
      expect(ProtectedText.isSealed(stored), isTrue);
      expect(stored, isNot(contains('refresh-1')));
      expect((await store.load('user-1'))?.refreshToken, 'refresh-1');

      await store.save('user-1', session.copyWith(accessToken: 'access-2'));
      expect(ProtectedText.isSealed(prefs.getString('user_user-1_trakt_session')!), isTrue);
      expect((await store.load('user-1'))?.accessToken, 'access-2');
    });

    test('a vault key that cannot be opened here is replaced, so new sign-ins still save', () async {
      ProtectedText.debugBackend = _FakeProtection(mark: 1);
      await CredentialVault.protect('server-token');
      CredentialVault.resetForTesting();
      ProtectedText.debugBackend = _FakeProtection(mark: 2); // Another Windows user.

      final fresh = await CredentialVault.protect('new-token');
      CredentialVault.resetForTesting();
      expect(await CredentialVault.reveal(fresh), 'new-token');
    });

    test('a Scrunchee Sync remote key is stored sealed and read back', () async {
      ProtectedText.debugBackend = _FakeProtection();
      final key = base64Encode(List<int>.generate(32, (i) => i));
      await CompanionRemoteServerKeys.store('conn-1', key);

      final stored = SettingsService.instance.read(SettingsService.companionRemoteKeyForConnection('conn-1'));
      expect(ProtectedText.isSealed(stored), isTrue);
      expect(stored, isNot(contains(key)));
      expect(CompanionRemoteServerKeys.read('conn-1'), base64Decode(key));
    });

    test('a remote key an older version saved plain is read, then sealed', () async {
      final key = base64Encode(List<int>.generate(32, (i) => 255 - i));
      final pref = SettingsService.companionRemoteKeyForConnection('conn-1');
      await SettingsService.instance.write(pref, key);
      ProtectedText.debugBackend = _FakeProtection();

      expect(CompanionRemoteServerKeys.read('conn-1'), base64Decode(key));
      await pumpEventQueue();
      expect(ProtectedText.isSealed(SettingsService.instance.read(pref)), isTrue);
      expect(CompanionRemoteServerKeys.read('conn-1'), base64Decode(key));
    });

    test('paired devices are stored sealed; an older plain list is read, then sealed', () async {
      final device = PairedDevice(
        id: 'pairing-1',
        peerDeviceId: 'tv',
        name: 'TV',
        platform: 'Android TV',
        secret: List<int>.filled(32, 9),
        pairedAt: DateTime.utc(2026, 12, 24),
      );
      await PairedDeviceStore.save(device); // Saved plain, as before.
      final pref = SettingsService.companionRemotePairedDevices;
      expect(ProtectedText.isSealed(SettingsService.instance.read(pref)), isFalse);

      ProtectedText.debugBackend = _FakeProtection();
      expect((await PairedDeviceStore.load()).single.secret, List<int>.filled(32, 9));
      expect(ProtectedText.isSealed(SettingsService.instance.read(pref)), isTrue);

      await PairedDeviceStore.remove('pairing-1');
      expect(ProtectedText.isSealed(SettingsService.instance.read(pref)), isTrue);
      expect(await PairedDeviceStore.load(), isEmpty);
    });
  });
}

/// A token protected with the vault key [sealedKey] (as stored), for checking
/// that a key put back by hand still opens what it protected.
Future<String> _protectWithOldKey(String sealedKey) async {
  CredentialVault.resetForTesting();
  final prefs = await BaseSharedPreferencesService.sharedCache();
  await prefs.setString('credential_vault_key_v1', sealedKey);
  final token = await CredentialVault.protect('check');
  CredentialVault.resetForTesting();
  return token;
}
