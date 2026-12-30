import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/fitting_title_text.dart';
import 'package:scrunchee/widgets/media_detail/detail_title_text.dart';

/// BACKLOG-Y4 phase 2: shared by media_detail_screen.dart's _buildDetailTitle
/// and request_detail_screen.dart's three title call sites. No default for
/// color/shadowColor — see the widget's own doc comment for why a silent
/// default would break Discovery's deliberately-plain non-TV titles.
void main() {
  Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('renders via FittingTitleText on the displaySmall tier', (tester) async {
    await tester.pumpWidget(wrap(const DetailTitleText('A Title')));

    expect(find.byType(FittingTitleText), findsOneWidget);
    expect(find.text('A Title'), findsOneWidget);
  });

  testWidgets('no color/shadow given falls back to the theme\'s own displaySmall colour, no shadow', (tester) async {
    await tester.pumpWidget(wrap(const DetailTitleText('A Title')));

    final context = tester.element(find.text('A Title'));
    final themeColor = Theme.of(context).textTheme.displaySmall?.color;
    final text = tester.widget<Text>(find.descendant(of: find.byType(FittingTitleText), matching: find.byType(Text)));
    expect(text.style?.color, themeColor);
    expect(text.style?.shadows, isNull);
  });

  testWidgets('color + shadowBlur given renders both', (tester) async {
    await tester.pumpWidget(
      wrap(const DetailTitleText('A Title', color: Colors.white, shadowBlur: 8, shadowColor: Colors.black)),
    );

    final text = tester.widget<Text>(find.descendant(of: find.byType(FittingTitleText), matching: find.byType(Text)));
    expect(text.style?.color, Colors.white);
    expect(text.style?.shadows, hasLength(1));
    expect(text.style!.shadows!.single.blurRadius, 8);
  });

  testWidgets('fontSize overrides the base displaySmall size', (tester) async {
    await tester.pumpWidget(wrap(const DetailTitleText('A Title', fontSize: 56)));

    final text = tester.widget<Text>(find.descendant(of: find.byType(FittingTitleText), matching: find.byType(Text)));
    expect(text.style?.fontSize, 56);
  });
}
