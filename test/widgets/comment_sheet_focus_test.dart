import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/focus/focus_ring.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/app_icon.dart';
import 'package:scrunchee/widgets/comment_card.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';

import '../test_helpers/prefs.dart';

/// UI-01 (BACKLOG-AB14): on TV the one comment sheet starts on the comment's
/// text, Up and Down scroll it, the text shows the accent ring, the close
/// button can be reached, and moving back onto the text never jumps the scroll.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    TvDetectionService.debugSetTVOverride(true);
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  final longText = List.filled(80, 'A long review that keeps going well past the bottom of the sheet.').join(' ');

  late BuildContext screenContext;

  Widget app({bool withSheetHost = true}) {
    Widget screen = Builder(
      builder: (context) {
        screenContext = context;
        return const SizedBox.expand();
      },
    );
    if (withSheetHost) screen = OverlaySheetHost(child: screen);
    return TranslationProvider(
      child: InputModeTracker(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: Scaffold(body: screen),
        ),
      ),
    );
  }

  Future<void> openSheet(WidgetTester tester, Widget sheet) async {
    await tester.pumpWidget(app());
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // keyboard (remote) mode
    await tester.pump();
    OverlaySheetController.showAdaptive<void>(screenContext, builder: (_) => sheet);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, {int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
  }

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  ScrollController sheetScroll(WidgetTester tester) => tester
      .widget<SingleChildScrollView>(
        find.descendant(of: find.byType(CommentSheet), matching: find.byType(SingleChildScrollView)),
      )
      .controller!;

  double ringStrengthAround(WidgetTester tester, Finder child) {
    final container = tester.widget<AnimatedContainer>(
      find.ancestor(of: child, matching: find.byType(AnimatedContainer)).first,
    );
    return (container.decoration! as FocusRingDecoration).visible;
  }

  testWidgets('focus starts on the text with its ring, and Down scrolls a long comment', (tester) async {
    await openSheet(
      tester,
      CommentSheet(
        comment: CommentView(heading: 'Profile 1', content: longText),
      ),
    );

    expect(focused(), 'CommentSheetText');
    expect(ringStrengthAround(tester, find.text(longText)), 1);
    expect(sheetScroll(tester).offset, 0);

    await press(tester, LogicalKeyboardKey.arrowDown);
    final afterOne = sheetScroll(tester).offset;
    expect(afterOne, greaterThan(0));
    expect(focused(), 'CommentSheetText');

    await press(tester, LogicalKeyboardKey.arrowDown, times: 30);
    final end = sheetScroll(tester).position.maxScrollExtent;
    expect(sheetScroll(tester).offset, end);
    expect(focused(), 'CommentSheetText');

    // Up scrolls all the way back, then moves onto the close button.
    await press(tester, LogicalKeyboardKey.arrowUp, times: 30);
    expect(sheetScroll(tester).offset, 0);
    final onButton = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<IconButton>();
    expect((onButton?.icon as AppIcon?)?.icon, Symbols.close_rounded);
    expect(ringStrengthAround(tester, find.text(longText)), 0);

    // Down from the close button lands on the text again without jumping to its end.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'CommentSheetText');
    expect(sheetScroll(tester).offset, 0);
  });

  testWidgets('a header action (deleting your own comment) does not take the first focus', (tester) async {
    await openSheet(
      tester,
      CommentSheet(
        comment: CommentView(heading: 'Profile 1', content: longText),
        headerAction: IconButton(
          focusNode: FocusNode(debugLabel: 'delete'),
          onPressed: () {},
          icon: const Icon(Icons.delete),
        ),
      ),
    );
    expect(focused(), 'CommentSheetText');
  });

  testWidgets('Down at the end of the text moves to a button under it, and Up comes back where it was', (tester) async {
    await openSheet(
      tester,
      CommentSheet(
        comment: CommentView(heading: 'Profile 1', content: longText),
        extras: [
          FilledButton(
            focusNode: FocusNode(debugLabel: 'open-title'),
            onPressed: () {},
            child: const Text('Open'),
          ),
        ],
      ),
    );

    await press(tester, LogicalKeyboardKey.arrowDown, times: 30);
    expect(focused(), 'open-title');
    final scrolled = sheetScroll(tester).offset;
    expect(scrolled, greaterThan(0));

    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focused(), 'CommentSheetText');
    expect(sheetScroll(tester).offset, scrolled);
  });

  testWidgets('a short comment: Down goes straight to the button under it', (tester) async {
    await openSheet(
      tester,
      CommentSheet(
        comment: const CommentView(heading: 'Profile 1', content: 'Short.'),
        extras: [
          FilledButton(
            focusNode: FocusNode(debugLabel: 'open-title'),
            onPressed: () {},
            child: const Text('Open'),
          ),
        ],
      ),
    );
    expect(focused(), 'CommentSheetText');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), 'open-title');
  });

  testWidgets('a spoiler: focus starts on "show", and Select reveals the text and moves focus to it', (tester) async {
    await openSheet(
      tester,
      CommentSheet(
        comment: CommentView(heading: 'Profile 1', content: longText, isSpoiler: true),
      ),
    );
    expect(focused(), 'CommentSheetSpoiler');
    expect(find.text(longText), findsNothing);

    await press(tester, LogicalKeyboardKey.enter);
    expect(find.text(longText), findsOneWidget);
    expect(focused(), 'CommentSheetText');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(sheetScroll(tester).offset, greaterThan(0));
  });

  testWidgets('without a sheet host (the popup route), focus also starts on the text', (tester) async {
    await tester.pumpWidget(app(withSheetHost: false));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    OverlaySheetController.showAdaptive<void>(
      screenContext,
      builder: (_) => CommentSheet(
        comment: CommentView(heading: 'Profile 1', content: longText),
        headerAction: IconButton(onPressed: () {}, icon: const Icon(Icons.delete)),
      ),
    );
    await tester.pumpAndSettle();

    expect(focused(), 'CommentSheetText');
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(sheetScroll(tester).offset, greaterThan(0));
  });
}
