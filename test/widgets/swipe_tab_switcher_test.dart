import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/swipe_tab_switcher.dart';

void main() {
  Future<List<String>> swipe(WidgetTester tester, TargetPlatform platform, Offset by) async {
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: SwipeTabSwitcher(
          onPrevious: () => calls.add('previous'),
          onNext: () => calls.add('next'),
          child: const SizedBox.expand(key: Key('page')),
        ),
      ),
    );
    await tester.fling(find.byKey(const Key('page')), by, 1000);
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('on a phone, swiping left goes to the next pill', (tester) async {
    expect(await swipe(tester, TargetPlatform.android, const Offset(-300, 0)), ['next']);
  });

  testWidgets('on a phone, swiping right goes to the previous pill', (tester) async {
    expect(await swipe(tester, TargetPlatform.android, const Offset(300, 0)), ['previous']);
  });

  testWidgets('a vertical drag does not switch pills', (tester) async {
    expect(await swipe(tester, TargetPlatform.android, const Offset(0, -300)), isEmpty);
  });

  testWidgets('off on desktop, where trackpad scrolls could switch pills', (tester) async {
    expect(await swipe(tester, TargetPlatform.linux, const Offset(-300, 0)), isEmpty);
  });
}
