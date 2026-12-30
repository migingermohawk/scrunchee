import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/navigation/tab_navigator.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

/// Feature 76 (BACKLOG-AB3): a tab's page stack keeps content pages inside the tab while Keep
/// navigation on content pages is on, hands them to the navigator above while it is off, and
/// always sends full-screen pages above.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  final tabKey = GlobalKey<TabNavigatorState>();
  late BuildContext tabContext;

  Future<_Counter> pumpTab(
    WidgetTester tester, {
    _Counter? inTab,
    VoidCallback? onCovered,
    VoidCallback? onUncovered,
  }) async {
    final outer = _Counter();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [outer],
        home: TabNavigator(
          key: tabKey,
          observers: [
            ?inTab,
            TabStackObserver(onCovered: onCovered ?? () {}, onUncovered: onUncovered ?? () {}),
          ],
          onGenerateRoute: (settings) => MaterialPageRoute(
            settings: settings,
            builder: (context) {
              tabContext = context;
              return const Text('tab screen');
            },
          ),
        ),
      ),
    );
    return outer;
  }

  MaterialPageRoute<void> page(String name, [void Function(BuildContext)? onBuild]) => MaterialPageRoute(
    builder: (context) {
      onBuild?.call(context);
      return Text(name);
    },
  );

  testWidgets('on: a page opens in the tab; Back returns to the tab screen', (tester) async {
    final inTab = _Counter();
    final outer = await pumpTab(tester, inTab: inTab);
    final outerBefore = outer.pushes;

    BuildContext? pageContext;
    Navigator.push(tabContext, page('title page', (c) => pageContext = c));
    await tester.pumpAndSettle();
    expect(find.text('title page'), findsOneWidget);
    expect(outer.pushes, outerBefore);
    expect(tabKey.currentState!.hasPages, isTrue);
    expect(isInsideTab(pageContext!), isTrue);

    tabKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('tab screen'), findsOneWidget);
    expect(tabKey.currentState!.hasPages, isFalse);
  });

  testWidgets('off: a page opens over the navigation, as before', (tester) async {
    await SettingsService.instance.write(SettingsService.keepNavOnContentPages, false);
    final outer = await pumpTab(tester);
    final outerBefore = outer.pushes;

    BuildContext? pageContext;
    Navigator.push(tabContext, page('title page', (c) => pageContext = c));
    await tester.pumpAndSettle();
    expect(find.text('title page'), findsOneWidget);
    expect(outer.pushes, outerBefore + 1);
    expect(tabKey.currentState!.hasPages, isFalse);
    expect(isInsideTab(pageContext!), isFalse);
  });

  testWidgets('full-screen pages (the player, sign-in) always go above the tab', (tester) async {
    final outer = await pumpTab(tester);
    final outerBefore = outer.pushes;

    pushFullScreen(tabContext, page('player'));
    await tester.pumpAndSettle();
    expect(find.text('player'), findsOneWidget);
    expect(outer.pushes, outerBefore + 1);
    expect(tabKey.currentState!.hasPages, isFalse);
  });

  testWidgets('isRouteOnTop: false under a page in the tab and under a full-screen page', (tester) async {
    await pumpTab(tester);
    expect(isRouteOnTop(tabContext), isTrue);

    Navigator.push(tabContext, page('title page'));
    await tester.pumpAndSettle();
    expect(isRouteOnTop(tabContext), isFalse);
    tabKey.currentState!.pop();
    await tester.pumpAndSettle();

    pushFullScreen(tabContext, page('player'));
    await tester.pumpAndSettle();
    expect(isRouteOnTop(tabContext), isFalse, reason: "the tab's own route is current, but the player covers it");
  });

  testWidgets('popToFirst closes every page; the stack observer hears covered and uncovered once', (tester) async {
    var covered = 0;
    var uncovered = 0;
    await pumpTab(tester, onCovered: () => covered++, onUncovered: () => uncovered++);

    Navigator.push(tabContext, page('one'));
    await tester.pumpAndSettle();
    Navigator.push(tabContext, page('two'));
    await tester.pumpAndSettle();
    expect(covered, 1);

    tabKey.currentState!.popToFirst();
    await tester.pumpAndSettle();
    expect(find.text('tab screen'), findsOneWidget);
    expect(uncovered, 1);
  });
}

class _Counter extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => pushes++;
}
