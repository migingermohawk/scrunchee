import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/locked_focus_row_controller.dart';

/// BACKLOG-Y2: LockedFocusRowController.handleKeyEvent's Axis.vertical
/// branch, added for Profile's Comments row migration. Horizontal-mode
/// behavior already has real widget-level coverage (hub_section_test.dart,
/// discovery_hub_section_test.dart, genre_tile_row_test.dart,
/// studio_or_network_row_test.dart) since it's wired through
/// HubSection/DiscoveryHubSection/GenreTileRow/StudioOrNetworkRow (all via
/// GenericHubRow) — this is a pure unit test of the controller itself (no
/// widget tree needed) for the new vertical branch, which nothing else
/// currently exercises at the widget level (ProfileScreen has no
/// test-friendly seam to fake its scrob network dependency yet).
void main() {
  KeyDownEvent down(LogicalKeyboardKey key) =>
      KeyDownEvent(physicalKey: PhysicalKeyboardKey.arrowDown, logicalKey: key, timeStamp: Duration.zero);

  test('vertical: Down/Up move the focused index within bounds', () {
    final controller = LockedFocusRowController(hubKey: 'test_vertical_1');
    addTearDown(controller.dispose);
    var changes = 0;

    KeyEventResult handle(LogicalKeyboardKey key) => controller.handleKeyEvent(
      down(key),
      itemCount: 3,
      onChanged: () => changes++,
      axis: LockedFocusRowAxis.vertical,
    );

    expect(controller.focusedIndex, 0);

    expect(handle(LogicalKeyboardKey.arrowDown), KeyEventResult.handled);
    expect(controller.focusedIndex, 1);
    expect(changes, 1);

    expect(handle(LogicalKeyboardKey.arrowDown), KeyEventResult.handled);
    expect(controller.focusedIndex, 2);
    expect(changes, 2);

    expect(handle(LogicalKeyboardKey.arrowUp), KeyEventResult.handled);
    expect(controller.focusedIndex, 1);
    expect(changes, 3);
  });

  test('vertical: Up at index 0 calls onNavigateUp instead of moving', () {
    final controller = LockedFocusRowController(hubKey: 'test_vertical_2');
    addTearDown(controller.dispose);
    var navigateUpCalls = 0;
    var changes = 0;

    final result = controller.handleKeyEvent(
      down(LogicalKeyboardKey.arrowUp),
      itemCount: 3,
      onChanged: () => changes++,
      onNavigateUp: () => navigateUpCalls++,
      axis: LockedFocusRowAxis.vertical,
    );

    expect(result, KeyEventResult.handled);
    expect(navigateUpCalls, 1);
    expect(changes, 0);
    expect(controller.focusedIndex, 0);
  });

  test('vertical: Down at the last index calls onNavigateDown instead of moving', () {
    final controller = LockedFocusRowController(hubKey: 'test_vertical_3');
    addTearDown(controller.dispose);
    var navigateDownCalls = 0;

    // Move to the last index (2 of 0..2) first.
    controller.requestFocusAt(2, itemCount: 3, onChanged: () {});

    final result = controller.handleKeyEvent(
      down(LogicalKeyboardKey.arrowDown),
      itemCount: 3,
      onChanged: () {},
      onNavigateDown: () => navigateDownCalls++,
      axis: LockedFocusRowAxis.vertical,
    );

    expect(result, KeyEventResult.handled);
    expect(navigateDownCalls, 1);
    expect(controller.focusedIndex, 2);
  });

  test('vertical: Left always calls onNavigateToSidebar, regardless of index', () {
    final controller = LockedFocusRowController(hubKey: 'test_vertical_4');
    addTearDown(controller.dispose);
    var sidebarCalls = 0;

    controller.requestFocusAt(1, itemCount: 3, onChanged: () {});

    final result = controller.handleKeyEvent(
      down(LogicalKeyboardKey.arrowLeft),
      itemCount: 3,
      onChanged: () {},
      onNavigateToSidebar: () => sidebarCalls++,
      axis: LockedFocusRowAxis.vertical,
    );

    expect(result, KeyEventResult.handled);
    expect(sidebarCalls, 1);
    // Left doesn't change the index in vertical mode — it's not the
    // index-driving axis here.
    expect(controller.focusedIndex, 1);
  });

  test('vertical: Right is consumed as a no-op (locked — never escapes)', () {
    final controller = LockedFocusRowController(hubKey: 'test_vertical_5');
    addTearDown(controller.dispose);
    var changes = 0;

    final result = controller.handleKeyEvent(
      down(LogicalKeyboardKey.arrowRight),
      itemCount: 3,
      onChanged: () => changes++,
      axis: LockedFocusRowAxis.vertical,
    );

    expect(result, KeyEventResult.handled);
    expect(changes, 0);
    expect(controller.focusedIndex, 0);
  });

  // BACKLOG-Y9 phase 3.3: ported from TvBrowseRail's own mechanism (fixes
  // #1281 — an Apple TV touch gesture delivering a stray extra select).
  group('suppressSelectUntilKeyUp', () {
    KeyDownEvent selectDown() => KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.select,
      logicalKey: LogicalKeyboardKey.select,
      timeStamp: Duration.zero,
    );
    KeyUpEvent selectUp() => KeyUpEvent(
      physicalKey: PhysicalKeyboardKey.select,
      logicalKey: LogicalKeyboardKey.select,
      timeStamp: Duration.zero,
    );

    test('without a gesture signal, swallows select down+up once then resumes normal activation', () {
      final controller = LockedFocusRowController(hubKey: 'suppress_1');
      addTearDown(controller.dispose);
      var activateCalls = 0;
      KeyEventResult handle(KeyEvent event) =>
          controller.handleKeyEvent(event, itemCount: 3, onChanged: () {}, onActivate: () => activateCalls++);

      controller.suppressSelectUntilKeyUp();

      expect(handle(selectDown()), KeyEventResult.handled);
      expect(handle(selectUp()), KeyEventResult.handled);
      expect(activateCalls, 0, reason: 'the suppressed select must not activate');

      // A later, real select still works normally.
      expect(handle(selectDown()), KeyEventResult.handled);
      expect(handle(selectUp()), KeyEventResult.handled);
      expect(activateCalls, 1);
    });

    test('with a gesture signal, suppression also clears when the signal alone goes false (no key event needed)', () {
      final controller = LockedFocusRowController(hubKey: 'suppress_2');
      addTearDown(controller.dispose);
      final gesture = ValueNotifier<bool>(true);
      addTearDown(gesture.dispose);
      var activateCalls = 0;
      KeyEventResult handle(KeyEvent event) =>
          controller.handleKeyEvent(event, itemCount: 3, onChanged: () {}, onActivate: () => activateCalls++);

      controller.suppressSelectUntilKeyUp(gestureSignal: gesture);

      // Backstop path: the finger lifts (gesture goes false) without this
      // widget ever seeing a select key event at all — e.g. the stray
      // select never actually arrived. Suppression still clears on its own.
      gesture.value = false;

      // A later, real select now activates normally — proves suppression
      // was actually lifted, not just coincidentally still swallowing.
      expect(handle(selectDown()), KeyEventResult.handled);
      expect(handle(selectUp()), KeyEventResult.handled);
      expect(activateCalls, 1);
    });

    test('a select key-up always clears suppression, even mid-gesture (swallows exactly one)', () {
      final controller = LockedFocusRowController(hubKey: 'suppress_3');
      addTearDown(controller.dispose);
      final gesture = ValueNotifier<bool>(true);
      addTearDown(gesture.dispose);
      var activateCalls = 0;
      KeyEventResult handle(KeyEvent event) =>
          controller.handleKeyEvent(event, itemCount: 3, onChanged: () {}, onActivate: () => activateCalls++);

      controller.suppressSelectUntilKeyUp(gestureSignal: gesture);

      // The stray select's own down+up is swallowed...
      expect(handle(selectDown()), KeyEventResult.handled);
      expect(handle(selectUp()), KeyEventResult.handled);
      expect(activateCalls, 0);

      // ...and that one key-up is enough to lift suppression, even though
      // the gesture (finger still on the touchpad) hasn't ended yet — a
      // second, later select activates normally.
      expect(handle(selectDown()), KeyEventResult.handled);
      expect(handle(selectUp()), KeyEventResult.handled);
      expect(activateCalls, 1);
    });
  });

  test('default axis is horizontal (no behavior change for existing callers)', () {
    final controller = LockedFocusRowController(hubKey: 'test_default_axis');
    addTearDown(controller.dispose);
    var changes = 0;

    // Right (horizontal's index-driving key) should move the index when no
    // axis is passed at all.
    final result = controller.handleKeyEvent(
      down(LogicalKeyboardKey.arrowRight),
      itemCount: 3,
      onChanged: () => changes++,
    );

    expect(result, KeyEventResult.handled);
    expect(controller.focusedIndex, 1);
    expect(changes, 1);
  });
}
