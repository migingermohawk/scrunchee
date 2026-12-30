import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/media_detail/detail_pill_chip.dart';

/// BACKLOG-Y3 phase 1: the shape media_detail_screen.dart's
/// `_buildMetadataChip` and request_detail_screen.dart's `_buildAccentPill`
/// both build by hand today, extracted so the two can't silently diverge in
/// the container/text plumbing (colour/size stay per-caller, on purpose).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('renders the label with the given colours', (tester) async {
    await tester.pumpWidget(
      wrap(const DetailPillChip(label: '2024', backgroundColor: Colors.blue, foregroundColor: Colors.white)),
    );

    expect(find.text('2024'), findsOneWidget);
    final text = tester.widget<Text>(find.text('2024'));
    expect(text.style?.color, Colors.white);
  });

  testWidgets('shows a leading widget before the label when given one', (tester) async {
    await tester.pumpWidget(
      wrap(
        const DetailPillChip(
          label: 'Action',
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
          leading: Icon(Icons.star, key: Key('leading-icon')),
        ),
      ),
    );

    expect(find.byKey(const Key('leading-icon')), findsOneWidget);
    expect(find.text('Action'), findsOneWidget);
  });

  testWidgets('is not wrapped in an InkWell when onTap is omitted', (tester) async {
    await tester.pumpWidget(
      wrap(const DetailPillChip(label: 'Drama', backgroundColor: Colors.blue, foregroundColor: Colors.white)),
    );

    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('is tappable and fires onTap when provided', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      wrap(
        DetailPillChip(
          label: 'Sci-Fi',
          backgroundColor: Colors.blue,
          foregroundColor: Colors.white,
          onTap: () => tapped = true,
        ),
      ),
    );

    expect(find.byType(InkWell), findsOneWidget);
    await tester.tap(find.byType(InkWell));
    expect(tapped, isTrue);
  });
}
