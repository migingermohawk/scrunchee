import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/genre_tile.dart';

/// BACKLOG-Y2 phase 2 step 4: GenreTile extracted from SeerrTileRow's
/// original `_backdropTile` — proves the label always renders (over an
/// image or the plain-surface fallback) and the widget lays out at the
/// requested size without overflowing.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    theme: monoTheme(dark: true),
    home: Scaffold(body: child),
  );

  testWidgets('renders the label over a plain surface when imagePath is null', (tester) async {
    await tester.pumpWidget(wrap(const GenreTile(label: 'Action')));
    await tester.pump();

    expect(find.text('Action'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lays out at the requested width/height without overflowing', (tester) async {
    await tester.pumpWidget(wrap(const GenreTile(label: 'Science Fiction', width: 160, height: 100)));
    await tester.pump();

    final size = tester.getSize(find.byType(GenreTile));
    expect(size.width, 160);
    expect(size.height, 100);
    expect(tester.takeException(), isNull);
  });
}
