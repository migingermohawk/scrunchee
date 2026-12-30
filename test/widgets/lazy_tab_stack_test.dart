import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/lazy_tab_stack.dart';

/// SP-03 (BACKLOG-AB14): the main screen builds each tab on its first visit, not all at startup.
class _Page extends StatefulWidget {
  const _Page(this.name, this.log, {super.key});
  final String name;
  final List<String> log;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int taps = 0;

  @override
  void initState() {
    super.initState();
    widget.log.add('init ${widget.name}');
  }

  @override
  Widget build(BuildContext context) => Text('${widget.name} $taps');
}

void main() {
  final log = <String>[];
  final keys = <String, GlobalKey<_PageState>>{};

  setUp(() {
    log.clear();
    keys.clear();
  });

  Widget stack(List<String> tabs, String current) => Directionality(
    textDirection: TextDirection.ltr,
    child: LazyTabStack<String>(
      tabs: tabs,
      current: current,
      builder: (tab) => _Page(tab, log, key: keys.putIfAbsent(tab, () => GlobalKey<_PageState>())),
    ),
  );

  testWidgets('only the tab you start on is built', (tester) async {
    await tester.pumpWidget(stack(['home', 'discovery', 'social'], 'home'));

    expect(log, ['init home']);
    expect(find.text('home 0'), findsOneWidget);
    expect(find.text('discovery 0', skipOffstage: false), findsNothing);
  });

  testWidgets('a tab is built on its first visit and keeps its state afterwards', (tester) async {
    await tester.pumpWidget(stack(['home', 'discovery', 'social'], 'home'));
    await tester.pumpWidget(stack(['home', 'discovery', 'social'], 'discovery'));
    expect(log, ['init home', 'init discovery']);

    keys['discovery']!.currentState!.setState(() => keys['discovery']!.currentState!.taps = 3);
    await tester.pumpWidget(stack(['home', 'discovery', 'social'], 'home'));
    await tester.pumpWidget(stack(['home', 'discovery', 'social'], 'discovery'));

    expect(log, ['init home', 'init discovery'], reason: 'no tab is built twice');
    expect(find.text('discovery 3'), findsOneWidget);
    expect(find.text('social 0', skipOffstage: false), findsNothing);
  });

  testWidgets('a built tab keeps its state when the tab order changes', (tester) async {
    await tester.pumpWidget(stack(['home', 'discovery', 'social'], 'discovery'));
    keys['discovery']!.currentState!.setState(() => keys['discovery']!.currentState!.taps = 2);

    await tester.pumpWidget(stack(['discovery', 'home', 'social'], 'discovery'));

    expect(find.text('discovery 2'), findsOneWidget);
    expect(log, ['init discovery']);
  });

  testWidgets('tabs that are not showing have their tickers off', (tester) async {
    await tester.pumpWidget(stack(['home', 'discovery'], 'home'));
    await tester.pumpWidget(stack(['home', 'discovery'], 'discovery'));

    final homeTicker = tester.widget<TickerMode>(
      find
          .ancestor(
            of: find.text('home 0', skipOffstage: false),
            matching: find.byType(TickerMode, skipOffstage: false),
          )
          .first,
    );
    expect(homeTicker.enabled, isFalse);
  });

  testWidgets('an unknown current tab shows the first one', (tester) async {
    await tester.pumpWidget(stack(['home', 'discovery'], 'gone'));

    expect(find.text('home 0'), findsOneWidget);
    expect(log, ['init home']);
  });
}
