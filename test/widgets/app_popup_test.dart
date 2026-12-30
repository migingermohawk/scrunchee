import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/focus/input_mode_tracker.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/utils/dialogs.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/app_menu.dart';
import 'package:scrunchee/widgets/app_popup.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';

import '../test_helpers/prefs.dart';

/// BACKLOG-AA40: every popup goes through one helper — a bottom sheet on
/// mobile, a centred panel on TV and desktop — which owns D-pad focus
/// (starts inside, stays inside) and Back.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() {
    TvDetectionService.debugSetTVOverride(null);
    PlatformDetector.debugSetIsDesktopOSOverride(null);
  });

  final behindFocus = FocusNode(debugLabel: 'behind');

  late BuildContext screenContext;
  late void Function(BuildContext context) opener;

  /// Opens the popup from the screen — directly, since a tap under the
  /// TV override doesn't reach the button in a test.
  Future<void> open(WidgetTester tester) async {
    opener(screenContext);
    await tester.pumpAndSettle();
  }

  Widget app(void Function(BuildContext context) onOpen, {bool withSheetHost = false}) {
    opener = onOpen;
    Widget screen = Builder(
      builder: (context) {
        screenContext = context;
        return Column(
          children: [TextButton(focusNode: behindFocus, onPressed: () => onOpen(context), child: const Text('open'))],
        );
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

  Future<void> enterKeyboardMode(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
  }

  Widget confirmBody(BuildContext context) => AppPopupContent(
    title: const Text('Title'),
    content: const Text('Body'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, 'a'), child: const Text('First')),
      TextButton(onPressed: () => Navigator.pop(context, 'b'), child: const Text('Second')),
    ],
  );

  testWidgets('TV: a centred panel, D-pad focus starts inside on the first button', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    await tester.pumpWidget(app((context) => showAppPopup<String>(context: context, builder: confirmBody)));
    await enterKeyboardMode(tester);
    behindFocus.requestFocus();
    await tester.pump();

    await open(tester);

    expect(appPopupPlacement, PopupPlacement.panel);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Title'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNot(behindFocus));
    expect(focused?.context?.findAncestorWidgetOfExactType<AppPopupContent>(), isNotNull);
  });

  testWidgets('Back closes the popup and the screen behind gets no D-pad input while it is open', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    String? result = 'unset';
    await tester.pumpWidget(
      app((context) async => result = await showAppPopup<String>(context: context, builder: confirmBody)),
    );
    await enterKeyboardMode(tester);
    await open(tester);

    // Arrow keys move between the popup's own buttons, never back out.
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNot(behindFocus));
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Title'), findsNothing);
    expect(result, isNull);
  });

  testWidgets('mobile: the same popup is a bottom sheet', (tester) async {
    PlatformDetector.debugSetIsDesktopOSOverride(false);
    await tester.pumpWidget(app((context) => showAppPopup<String>(context: context, builder: confirmBody)));
    await open(tester);

    expect(appPopupPlacement, PopupPlacement.sheet);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(find.text('Title'), findsNothing);
  });

  testWidgets('confirm dialog goes through the popup and returns the choice', (tester) async {
    // Desktop: the same centred panel as TV (taps don't land under the
    // TV test override).
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    bool? confirmed;
    await tester.pumpWidget(
      app(
        (context) async =>
            confirmed = await showConfirmDialog(context, title: 'Delete?', message: 'Sure?', confirmText: 'Yes'),
      ),
    );
    await open(tester);
    expect(find.byType(AppPopupContent), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
  });

  testWidgets('a menu on TV/desktop is a centred panel of its items (no anchored popup)', (tester) async {
    // Desktop: the same centred panel as TV (taps don't land under the
    // TV test override).
    PlatformDetector.debugSetIsDesktopOSOverride(true);
    String? picked;
    await tester.pumpWidget(
      app(
        (context) async => picked = await showAppMenu<String>(
          context,
          title: 'Menu',
          entries: const [
            AppMenuItem(value: 'one', label: 'One'),
            AppMenuItem(value: 'two', label: 'Two'),
          ],
          focusFirstItem: true,
        ),
      ),
    );
    await enterKeyboardMode(tester);
    await open(tester);

    expect(find.byType(AppMenuSheet<String>), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    // D-pad: focus starts on the first item; Down, then Select.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, 'two');
  });

  testWidgets('a sheet in a screen with an OverlaySheetHost is centred on TV', (tester) async {
    TvDetectionService.debugSetTVOverride(true);
    await tester.pumpWidget(
      app(
        (context) => OverlaySheetController.showAdaptive<void>(
          context,
          builder: (_) => const SizedBox(width: 300, height: 200, child: Text('Sheet body')),
        ),
        withSheetHost: true,
      ),
    );
    await open(tester);

    final screen = tester.getSize(find.byType(Scaffold).first);
    final body = tester.getCenter(find.text('Sheet body'));
    expect((body.dy - screen.height / 2).abs(), lessThan(40));
  });
}
