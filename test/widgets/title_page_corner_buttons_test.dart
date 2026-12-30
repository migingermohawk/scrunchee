import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/app_bar_back_button.dart';
import 'package:scrunchee/widgets/circular_icon_action_button.dart';
import 'package:scrunchee/widgets/title_page_corner_buttons.dart';

/// UI-26: the round buttons in a title page's corner get a near-solid scrim
/// once the page scrolls, so a heading scrolling under them doesn't show
/// through; both round buttons say what they do under the mouse.
void main() {
  final scrim = find.byKey(const Key('title-page-corner-scrim'));

  var cardTaps = 0;

  Future<void> pumpPage(WidgetTester tester, ValueNotifier<double>? offset) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1280, 720);
    addTearDown(tester.view.reset);
    cardTaps = 0;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true).copyWith(platform: TargetPlatform.linux),
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    key: const Key('card'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => cardTaps++,
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: TitlePageCornerButtons(
                    scrollOffset: offset,
                    buttons: [
                      AppBarBackButton(style: BackButtonStyle.circular, onPressed: () {}),
                      CircularIconActionButton(
                        icon: Symbols.arrow_upward_rounded,
                        semanticLabel: 'Up one level',
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double opacity(WidgetTester tester) => tester.widget<AnimatedOpacity>(scrim).opacity;

  testWidgets('no scrim at the top of the page; a full one once it has scrolled', (tester) async {
    final offset = ValueNotifier<double>(0);
    addTearDown(offset.dispose);
    await pumpPage(tester, offset);
    expect(opacity(tester), 0);

    offset.value = 300;
    await tester.pumpAndSettle();
    expect(opacity(tester), 1);
    // The band covers the buttons' whole height, then fades out below them.
    final band = tester.getRect(scrim);
    final buttons = tester.getRect(find.byType(CircularIconActionButton));
    expect(band.top, lessThanOrEqualTo(buttons.top));
    expect(band.bottom, buttons.bottom + TitlePageCornerButtons.fadeHeight);
    expect(band.width, 1280);
    expect(TitlePageCornerButtons.scrimAlpha, greaterThanOrEqualTo(0.9));
  });

  testWidgets('taps on the band reach the page only while the scrim is hidden', (tester) async {
    final offset = ValueNotifier<double>(0);
    addTearDown(offset.dispose);
    await pumpPage(tester, offset);
    final onBand = Offset(900, tester.getCenter(find.byType(CircularIconActionButton)).dy);
    await tester.tapAt(onBand);
    await tester.pumpAndSettle();
    expect(cardTaps, 1);

    // Scrolled: the scrim hides what's under it, and a tap there doesn't open it.
    offset.value = 300;
    await tester.pumpAndSettle();
    await tester.tapAt(onBand);
    await tester.pumpAndSettle();
    expect(cardTaps, 1);
  });

  testWidgets('TV (no scroll offset): no scrim at all', (tester) async {
    await pumpPage(tester, null);
    expect(scrim, findsNothing);
    expect(find.byType(CircularIconActionButton), findsOneWidget);
  });

  testWidgets('both round buttons have a tooltip', (tester) async {
    await pumpPage(tester, null);
    expect(find.byTooltip('Up one level'), findsOneWidget);
    expect(find.byTooltip(t.common.back), findsOneWidget);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(CircularIconActionButton)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Up one level'), findsOneWidget);
  });
}
