import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/card_focus_scope.dart';
import 'package:scrunchee/focus/focus_glow_overlay.dart';
import 'package:scrunchee/widgets/media_detail/cast_avatar_card.dart';

/// BACKLOG-Y4 phase 3: the cast-card body shared by media_detail_screen.dart
/// and request_detail_screen.dart's cast rows — the visual card only, not
/// either screen's own row/focus mechanics (left entirely to each caller).
void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('renders name, role, and the avatar builder\'s content', (tester) async {
    await tester.pumpWidget(
      wrap(
        CastAvatarCard(
          size: 80,
          name: 'Tom Holland',
          role: 'Peter Parker',
          avatarBuilder: (context) => const Icon(Icons.person),
        ),
      ),
    );

    expect(find.text('Tom Holland'), findsOneWidget);
    expect(find.text('Peter Parker'), findsOneWidget);
    expect(find.byIcon(Icons.person), findsOneWidget);
  });

  testWidgets('omits the role line entirely when role is null', (tester) async {
    await tester.pumpWidget(
      wrap(CastAvatarCard(size: 80, name: 'Solo Actor', avatarBuilder: (context) => const SizedBox.shrink())),
    );

    expect(find.text('Solo Actor'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget);
  });

  testWidgets('is not wrapped in a GestureDetector when onTap is omitted', (tester) async {
    await tester.pumpWidget(
      wrap(CastAvatarCard(size: 80, name: 'Untappable', avatarBuilder: (context) => const SizedBox.shrink())),
    );

    expect(find.byType(GestureDetector), findsNothing);
  });

  testWidgets('is tappable and fires onTap when provided', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrap(
        Align(
          child: CastAvatarCard(
            size: 80,
            name: 'Tappable',
            avatarBuilder: (context) => const ColoredBox(color: Colors.grey),
            onTap: () => taps++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Tappable'));
    expect(taps, 1);
  });

  testWidgets('delegates its focus border to CardFocusBorder, scoped around the avatar', (tester) async {
    await tester.pumpWidget(
      wrap(CastAvatarCard(size: 80, name: 'Actor', avatarBuilder: (context) => const SizedBox.shrink())),
    );

    expect(find.byType(CardFocusBorder), findsOneWidget);
  });

  testWidgets('the glow is drawn round the picture itself, so it starts at the ring (TV, 2026-11-07)', (tester) async {
    // The picture is smaller than the row slot around it, as on TV (85%).
    await tester.pumpWidget(
      wrap(
        CardFocusScope(
          showFocus: true,
          child: SizedBox(
            width: 100,
            height: 140,
            child: Center(
              child: CastAvatarCard(
                size: 85,
                name: 'Focused',
                avatarBuilder: (context) => const ColoredBox(color: Colors.grey),
              ),
            ),
          ),
        ),
      ),
    );

    final glow = find.byType(FocusGlowOverlay);
    expect(glow, findsOneWidget);
    expect(tester.widget<FocusGlowOverlay>(glow).isFocused, isTrue);
    expect(tester.widget<FocusGlowOverlay>(glow).borderRadius, 85 / 2);
    expect(tester.getSize(glow), const Size(85, 85));
  });
}
