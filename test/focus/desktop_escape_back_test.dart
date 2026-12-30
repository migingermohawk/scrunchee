import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/desktop_escape_back.dart';

void main() {
  testWidgets('Escape closes the top page on desktop even when nothing has focus', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) => DesktopEscapeBack(navigatorKey: navigatorKey, child: child!),
        home: const Text('home'),
      ),
    );
    navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('page')));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(find.text('page'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('page'), findsNothing);
    expect(find.text('home'), findsOneWidget);

    // On the first page Escape does nothing (it never closes the app).
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
