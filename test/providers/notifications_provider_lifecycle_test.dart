import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/notifications_provider.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  test('the request check stops while the app is in the background and starts again on return', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final seerr = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    addTearDown(seerr.dispose);
    final provider = NotificationsProvider(profileId: null);
    addTearDown(provider.dispose);

    provider.onDependenciesChanged(seerr);
    expect(provider.debugIsPolling, isTrue);

    provider.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(provider.debugIsPolling, isTrue, reason: 'inactive is a brief state, such as a system dialog');

    provider.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(provider.debugIsPolling, isFalse);

    provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(provider.debugIsPolling, isTrue);
  });

  test('coming back before Seerr is known starts no check', () {
    final provider = NotificationsProvider(profileId: null);
    addTearDown(provider.dispose);
    provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(provider.debugIsPolling, isFalse);
  });
}
