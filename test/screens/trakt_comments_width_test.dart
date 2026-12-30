import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/models/comments/unified_comment.dart';
import 'package:scrunchee/models/trakt/trakt_comment.dart';
import 'package:scrunchee/models/trakt/trakt_ids.dart';
import 'package:scrunchee/providers/comments_provider.dart';
import 'package:scrunchee/screens/trakt_comments_screen.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/comment_card.dart';

class _OneComment extends CommentsProvider {
  @override
  Future<List<UnifiedComment>> fetchComments({
    required TraktIds ids,
    required bool isShow,
    int? seasonNumber,
    int? episodeNumber,
    int limit = 20,
  }) async => [
    UnifiedComment.fromTrakt(
      const TraktComment(
        id: 1,
        parentId: 0,
        createdAt: '2026-01-02T00:00:00.000Z',
        comment: 'A comment',
        spoiler: false,
        review: false,
        replies: 0,
        likes: 0,
        user: TraktCommentUser(username: 'u', ids: TraktCommentUserIds()),
      ),
    ),
  ];
}

/// UI-12: the comments list is a centred column on a wide desktop window, the
/// same width as Settings; TV keeps the full width.
void main() {
  Future<Rect> cardRect(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TranslationProvider(
        child: ChangeNotifierProvider<CommentsProvider>(
          create: (_) => _OneComment(),
          child: MaterialApp(
            theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.linux),
            home: const TraktCommentsScreen(ids: TraktIds(trakt: 1), isShow: false, title: 'A film'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.getRect(find.byType(CommentCard));
  }

  testWidgets('2560 wide: the comments sit in a 1024 column in the middle', (tester) async {
    final card = await cardRect(tester, const Size(2560, 1440));
    expect(card.width, lessThanOrEqualTo(1024));
    expect(card.center.dx, closeTo(1280, 1));
  });

  testWidgets('wide window: the sort button in the title bar takes focus without moving the list', (tester) async {
    await cardRect(tester, const Size(1600, 400));
    final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    final button = find.byTooltip(t.trakt.sortComments);
    Focus.of(tester.element(find.descendant(of: button, matching: find.byType(Icon)).first)).requestFocus();
    await tester.pumpAndSettle();
    expect(position.pixels, 0);
    expect(FocusManager.instance.primaryFocus!.rect.overlaps(tester.getRect(button)), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      FocusManager.instance.primaryFocus!.rect.top,
      greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
    );
  });

  testWidgets('on TV the list keeps the full width', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    addTearDown(() => TvDetectionService.debugSetTVOverride(null));
    final card = await cardRect(tester, const Size(1920, 1080));
    expect(card.width, greaterThan(1800));
  });
}
