import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/utils/layout_constants.dart';
import 'package:scrunchee/utils/snackbar_helper.dart';

void main() {
  // Real bug (2026-10-15): Flutter defaults `persist` to true for a
  // snackbar with an action, so the Not interested + Undo snackbar ignored
  // its duration and never went away.
  testWidgets('the Undo snackbar goes away on its own', (tester) async {
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: messengerKey,
        home: const Scaffold(body: SizedBox()),
      ),
    );

    showUndoSnackBar(messengerKey.currentState!, 'Hidden from Discovery', undoLabel: 'Undo', onUndo: () {});
    await tester.pumpAndSettle();
    expect(find.text('Hidden from Discovery'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(AppDurations.snackBarLong);
    await tester.pumpAndSettle();
    expect(find.text('Hidden from Discovery'), findsNothing);
  });
}
