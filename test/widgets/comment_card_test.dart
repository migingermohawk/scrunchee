import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/widgets/bottom_sheet_header.dart';
import 'package:scrunchee/widgets/comment_card.dart';
import 'package:scrunchee/widgets/comment_source_badge.dart';

Widget _wrap(Widget child) => TranslationProvider(
  child: MaterialApp(
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  final comment = CommentView(
    heading: 'Sam',
    content: 'Loved the ending.',
    aboutTitle: 'Arrival',
    ratingLabel: '9/10',
    source: CommentSource.trakt,
    isFriend: true,
    createdAt: DateTime.utc(2026, 11, 1),
  );

  testWidgets('a rail card shows who, the rating, what it is about, the badges and the text', (tester) async {
    await tester.pumpWidget(_wrap(CommentCard.rail(comment, width: 280, height: 170)));
    expect(find.text('Sam'), findsOneWidget);
    expect(find.text('9/10'), findsOneWidget);
    expect(find.textContaining('Arrival'), findsOneWidget);
    expect(find.byType(CommentSourceBadge), findsOneWidget);
    expect(find.byType(FriendBadge), findsOneWidget);
    expect(find.text('Loved the ending.'), findsOneWidget);
  });

  testWidgets('a spoiler is hidden in a card and shown in the sheet only when asked', (tester) async {
    final spoiler = CommentView(heading: 'Sam', content: 'He was the ghost.', isSpoiler: true);
    await tester.pumpWidget(_wrap(CommentCard.row(spoiler)));
    expect(find.text('He was the ghost.'), findsNothing);
    expect(find.text(t.trakt.spoilerWarning), findsOneWidget);

    await tester.pumpWidget(_wrap(SizedBox(height: 600, child: CommentSheet(comment: spoiler))));
    expect(find.text('He was the ghost.'), findsNothing);
    await tester.tap(find.text(t.trakt.spoilerWarning));
    await tester.pump();
    expect(find.text('He was the ghost.'), findsOneWidget);
  });

  testWidgets('a row can lead with a poster instead of an avatar, and a sheet shows its extras', (tester) async {
    final onProfile = CommentView(
      heading: 'Arrival',
      content: 'Great.',
      leading: const SizedBox(key: Key('poster')),
    );
    await tester.pumpWidget(_wrap(CommentCard.row(onProfile, maxLines: 2)));
    expect(find.byKey(const Key('poster')), findsOneWidget);
    expect(find.byType(CommentAvatar), findsNothing);

    await tester.pumpWidget(
      _wrap(
        SizedBox(
          height: 600,
          child: CommentSheet(comment: comment, extras: const [Text('Open title')]),
        ),
      ),
    );
    expect(find.text('Open title'), findsOneWidget);
  });

  // UI-10 polish.
  UnifiedComment unified(CommentSource source, String name) => UnifiedComment(
    source: source,
    id: '1',
    displayName: name,
    content: 'Good.',
    isSpoiler: false,
    createdAt: DateTime.utc(2026, 11, 1),
  );

  test('a TMDB reviewer with a generated name shows as "TMDB user"', () {
    expect(commentAuthorName(unified(CommentSource.tmdb, 'tmdb12345678')), t.social.tmdbUser);
    expect(commentAuthorName(unified(CommentSource.tmdb, 'TMDB42')), t.social.tmdbUser);
    expect(commentAuthorName(unified(CommentSource.tmdb, 'Sam')), 'Sam');
    expect(commentAuthorName(unified(CommentSource.tmdb, 'tmdbfan')), 'tmdbfan');
    expect(commentAuthorName(unified(CommentSource.trakt, 'tmdb123')), 'tmdb123', reason: 'only TMDB generates these');
    expect(commentViewOf(unified(CommentSource.tmdb, 'tmdb99')).heading, t.social.tmdbUser);
  });

  testWidgets('the sheet has a generic header, so the author is named once, and "On" is capitalised', (tester) async {
    await tester.pumpWidget(_wrap(SizedBox(height: 600, child: CommentSheet(comment: comment))));
    expect(find.descendant(of: find.byType(BottomSheetHeader), matching: find.text(t.social.comment)), findsOneWidget);
    expect(find.text('Sam'), findsOneWidget);
    expect(find.textContaining('On Arrival'), findsOneWidget);
  });

  testWidgets('an avatar keeps the person icon under the picture, so a failed picture still shows it', (tester) async {
    await tester.pumpWidget(_wrap(const CommentAvatar(url: 'https://example.invalid/a.jpg', diameter: 40)));
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.foregroundImage, isNotNull);
    expect(avatar.backgroundImage, isNull);
    expect((avatar.child as AppIcon?)?.icon, Symbols.person_rounded);
    await tester.pumpWidget(_wrap(const CommentAvatar(url: null, diameter: 40)));
    expect((tester.widget<CircleAvatar>(find.byType(CircleAvatar)).child as AppIcon?)?.icon, Symbols.person_rounded);
  });

  testWidgets('a hidden spoiler says "select to reveal" for a remote or keyboard', (tester) async {
    final spoiler = CommentView(heading: 'Sam', content: 'He was the ghost.', isSpoiler: true);
    await tester.pumpWidget(InputModeTracker(child: _wrap(CommentCard.row(spoiler))));
    expect(find.text(t.trakt.spoilerWarning), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text(t.trakt.spoilerWarningSelect), findsOneWidget);
    expect(find.text(t.trakt.spoilerWarning), findsNothing);
  });
}
