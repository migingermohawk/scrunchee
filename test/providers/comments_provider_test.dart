import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/providers/comments_provider.dart';
import 'package:scrunchee/providers/trakt_account_provider.dart';
import 'package:scrunchee/providers/trakt_comments_provider.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

CommentsProvider _providerWithNoTraktAccount() {
  final p = CommentsProvider();
  p.onDependenciesChanged(TraktAccountProvider(), TraktCommentsProvider());
  return p;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  group('CommentsProvider.isAvailable', () {
    test('false when every toggle is off (default)', () {
      final p = _providerWithNoTraktAccount();
      expect(p.isAvailable, isFalse);
    });

    test('true when just showTmdbComments is on', () async {
      await SettingsService.instance.write(SettingsService.showTmdbComments, true);
      final p = _providerWithNoTraktAccount();
      expect(p.isAvailable, isTrue);
    });

    test('true when just showScrobComments is on', () async {
      await SettingsService.instance.write(SettingsService.showScrobComments, true);
      final p = _providerWithNoTraktAccount();
      expect(p.isAvailable, isTrue);
    });

    // BACKLOG-Y37 follow-up (2026-10-04, real-device report): a real
    // profile's toggle lives at the profile-scoped pref key
    // (`showTraktCommentsForProfile`, same as `CommentsSettingsScreen`
    // writes) — this provider used to always read the global, profile-less
    // key regardless of `_profileId`, so a toggle flipped on in Settings
    // never actually reached `isAvailable`, permanently hiding Comments for
    // every real (non-null-profileId) user.
    test('reads the profile-scoped toggle when constructed with a profileId', () async {
      const profileId = 'profile_1';
      final p = CommentsProvider(profileId: profileId);
      p.onDependenciesChanged(TraktAccountProvider(), TraktCommentsProvider());
      expect(p.isAvailable, isFalse);

      await SettingsService.instance.write(SettingsService.showTraktCommentsForProfile(profileId), true);
      expect(p.isAvailable, isTrue);

      // The global toggle must NOT leak into a profile-scoped read.
      await SettingsService.instance.write(SettingsService.showTraktCommentsForProfile(profileId), false);
      await SettingsService.instance.write(SettingsService.showTraktComments, true);
      expect(p.isAvailable, isFalse);
    });
  });

  group('CommentsProvider.fetchComments source-skipping', () {
    test('returns empty when every toggle is off', () async {
      final p = _providerWithNoTraktAccount();
      final result = await p.fetchComments(ids: const TraktIds(tmdb: 1), isShow: false);
      expect(result, isEmpty);
    });

    test('skips TMDB when the toggle is on but no API key is configured', () async {
      await SettingsService.instance.write(SettingsService.showTmdbComments, true);
      final p = _providerWithNoTraktAccount();
      final result = await p.fetchComments(ids: const TraktIds(tmdb: 1), isShow: false);
      expect(result, isEmpty);
    });

    test('skips scrob when the toggle is on but no base URL/key is configured', () async {
      await SettingsService.instance.write(SettingsService.showScrobComments, true);
      final p = _providerWithNoTraktAccount();
      final result = await p.fetchComments(ids: const TraktIds(tmdb: 1), isShow: false);
      expect(result, isEmpty);
    });

    test('skips TMDB/scrob entirely when the item has no tmdb id', () async {
      await SettingsService.instance.write(SettingsService.showTmdbComments, true);
      await SettingsService.instance.write(SettingsService.tmdbApiKey, 'key');
      await SettingsService.instance.write(SettingsService.showScrobComments, true);
      await SettingsService.instance.write(SettingsService.scrobBaseUrl, 'http://scrob.example.com');
      await SettingsService.instance.write(SettingsService.scrobApiKey, 'key');
      final p = _providerWithNoTraktAccount();

      // No tmdb id on these ids at all - TMDB/scrob have nothing to key off.
      final result = await p.fetchComments(ids: const TraktIds(imdb: 'tt123'), isShow: false);
      expect(result, isEmpty);
    });

    // BACKLOG-AA7 (2026-10-09, real-device report): the `isAvailable` fix
    // above (2026-10-04) only patched the "should the section render at
    // all" check — this method, which decides which sources to actually
    // query, still read the plain global toggle regardless of `_profileId`.
    // scrob's credentials are already profile-scoped (`_scrobBaseUrl`/
    // `_scrobApiKey` getters), so configuring them per-profile while
    // leaving the matching toggle off per-profile but ON globally proves
    // the fetch gate itself (not just credential resolution) now reads the
    // profile-scoped toggle - the old bug would have reached _fetchScrob
    // here (global toggle true) and attempted a real request against the
    // configured scrob credentials.
    test('does not attempt the scrob fetch when only the global toggle is on, not the profile one', () async {
      const profileId = 'profile_1';
      await SettingsService.instance.write(
        SettingsService.scrobBaseUrlForProfile(profileId),
        'http://scrob.example.com',
      );
      await SettingsService.instance.write(SettingsService.scrobApiKeyForProfile(profileId), 'key');
      await SettingsService.instance.write(SettingsService.showScrobComments, true);
      // showScrobCommentsForProfile(profileId) deliberately left at its
      // default (false).
      final p = CommentsProvider(profileId: profileId);
      p.onDependenciesChanged(TraktAccountProvider(), TraktCommentsProvider());

      final result = await p.fetchComments(ids: const TraktIds(tmdb: 1), isShow: false);
      expect(result, isEmpty);
    });
  });
}
