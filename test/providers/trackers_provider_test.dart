import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/providers/trackers_provider.dart';
import 'package:scrunchee/services/base_shared_preferences_service.dart';
import 'package:scrunchee/services/trackers/tracker_account_store.dart';
import 'package:scrunchee/services/trackers/tracker_constants.dart';
import 'package:scrunchee/services/trackers/tracker_session.dart';

import '../test_helpers/prefs.dart';

final _simklStore = trackerAccountStore(TrackerService.simkl);

TrackerSession _simkl({String? username}) => TrackerSession(
  accessToken: 'simkl-at',
  createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
  username: username,
);

void main() {
  setUp(resetSharedPreferencesForTest);

  group('TrackersProvider', () {
    test('starts with all trackers disconnected', () {
      final p = TrackersProvider();
      expect(p.simkl, isNull);
      expect(p.isSimklConnected, isFalse);
      expect(p.simklUsername, isNull);
      expect(p.isConnecting(TrackerService.simkl), isFalse);
      p.dispose();
    });

    test('onActiveProfileChanged loads sessions from per-profile stores', () async {
      const uuid = 'profile-1';
      await _simklStore.save(uuid, _simkl(username: 'carol'));

      // Reset cached singletons so the provider reads fresh prefs state.
      BaseSharedPreferencesService.resetForTesting();

      final p = TrackersProvider();
      var notified = 0;
      p.addListener(() => notified++);

      await p.onActiveProfileChanged(uuid);
      expect(p.isSimklConnected, isTrue);
      expect(p.simklUsername, 'carol');
      expect(notified, greaterThanOrEqualTo(1));

      p.dispose();
    });

    test('onActiveProfileChanged switching to empty profile clears the session', () async {
      const uuid = 'profile-1';
      await _simklStore.save(uuid, _simkl(username: 'carol'));
      BaseSharedPreferencesService.resetForTesting();

      final p = TrackersProvider();
      await p.onActiveProfileChanged(uuid);
      expect(p.isSimklConnected, isTrue);

      await p.onActiveProfileChanged('other-profile');
      expect(p.isSimklConnected, isFalse);

      p.dispose();
    });

    test('onActiveProfileChanged with no stored session leaves it disconnected', () async {
      const uuid = 'profile-2';
      BaseSharedPreferencesService.resetForTesting();

      final p = TrackersProvider();
      await p.onActiveProfileChanged(uuid);
      expect(p.isSimklConnected, isFalse);
      p.dispose();
    });

    test('disconnectSimkl clears stored session and notifies', () async {
      const uuid = 'profile-3';
      await _simklStore.save(uuid, _simkl(username: 'carol'));
      BaseSharedPreferencesService.resetForTesting();

      final p = TrackersProvider();
      await p.onActiveProfileChanged(uuid);
      expect(p.isSimklConnected, isTrue);

      var notified = 0;
      p.addListener(() => notified++);

      await p.disconnectSimkl();
      expect(p.isSimklConnected, isFalse);
      expect(p.simkl, isNull);
      // _clearAndRebind notifies once.
      expect(notified, 1);

      // Persistence is cleared too.
      expect(await _simklStore.load(uuid), isNull);

      p.dispose();
    });

    test('disconnect during an in-flight profile load keeps the session cleared', () async {
      const uuid = 'profile-race';
      await _simklStore.save(uuid, _simkl(username: 'carol'));
      BaseSharedPreferencesService.resetForTesting();

      final p = TrackersProvider();
      // Start the load, then disconnect before it resolves.
      final load = p.onActiveProfileChanged(uuid);
      await p.disconnectSimkl();
      await load;

      // The racing load must not resurrect the cleared session.
      expect(p.isSimklConnected, isFalse);
      expect(await _simklStore.load(uuid), isNull);

      p.dispose();
    });

    test('disconnectSimkl on a profile with no session is safe', () async {
      final p = TrackersProvider();
      // No `onActiveProfileChanged` — uuid is empty (global slot).
      // disconnectSimkl just clears the (already absent) entry and rebinds.
      await p.disconnectSimkl();
      expect(p.isSimklConnected, isFalse);
      p.dispose();
    });

    test('cancelConnect is a no-op when not connecting', () {
      final p = TrackersProvider();
      expect(() => p.cancelConnect(), returnsNormally);
      expect(p.isConnecting(TrackerService.simkl), isFalse);
      p.dispose();
    });

    test('safeNotifyListeners after dispose is a no-op', () async {
      final p = TrackersProvider();
      p.dispose();
      // Post-dispose rebind should not throw.
      await p.onActiveProfileChanged('any-uuid');
    });
  });
}
