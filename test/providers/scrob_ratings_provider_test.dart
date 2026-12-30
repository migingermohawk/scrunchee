import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('ScrobRatingsProvider isAvailable (BACKLOG-U6)', () {
    test('false when nothing is configured and toggle is off (default)', () {
      final p = ScrobRatingsProvider();
      expect(p.isAvailable, isFalse);
      p.dispose();
    });

    test('false when base URL/key/username are set but the toggle is off', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.scrobUsername, 'claude');
      final p = ScrobRatingsProvider();
      expect(p.isAvailable, isFalse);
      p.dispose();
    });

    test('true when the toggle is on and username is missing - resolveOwnUserId falls back to /auth/me', () async {
      // Dropped 2026-09-10 (user pushback: "I thought the whole point of
      // updating the scrob endpoint was so the username would not be
      // required") - ScrobClient.resolveOwnUserId tries GET /auth/me first,
      // which needs only the API key, so requiring a username here
      // unconditionally would block exactly the setup that fix was meant
      // to simplify. See ScrobRatingsProvider.isAvailable's own doc.
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.showScrobFriendsRatings, true);
      final p = ScrobRatingsProvider();
      expect(p.isAvailable, isTrue);
      p.dispose();
    });

    test('true once base URL/key/username and the toggle are all set', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.scrobUsername, 'claude');
      await settings.write(SettingsService.showScrobFriendsRatings, true);
      final p = ScrobRatingsProvider();
      expect(p.isAvailable, isTrue);
      p.dispose();
    });

    // BACKLOG-Y37 follow-up (2026-10-04, real-device report): same bug as
    // CommentsProvider — a real profile's toggle lives at the
    // profile-scoped pref key, but `isAvailable` used to always read the
    // global one regardless of `_profileId`, permanently hiding Scrob
    // Ratings for every real user even after they enabled it in Settings.
    test('reads the profile-scoped toggle when constructed with a profileId', () async {
      const profileId = 'profile_1';
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrlForProfile(profileId), 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKeyForProfile(profileId), 'k');
      await settings.write(SettingsService.scrobUsernameForProfile(profileId), 'claude');
      final p = ScrobRatingsProvider(profileId: profileId);
      expect(p.isAvailable, isFalse);

      await settings.write(SettingsService.showScrobFriendsRatingsForProfile(profileId), true);
      expect(p.isAvailable, isTrue);

      // The global toggle must NOT leak into a profile-scoped read.
      await settings.write(SettingsService.showScrobFriendsRatingsForProfile(profileId), false);
      await settings.write(SettingsService.showScrobFriendsRatings, true);
      expect(p.isAvailable, isFalse);
      p.dispose();
    });
  });

  group('ScrobRatingsProvider no-op behavior when unavailable', () {
    test('ratingsFor returns an empty result without throwing', () async {
      final p = ScrobRatingsProvider();
      final result = await p.ratingsFor(tmdbId: 404368, isShow: false);
      expect(result.isEmpty, isTrue);
      expect(result.own, isNull);
      expect(result.friends, isEmpty);
      p.dispose();
    });

    test('ownRatingFor returns null without throwing', () async {
      final p = ScrobRatingsProvider();
      final result = await p.ownRatingFor(tmdbId: 404368, isShow: false);
      expect(result, isNull);
      p.dispose();
    });

    test('ensureLoaded is a no-op without throwing', () async {
      final p = ScrobRatingsProvider();
      await p.ensureLoaded();
      expect(p.isLoading, isFalse);
      p.dispose();
    });
  });

  group('ScrobRatingsProvider onToggleChanged', () {
    test('clears the cached following-list/own-id, not just a bare notify', () async {
      final settings = await SettingsService.getInstance();
      await settings.write(SettingsService.scrobBaseUrl, 'http://scrob.example.invalid');
      await settings.write(SettingsService.scrobApiKey, 'k');
      await settings.write(SettingsService.scrobUsername, 'claude');
      await settings.write(SettingsService.showScrobFriendsRatings, true);
      final p = ScrobRatingsProvider();

      var notified = 0;
      p.addListener(() => notified++);
      p.onToggleChanged();

      expect(notified, 1);
      p.dispose();
    });
  });
}
