import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_hub.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/hub_row_list.dart';
import 'package:scrunchee/widgets/hub_section.dart';

import '../test_helpers/prefs.dart';

/// SP-01 (BACKLOG-AB14): the shared row engine builds only the rows near the screen, so Home,
/// Discovery and the title pages load the posters you can see first, and a TV box keeps a few
/// rows' pictures in memory instead of every row's.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  MediaHub buildHub(String id, int itemCount) => MediaHub(
    id: id,
    title: 'Hub $id',
    type: 'movie',
    items: List.generate(
      itemCount,
      (i) => MediaItem(id: '${id}_item_$i', backend: MediaBackend.plex, kind: MediaKind.movie, title: '$id $i'),
    ),
  );

  final hubs = [for (var i = 0; i < 10; i++) buildHub('h$i', 3)];

  Widget wrap(Widget child) => TranslationProvider(
    child: MaterialApp(
      theme: monoTheme(dark: true),
      home: Scaffold(body: child),
    ),
  );

  /// Ids of the hubs whose row is built (a [HubSection] exists), in order.
  List<String> builtRows(WidgetTester tester) => [
    for (final section in tester.widgetList<HubSection>(find.byType(HubSection, skipOffstage: false))) section.hub.id,
  ];

  /// The hub id of the row holding focus, if any.
  String? focusedRow(WidgetTester tester) {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null) return null;
    return focusContext.findAncestorWidgetOfExactType<HubSection>()?.hub.id;
  }

  group('TV spotlight', () {
    Future<GlobalKey<HubRowListState>> pumpSpotlight(
      WidgetTester tester, {
      bool Function(MediaHub hub)? hubSkipsFocus,
      Set<String> embedded = const {},
    }) async {
      final key = GlobalKey<HubRowListState>();
      await tester.pumpWidget(
        wrap(
          SizedBox(
            height: 700,
            child: HubRowList(
              key: key,
              hubs: hubs,
              iconForHub: (hub, _) => Icons.movie,
              spotlight: true,
              hubSkipsFocus: hubSkipsFocus,
              embeddedSectionBuilderForHub: (hub) => embedded.contains(hub.id)
                  ? (context, onNavigateUp, onNavigateDown) => Text('embedded ${hub.id}')
                  : null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      key.currentState!.requestFocusAtStart();
      await tester.pumpAndSettle();
      return key;
    }

    testWidgets('builds the active row and two either side', (tester) async {
      await pumpSpotlight(tester);
      expect(builtRows(tester), ['h0', 'h1', 'h2']);

      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(focusedRow(tester), 'h4');
      expect(builtRows(tester), ['h2', 'h3', 'h4', 'h5', 'h6']);
    });

    testWidgets('a row that is no longer built keeps its measured height, so nothing moves', (tester) async {
      await pumpSpotlight(tester);
      ScrollPosition spotlightScroll() => tester
          .widget<SingleChildScrollView>(
            find.descendant(of: find.byType(HubRowList), matching: find.byType(SingleChildScrollView)),
          )
          .controller!
          .position;
      final contentBefore = spotlightScroll().maxScrollExtent;

      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(builtRows(tester), isNot(contains('h0')));
      expect(spotlightScroll().maxScrollExtent, closeTo(contentBefore, 0.5));
    });

    testWidgets('Up walks back through rows that were not built, and focus lands each time', (tester) async {
      await pumpSpotlight(tester);
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(focusedRow(tester), 'h6');
      for (var i = 5; i >= 0; i--) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(focusedRow(tester), 'h$i');
      }
    });

    testWidgets('jumpToHub builds a far row before focusing it', (tester) async {
      final key = await pumpSpotlight(tester);
      expect(builtRows(tester), isNot(contains('h8')));

      key.currentState!.jumpToHub('h8');
      await tester.pumpAndSettle();

      expect(focusedRow(tester), 'h8');
      expect(builtRows(tester), ['h6', 'h7', 'h8', 'h9']);
    });

    testWidgets('hubSkipsFocus still steps over a row, built or not', (tester) async {
      await pumpSpotlight(tester, hubSkipsFocus: (hub) => hub.id == 'h3' || hub.id == 'h4');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(focusedRow(tester), 'h5');
    });

    testWidgets('a row with an embedded section is always built', (tester) async {
      await pumpSpotlight(tester, embedded: {'h9'});
      expect(builtRows(tester), ['h0', 'h1', 'h2', 'h9']);
      expect(find.text('embedded h9', skipOffstage: false), findsOneWidget);
    });
  });

  group('phone and desktop', () {
    testWidgets('only rows near the visible part of the scroll view are built', (tester) async {
      tester.view.physicalSize = const Size(1200, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrap(
          SingleChildScrollView(
            controller: controller,
            child: HubRowList(hubs: hubs, iconForHub: (hub, _) => Icons.movie),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final atTop = builtRows(tester);
      expect(atTop.first, 'h0');
      expect(atTop, isNot(contains('h9')), reason: 'rows far below are not built');
      final contentHeight = controller.position.maxScrollExtent;

      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final atBottom = builtRows(tester);
      expect(atBottom, contains('h9'));
      expect(atBottom, isNot(contains('h1')), reason: 'rows far above are let go');
      expect(controller.position.maxScrollExtent, closeTo(contentHeight, 1), reason: 'nothing changes size');

      controller.jumpTo(0);
      await tester.pumpAndSettle();
      expect(builtRows(tester), atTop);
    });

    testWidgets('a list outside a scroll view builds every row, as before', (tester) async {
      await tester.pumpWidget(
        wrap(
          OverflowBox(
            alignment: Alignment.topLeft,
            maxHeight: double.infinity,
            child: HubRowList(hubs: hubs, iconForHub: (hub, _) => Icons.movie),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(builtRows(tester), [for (final hub in hubs) hub.id]);
    });
  });
}
