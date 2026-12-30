import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/media_context_menu.dart';

void main() {
  Future<BuildContext> contextUnder(WidgetTester tester, Widget Function(Widget child) wrap) async {
    late BuildContext captured;
    await tester.pumpWidget(wrap(Builder(builder: (c) => SizedBox(key: ValueKey(captured = c)))));
    return captured;
  }

  testWidgets('both request lists carry the scope (Server Requests marked as server), elsewhere none', (tester) async {
    final mine = await contextUnder(tester, (c) => RequestMenuScope(child: c));
    expect(RequestMenuScope.allowsCancelRequest(mine), isTrue);
    expect(RequestMenuScope.of(mine), isNotNull);

    final family = await contextUnder(tester, (c) => RequestMenuScope(serverWide: true, child: c));
    expect(RequestMenuScope.allowsCancelRequest(family), isTrue);
    expect(RequestMenuScope.of(family)?.serverWide, isTrue);

    final none = await contextUnder(tester, (c) => c);
    expect(RequestMenuScope.allowsCancelRequest(none), isFalse);
    expect(RequestMenuScope.of(none), isNull);
  });
}
