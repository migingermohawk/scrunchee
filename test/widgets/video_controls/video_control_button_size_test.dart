import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/video_controls/video_control_button.dart';

/// UI-29: the player's buttons are 48×48 on phones and 40×40 elsewhere.
void main() {
  Future<Size> buttonSize(WidgetTester tester, TargetPlatform platform, Size screen) async {
    tester.view.devicePixelRatio = 2.75;
    tester.view.physicalSize = screen * 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true).copyWith(platform: platform),
        home: Scaffold(
          body: Center(
            child: VideoControlButton(icon: Symbols.settings_rounded, tooltip: 'Settings', onPressed: () {}),
          ),
        ),
      ),
    );
    // The button's own surface (its ink and focus fill), not the tap-target padding round it.
    return tester.getSize(find.descendant(of: find.byType(IconButton), matching: find.byType(InkWell)));
  }

  testWidgets('a phone gets 48×48', (tester) async {
    expect(await buttonSize(tester, TargetPlatform.android, const Size(393, 851)), const Size(48, 48));
  });

  testWidgets('a phone on its side still gets 48×48', (tester) async {
    expect(await buttonSize(tester, TargetPlatform.android, const Size(851, 393)), const Size(48, 48));
  });

  testWidgets('desktop keeps 40×40', (tester) async {
    expect(await buttonSize(tester, TargetPlatform.linux, const Size(1920, 1080)), const Size(40, 40));
  });

  testWidgets('a tablet keeps 40×40', (tester) async {
    expect(await buttonSize(tester, TargetPlatform.android, const Size(1280, 800)), const Size(40, 40));
  });
}
