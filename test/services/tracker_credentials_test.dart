import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/scrunch_sync_client.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/trackers/device_code_auth_service.dart';
import 'package:scrunchee/services/trackers/simkl/simkl_auth_service.dart';
import 'package:scrunchee/services/trackers/simkl/simkl_constants.dart';
import 'package:scrunchee/services/trakt/trakt_auth_service.dart';
import 'package:scrunchee/services/trakt/trakt_constants.dart';

import '../test_helpers/prefs.dart';

void main() {
  late SettingsService settings;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    settings = await SettingsService.getInstance();
  });

  group('tracker credentials (BACKLOG-AA79)', () {
    test('nothing is built into the app: all empty until provided', () {
      expect(TraktConstants.clientId, isEmpty);
      expect(TraktConstants.clientSecret, isEmpty);
      expect(TraktConstants.isConfigured, isFalse);
      expect(SimklConstants.clientId, isEmpty);
      expect(SimklConstants.isConfigured, isFalse);
    });

    test('values from Settings (or the plugin) are used, trimmed', () async {
      await settings.write(SettingsService.traktClientId, '  id-1 ');
      await settings.write(SettingsService.traktClientSecret, 'secret-1');
      await settings.write(SettingsService.simklClientId, 'simkl-1');

      expect(TraktConstants.clientId, 'id-1');
      expect(TraktConstants.clientSecret, 'secret-1');
      expect(TraktConstants.isConfigured, isTrue);
      expect(TraktConstants.headers()['trakt-api-key'], 'id-1');
      expect(SimklConstants.clientId, 'simkl-1');
      expect(SimklConstants.isConfigured, isTrue);
    });

    test('Trakt needs both the id and the secret', () async {
      await settings.write(SettingsService.traktClientId, 'id-1');
      expect(TraktConstants.isConfigured, isFalse);
    });

    test('signing in without Trakt credentials fails with a clear message, not an HTTP error', () async {
      final auth = TraktAuthService();
      await expectLater(
        auth.createDeviceCode(),
        throwsA(
          isA<DeviceCodeAuthFlowException>().having((e) => e.toString(), 'message', contains('Trakt is not set up')),
        ),
      );
    });

    test('signing in without a Simkl client ID fails with a clear message', () async {
      final auth = SimklAuthService();
      await expectLater(
        auth.createDeviceCode(),
        throwsA(
          isA<DeviceCodeAuthFlowException>().having((e) => e.toString(), 'message', contains('Simkl is not set up')),
        ),
      );
    });

    test('the plugin keys response carries the tracker credentials, empty from an older plugin', () {
      final keys = ScrunchSyncKeys.fromJson({
        'ScrobApiKey': '',
        'TmdbApiKey': '',
        'TraktClientId': 'tid',
        'TraktClientSecret': 'tsec',
        'SimklClientId': 'sid',
      });
      expect(keys.traktClientId, 'tid');
      expect(keys.traktClientSecret, 'tsec');
      expect(keys.simklClientId, 'sid');

      final old = ScrunchSyncKeys.fromJson({'ScrobApiKey': '', 'TmdbApiKey': ''});
      expect(old.traktClientId, isEmpty);
      expect(old.traktClientSecret, isEmpty);
      expect(old.simklClientId, isEmpty);
    });

    test('the plugin keys response carries the Beta source, empty from an older plugin', () {
      expect(
        ScrunchSyncKeys.fromJson({'ScrobApiKey': '', 'TmdbApiKey': '', 'BetaSource': 'forgejo'}).betaSource,
        'forgejo',
      );
      expect(ScrunchSyncKeys.fromJson({'ScrobApiKey': '', 'TmdbApiKey': ''}).betaSource, isEmpty);
    });

    test('the Forgejo update address and token are empty by default', () {
      expect(settings.read(SettingsService.forgejoUpdateBaseUrl), isEmpty);
      expect(settings.read(SettingsService.forgejoUpdateToken), isEmpty);
    });
  });
}
