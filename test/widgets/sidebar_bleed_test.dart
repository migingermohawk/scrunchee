import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/navigation/main_screen_scope.dart';
import 'package:scrunchee/services/navigation_style.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/widgets/sidebar_bleed.dart';

import '../test_helpers/prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  tearDown(() => TvDetectionService.debugSetTVOverride(null));

  // BACKLOG-AA53: Faded only means something if the page runs under the
  // sidebar, so a hero image shows through it as it does on TV.
  Future<double> pumpBleed(WidgetTester tester, {required TargetPlatform platform, double sidebar = 72}) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1000, 600);
    addTearDown(tester.view.reset);
    double? seen;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: Scaffold(
          body: MainScreenFocusScope(
            focusSidebar: () {},
            focusContent: () {},
            isSidebarFocused: false,
            sideNavigationWidth: sidebar,
            foregroundLeft: sidebar,
            // The content box sits to the right of the sidebar.
            child: Padding(
              padding: EdgeInsets.only(left: sidebar),
              child: SidebarBleed(
                child: Builder(
                  builder: (context) {
                    seen = SidebarBleedScope.of(context);
                    return Container(key: const ValueKey('page'), color: Colors.red);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return seen!;
  }

  testWidgets('desktop + Faded: the page is laid out under the sidebar and told how far', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    final bleed = await pumpBleed(tester, platform: TargetPlatform.windows);

    expect(bleed, 72);
    final page = tester.getRect(find.byKey(const ValueKey('page')));
    expect(page.left, 0); // under the sidebar
    expect(page.right, 1000); // and still ends at the window's edge
  });

  testWidgets('desktop + Solid: the page stays to the right of the sidebar', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    await SettingsService.instance.write(SettingsService.navigationStyle, NavigationStyle.solid);
    final bleed = await pumpBleed(tester, platform: TargetPlatform.windows);

    expect(bleed, 0);
    expect(tester.getRect(find.byKey(const ValueKey('page'))).left, 72);
  });

  testWidgets('phone and TV never bleed', (tester) async {
    TvDetectionService.debugSetTVOverride(false);
    expect(await pumpBleed(tester, platform: TargetPlatform.android), 0);

    TvDetectionService.debugSetTVOverride(true);
    expect(await pumpBleed(tester, platform: TargetPlatform.windows), 0);
  });
}
