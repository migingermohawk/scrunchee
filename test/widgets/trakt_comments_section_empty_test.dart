import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/models/trakt/trakt_comment.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/providers/comments_provider.dart';
import 'package:scrunchee/providers/trakt_account_provider.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/trakt_comments_section.dart';

import '../test_helpers/prefs.dart';

class _FakeComments extends CommentsProvider {
  _FakeComments(this.comments);
  final List<UnifiedComment> comments;

  @override
  Future<List<UnifiedComment>> fetchComments({
    required TraktIds ids,
    required bool isShow,
    int? seasonNumber,
    int? episodeNumber,
    int limit = 20,
  }) async => comments;
}

/// UI-08: on TV, a title with no comments shows the Comments heading and one
/// "No comments yet" line, and the section reports nothing to focus so the
/// title page's rail steps over it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  Future<GlobalKey<TraktCommentsSectionState>> pump(WidgetTester tester, List<UnifiedComment> comments) async {
    final key = GlobalKey<TraktCommentsSectionState>();
    final account = TraktAccountProvider();
    addTearDown(account.dispose);
    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<CommentsProvider>.value(value: _FakeComments(comments)),
            ChangeNotifierProvider<TraktAccountProvider>.value(value: account),
          ],
          child: MaterialApp(
            theme: monoTheme(dark: true),
            home: Scaffold(
              body: SingleChildScrollView(
                child: TraktCommentsSection(key: key, ids: const TraktIds(tmdb: 1), isShow: false, title: 'Film'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key;
  }

  testWidgets('TV, no comments: the heading, one line, and nothing to focus', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final key = await pump(tester, const []);

    expect(find.text(t.trakt.commentsSectionTitle), findsOneWidget);
    expect(find.text(t.trakt.commentsEmpty), findsOneWidget);
    expect(find.text(t.messages.noItemsAvailable), findsNothing);
    expect(key.currentState!.hasNothingToFocus, isTrue);
  });

  testWidgets('TV, with comments: something to focus', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    final key = await pump(tester, [
      UnifiedComment(
        source: CommentSource.tmdb,
        id: '1',
        displayName: 'Profile 1',
        content: 'Good.',
        isSpoiler: false,
        createdAt: DateTime.utc(2026, 11, 1),
      ),
    ]);
    expect(find.text(t.trakt.commentsEmpty), findsNothing);
    expect(key.currentState!.hasNothingToFocus, isFalse);
  });

  // UI-28: friends' comments showed both in Following and in the main row.
  group('friends appear once', () {
    UnifiedComment comment(String id, String name, {bool friend = false}) => UnifiedComment(
      source: CommentSource.tmdb,
      id: id,
      displayName: name,
      content: 'Comment by $name.',
      isSpoiler: false,
      createdAt: DateTime.utc(2026, 11, 1),
      isFriend: friend,
    );

    testWidgets('a friend is in Following only; everyone else is in Comments', (tester) async {
      TvDetectionService.debugSetTVOverride(true);
      await pump(tester, [comment('1', 'Profile 2', friend: true), comment('2', 'Profile 3')]);

      expect(find.text(t.trakt.followingSectionTitle), findsOneWidget);
      expect(find.text(t.trakt.commentsSectionTitle), findsOneWidget);
      expect(find.text('Comment by Profile 2.'), findsOneWidget);
      expect(find.text('Comment by Profile 3.'), findsOneWidget);
    });

    testWidgets('only friends commented: just the Following row, no "No comments yet"', (tester) async {
      TvDetectionService.debugSetTVOverride(true);
      final key = await pump(tester, [comment('1', 'Profile 2', friend: true)]);

      expect(find.text(t.trakt.followingSectionTitle), findsOneWidget);
      expect(find.text(t.trakt.commentsSectionTitle), findsNothing);
      expect(find.text(t.trakt.commentsEmpty), findsNothing);
      expect(find.text('Comment by Profile 2.'), findsOneWidget);
      expect(key.currentState!.hasNothingToFocus, isFalse);
    });
  });

  // The row holds five, so without this newer comments in other languages
  // would leave no room for an English one.
  testWidgets('an older English comment comes before newer ones in other languages', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    UnifiedComment trakt(int day, String language) => UnifiedComment.fromTrakt(
      TraktComment(
        id: day,
        parentId: 0,
        createdAt: '2026-01-0${day}T00:00:00.000Z',
        comment: 'Day $day in $language',
        spoiler: false,
        review: false,
        replies: 0,
        likes: 0,
        language: language,
        user: const TraktCommentUser(username: 'user', ids: TraktCommentUserIds()),
      ),
    );
    await pump(tester, [for (var day = 7; day > 1; day--) trakt(day, 'fr'), trakt(1, 'en')]);

    final english = find.text('Day 1 in en');
    expect(english, findsOneWidget);
    expect(tester.getTopLeft(english).dx, lessThan(tester.getTopLeft(find.text('Day 7 in fr')).dx));
  });
}
