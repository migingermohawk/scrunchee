import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';

/// Someone took "UI FPS" in the player's performance overlay for the video's
/// frame rate (BACKLOG-AB40).
void main() {
  for (final locale in AppLocale.values) {
    test('${locale.languageTag}: the interface figure does not read as a frame rate', () async {
      final label = (await locale.build()).performanceOverlay.uiFps;
      expect(label, isNot(contains('FPS')));
      if (locale == AppLocale.en) expect(label, 'App redraws');
    });
  }
}
