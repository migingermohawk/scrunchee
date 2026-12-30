import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';
import 'package:scrunchee/widgets/video_controls/models/track_controls_state.dart';
import 'package:scrunchee/widgets/video_controls/widgets/track_chapter_controls.dart';

import '../test_helpers/fake_sync_player.dart';
import '../test_helpers/prefs.dart';
import 'package:scrunchee/services/settings_service.dart';

/// Feature 73: the player's button row offers the show or movie page.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<void> pump(WidgetTester tester, TrackControlsState state) async {
    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: Scaffold(
            body: OverlaySheetHost(
              child: TrackChapterControls(
                player: FakeSyncPlayer(),
                chapters: const [],
                chaptersLoaded: true,
                trackControlsState: state,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an episode shows Go to TV show and pressing it calls back', (tester) async {
    var pressed = 0;
    await pump(tester, TrackControlsState(ratingKey: 'ep', onGoToDetails: () => pressed++, goToDetailsIsShow: true));
    final button = find.byTooltip('Go to TV show');
    expect(button, findsOneWidget);
    await tester.tap(button);
    expect(pressed, 1);
  });

  testWidgets('a movie shows Go to movie details', (tester) async {
    await pump(tester, TrackControlsState(ratingKey: 'm', onGoToDetails: () {}));
    expect(find.byTooltip('Go to movie details'), findsOneWidget);
  });

  testWidgets('no button without a destination (live TV, offline)', (tester) async {
    await pump(tester, const TrackControlsState(ratingKey: 'x'));
    expect(find.byTooltip('Go to TV show'), findsNothing);
    expect(find.byTooltip('Go to movie details'), findsNothing);
  });
}
