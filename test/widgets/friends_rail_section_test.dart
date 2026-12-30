import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/scrob/scrob_friend_profile.dart';
import 'package:scrunchee/models/scrob/scrob_rating.dart';
import 'package:scrunchee/models/scrob/scrob_watcher.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/providers/scrob_ratings_provider.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/friends_rail_section.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';
import 'package:scrunchee/widgets/scrob_rating_composer_sheet.dart';

import '../test_helpers/prefs.dart';

class _FakeScrobRatings extends ScrobRatingsProvider {
  final bool available;
  final bool? connected;
  final ScrobRatingsForTitle ratings;
  final List<ScrobWatcher> watchers;

  _FakeScrobRatings({
    this.available = true,
    this.connected,
    this.ratings = const ScrobRatingsForTitle(),
    this.watchers = const [],
  });

  @override
  bool get isAvailable => available;

  @override
  bool get isConnected => connected ?? available;

  @override
  Future<ScrobRatingsForTitle> ratingsFor({required int tmdbId, required bool isShow, int? seasonNumber}) async =>
      ratings;

  @override
  Future<ScrobRating?> ownRatingFor({required int tmdbId, required bool isShow, int? seasonNumber}) async => null;

  @override
  Future<List<ScrobWatcher>> watchersFor({required int tmdbId, required bool isShow}) async => watchers;
}

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> pump(WidgetTester tester, ScrobRatingsProvider provider) async {
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<ScrobRatingsProvider?>.value(
          value: provider,
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(body: FriendsRailSection(ids: const TraktIds(tmdb: 10), isShow: false)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('with friends\' ratings hidden, a connected Scrob still shows your own Rate tile', (tester) async {
    await pump(
      tester,
      _FakeScrobRatings(
        available: false,
        connected: true,
        ratings: ScrobRatingsForTitle(
          friends: [
            ScrobFriendRating(
              profile: const ScrobFriendProfile(id: 2, displayName: 'Ann'),
              rating: ScrobRating(rating: 8.5, ratedAt: DateTime(2026, 10, 1)),
            ),
          ],
        ),
      ),
    );
    expect(find.text(t.trakt.scrobRateAction), findsOneWidget);
    expect(find.text('Ann'), findsNothing, reason: "friends' ratings stay hidden");
  });

  testWidgets('a friend who watched, rated and reviewed is one card, after your own rate tile', (tester) async {
    await pump(
      tester,
      _FakeScrobRatings(
        ratings: ScrobRatingsForTitle(
          friends: [
            ScrobFriendRating(
              profile: const ScrobFriendProfile(id: 2, displayName: 'Ann'),
              rating: ScrobRating(rating: 8.5, review: 'Loved it', ratedAt: DateTime(2026, 10, 1)),
            ),
          ],
        ),
        watchers: [ScrobWatcher(id: 2, displayName: 'Ann', lastWatchedAt: DateTime(2026, 10, 5))],
      ),
    );

    expect(find.text(t.trakt.friendsActivitySectionTitle), findsOneWidget);
    expect(find.text(t.trakt.scrobRateAction), findsOneWidget);
    expect(find.text('Ann'), findsOneWidget);
    expect(find.text('Loved it'), findsOneWidget);
  });

  testWidgets('with scrob unavailable and no friends it draws nothing', (tester) async {
    await pump(tester, _FakeScrobRatings(available: false));
    expect(find.text(t.trakt.friendsActivitySectionTitle), findsNothing);
  });

  testWidgets('tapping the rate tile opens the rating composer (touch, not only D-pad)', (tester) async {
    await pump(tester, _FakeScrobRatings());
    await tester.tap(find.text(t.trakt.scrobRateAction));
    await tester.pumpAndSettle();
    expect(find.byType(ScrobRatingComposerSheet), findsOneWidget);
  });
}
