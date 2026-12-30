import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/bottom_sheet_header.dart';

void main() {
  testWidgets('back arrow aligns with regular leading icons', (tester) async {
    var backPressed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              BottomSheetHeader(title: 'Back', onBack: () => backPressed = true),
              const BottomSheetHeader(title: 'Icon', icon: Symbols.filter_alt_rounded),
            ],
          ),
        ),
      ),
    );

    final backArrow = find.byWidgetPredicate((widget) => widget is Icon && widget.icon == Symbols.arrow_back_rounded);
    final regularIcon = find.byWidgetPredicate((widget) => widget is Icon && widget.icon == Symbols.filter_alt_rounded);

    expect(backArrow, findsOneWidget);
    expect(regularIcon, findsOneWidget);
    expect(tester.getTopLeft(backArrow).dx, tester.getTopLeft(regularIcon).dx);
    expect(tester.getTopLeft(find.text('Back')).dx, tester.getTopLeft(find.text('Icon')).dx);

    await tester.tapAt(tester.getCenter(backArrow) + const Offset(28, 0));
    expect(backPressed, isTrue);
  });

  group('close button (UI-01)', () {
    final theme = monoTheme(dark: true);

    Color? buttonFill(WidgetTester tester) => tester
        .widget<Material>(find.descendant(of: find.byType(IconButton), matching: find.byType(Material)).first)
        .color;

    Future<void> pump(WidgetTester tester, Widget header) async {
      await tester.pumpWidget(
        InputModeTracker(
          child: MaterialApp(
            theme: theme,
            home: Scaffold(body: Column(children: [header])),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // keyboard mode
      await tester.pump();
    }

    testWidgets('takes the shared accent fill when the remote or keyboard is on it', (tester) async {
      final close = FocusNode(debugLabel: 'close');
      addTearDown(close.dispose);
      await pump(tester, BottomSheetHeader(title: 'Sheet', closeFocusNode: close));
      final accentFill = theme.iconButtonTheme.style!.backgroundColor!.resolve({WidgetState.focused});
      expect(accentFill, isNotNull);
      expect(buttonFill(tester), isNot(accentFill));

      close.requestFocus();
      await tester.pumpAndSettle();
      expect(buttonFill(tester), accentFill);
    });

    testWidgets('is left out of arrow-key traversal by default', (tester) async {
      final close = FocusNode(debugLabel: 'close');
      addTearDown(close.dispose);
      await pump(tester, BottomSheetHeader(title: 'Sheet', closeFocusNode: close));
      expect(close.skipTraversal, isTrue);
    });

    testWidgets('can be reached with the arrow keys when the sheet asks for it', (tester) async {
      final close = FocusNode(debugLabel: 'close');
      addTearDown(close.dispose);
      await pump(tester, BottomSheetHeader(title: 'Sheet', closeFocusNode: close, closeInTraversal: true));
      expect(close.skipTraversal, isFalse);
    });
  });
}
