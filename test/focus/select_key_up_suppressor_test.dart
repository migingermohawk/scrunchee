import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/dpad_navigator.dart';

KeyEvent _down() => const KeyDownEvent(
  physicalKey: PhysicalKeyboardKey.select,
  logicalKey: LogicalKeyboardKey.select,
  timeStamp: Duration.zero,
);
KeyEvent _up() => const KeyUpEvent(
  physicalKey: PhysicalKeyboardKey.select,
  logicalKey: LogicalKeyboardKey.select,
  timeStamp: Duration.zero,
);

/// The select suppressor swallows only the key-up of a press that is already in progress. Armed
/// with nothing held (a sheet opened by touch, a screen settling after the key went up) it must
/// not swallow the next whole press: that made the TV remote need two presses.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(SelectKeyUpSuppressor.clearSuppression);

  test('armed while no select key is held, it does nothing', () {
    SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
    expect(SelectKeyUpSuppressor.consumeIfSuppressed(_down()), isFalse);
    expect(SelectKeyUpSuppressor.consumeIfSuppressed(_up()), isFalse);
  });

  testWidgets('armed while select is held, it swallows that key-up and nothing after', (tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    expect(SelectKeyUpSuppressor.consumeIfSuppressed(_up()), isTrue, reason: 'the in-flight key-up');
    expect(SelectKeyUpSuppressor.consumeIfSuppressed(_down()), isFalse, reason: 'the next press goes through');
  });

  testWidgets('a lost key-up never leaves it armed for long', (tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
    SelectKeyUpSuppressor.suppressSelectUntilKeyUp();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    await tester.pump(const Duration(seconds: 2));
    expect(SelectKeyUpSuppressor.consumeIfSuppressed(_down()), isFalse);
  });
}
