import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/mpv/player/player.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/subtitle_live_style.dart';

import '../test_helpers/prefs.dart';

class _RecordingPlayer implements Player {
  final List<(String, String)> calls = [];

  @override
  Future<void> setProperty(String name, String value) async => calls.add((name, value));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SettingsService settings;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    settings = await SettingsService.getInstance();
  });

  group('baseProperties', () {
    test('uses the saved Settings values, with no box style when there is no background', () {
      final props = SubtitleLiveStyle.baseProperties(settings);
      expect(props['sub-font-size'], '38');
      expect(props['sub-color'], '#FFFFFF');
      expect(props['sub-border-size'], '3');
      expect(props['sub-border-color'], '#000000');
      expect(props['sub-back-color'], '#00000000');
      expect(props['sub-pos'], '100');
      expect(props.containsKey('sub-border-style'), isFalse);
      expect(props['sub-ass-video-aspect-override'], '1');
    });

    test('adds the box style when a background opacity is set', () async {
      await settings.write(SettingsService.subtitleBackgroundOpacity, 50);
      final props = SubtitleLiveStyle.baseProperties(settings);
      expect(props['sub-border-style'], 'background-box');
      expect(props['sub-back-color'], '#7F000000');
    });
  });

  group('set', () {
    test('the first change forces the ASS override, later ones do not repeat it', () async {
      final player = _RecordingPlayer();
      final live = SubtitleLiveStyle.of(player);

      await live.set(player, settings, SubtitleStyleField.fontSize, 52);
      await live.set(player, settings, SubtitleStyleField.position, 80);

      expect(player.calls, [('sub-ass-override', 'force'), ('sub-font-size', '52'), ('sub-pos', '80')]);
      expect(live.isActive, isTrue);
      expect(live.isChanged(SubtitleStyleField.fontSize), isTrue);
      expect(live.isChanged(SubtitleStyleField.textColor), isFalse);
      expect(live.fontSize(settings), 52);
      expect(live.textColor(settings), '#FFFFFF');
    });

    test('colours go to the matching mpv properties', () async {
      final player = _RecordingPlayer();
      final live = SubtitleLiveStyle.of(player);
      await live.set(player, settings, SubtitleStyleField.textColor, '#FFFF00');
      await live.set(player, settings, SubtitleStyleField.borderColor, '#404040');
      await live.set(player, settings, SubtitleStyleField.borderSize, 1);
      expect(player.calls.contains(('sub-color', '#FFFF00')), isTrue);
      expect(player.calls.contains(('sub-border-color', '#404040')), isTrue);
      expect(player.calls.contains(('sub-border-size', '1')), isTrue);
    });

    test('background opacity sets the box style on and off', () async {
      final player = _RecordingPlayer();
      final live = SubtitleLiveStyle.of(player);

      await live.set(player, settings, SubtitleStyleField.backgroundOpacity, 50);
      expect(player.calls.contains(('sub-back-color', '#7F000000')), isTrue);
      expect(player.calls.contains(('sub-border-style', 'background-box')), isTrue);

      await live.set(player, settings, SubtitleStyleField.backgroundOpacity, 0);
      expect(player.calls.last, ('sub-border-style', 'outline-and-shadow'));
    });

    test('background colour keeps the current opacity', () async {
      final player = _RecordingPlayer();
      final live = SubtitleLiveStyle.of(player);
      await live.set(player, settings, SubtitleStyleField.backgroundOpacity, 100);
      await live.set(player, settings, SubtitleStyleField.backgroundColor, '#404040');
      expect(player.calls.contains(('sub-back-color', '#FF404040')), isTrue);
    });
  });

  group('reset', () {
    test('does nothing when nothing was changed', () async {
      final player = _RecordingPlayer();
      await SubtitleLiveStyle.of(player).reset(player, settings);
      expect(player.calls, isEmpty);
    });

    test('puts the saved Settings values back, including the ASS override', () async {
      final player = _RecordingPlayer();
      final live = SubtitleLiveStyle.of(player);
      await live.set(player, settings, SubtitleStyleField.fontSize, 70);
      player.calls.clear();

      await live.reset(player, settings);

      expect(live.isActive, isFalse);
      expect(live.fontSize(settings), 38);
      expect(player.calls.contains(('sub-font-size', '38')), isTrue);
      expect(player.calls.contains(('sub-ass-override', settings.read(SettingsService.subAssOverride).name)), isTrue);
      expect(player.calls.last, ('sub-border-style', 'outline-and-shadow'));
    });

    test('keeps the box style when the saved settings have a background', () async {
      await settings.write(SettingsService.subtitleBackgroundOpacity, 25);
      final player = _RecordingPlayer();
      final live = SubtitleLiveStyle.of(player);
      await live.set(player, settings, SubtitleStyleField.backgroundOpacity, 0);
      player.calls.clear();

      await live.reset(player, settings);

      expect(player.calls.contains(('sub-border-style', 'background-box')), isTrue);
      expect(player.calls.contains(('sub-border-style', 'outline-and-shadow')), isFalse);
    });
  });

  test('each player has its own live style', () {
    final a = _RecordingPlayer();
    final b = _RecordingPlayer();
    expect(identical(SubtitleLiveStyle.of(a), SubtitleLiveStyle.of(a)), isTrue);
    expect(identical(SubtitleLiveStyle.of(a), SubtitleLiveStyle.of(b)), isFalse);
  });
}
