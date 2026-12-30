import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/tv_spotlight_background.dart';

import '../test_helpers/prefs.dart';

/// The TV hero is live-measured to place the rails below it, so its info
/// block must be the same height for every item it reserves space for.
void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  Future<double> heroHeight(WidgetTester tester, MediaItem item) async {
    double? height;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: Scaffold(
            body: TvSpotlightBackground(
              item: item,
              client: null,
              contentTop: 0,
              contentAlignment: Alignment.topLeft,
              compact: true,
              showPrimaryAction: false,
              onContentHeightChanged: (h) => height = h,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return height!;
  }

  testWidgets('a genre tile (no metadata line) measures the same as a title — rails do not jump', (tester) async {
    final title = await heroHeight(
      tester,
      MediaItem(
        id: 'movie',
        backend: MediaBackend.plex,
        kind: MediaKind.movie,
        title: 'A Movie',
        year: 2024,
        summary: 'A description.',
      ),
    );
    final genre = await heroHeight(
      tester,
      MediaItem(
        id: 'genre',
        backend: MediaBackend.plex,
        kind: MediaKind.unknown,
        title: 'Action',
        summary: 'Explosions, chases and fights.',
      ),
    );
    expect(genre, title);
  });
}
