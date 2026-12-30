import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/widgets/app_popup.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/screens/settings/settings_utils.dart';
import 'package:scrunchee/widgets/focusable_list_tile.dart';
import 'package:scrunchee/utils/platform_detector.dart';

void main() {
  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
  });

  testWidgets('settings text input survives TV keyboard back dismissal', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext hostContext;
    final saved = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    showRegexInputDialog(
      context: hostContext,
      title: 'Regex',
      currentValue: 'abc',
      defaultValue: '.*',
      onSave: (value) async => saved.add(value),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppPopupContent), findsOneWidget);
    expect(find.byKey(const Key('tv_virtual_keyboard_dialog')), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    expect(find.byKey(const Key('tv_virtual_keyboard_dialog')), findsOneWidget);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tv_virtual_keyboard_dialog')), findsNothing);
    expect(find.byType(AppPopupContent), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(AppPopupContent), findsNothing);
    expect(saved, isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Fix this version's reason picker opens with nothing selected; on TV the
  // D-pad must still land in the dialog, not the Home rows behind it.
  testWidgets('selection dialog with no current value focuses the first option in D-pad mode', (tester) async {
    late BuildContext hostContext;
    await tester.pumpWidget(
      InputModeTracker(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    unawaited(
      showSelectionDialog<String?>(
        context: hostContext,
        title: 'Why?',
        options: const [
          DialogOption(value: 'a', title: 'First'),
          DialogOption(value: 'b', title: 'Second'),
        ],
        currentValue: null,
      ),
    );
    await tester.pumpAndSettle();

    final focused = FocusManager.instance.primaryFocus?.context as Element?;
    expect(focused, isNotNull);
    final firstTile = tester.element(find.ancestor(of: find.text('First'), matching: find.byType(FocusableListTile)));
    var insideFirstTile = identical(focused, firstTile);
    focused!.visitAncestorElements((e) {
      if (identical(e, firstTile)) insideFirstTile = true;
      return !insideFirstTile;
    });
    expect(insideFirstTile, isTrue);
  });
}
