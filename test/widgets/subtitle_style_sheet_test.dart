import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/mpv/models.dart';
import 'package:scrunchee/mpv/player/player.dart';
import 'package:scrunchee/mpv/player/player_state.dart';
import 'package:scrunchee/mpv/player/player_streams.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_tokens.dart';
import 'package:scrunchee/utils/platform_detector.dart';
import 'package:scrunchee/services/subtitle_live_style.dart';
import 'package:scrunchee/widgets/video_controls/sheets/video_settings_sheet.dart';

import '../test_helpers/prefs.dart';

const _testTokens = MonoTokens(
  radiusSm: 4,
  radiusMd: 8,
  radiusLg: 20,
  radiusXs: 5,
  groupGap: 2,
  space: 8,
  fast: Duration(milliseconds: 100),
  normal: Duration(milliseconds: 200),
  slow: Duration(milliseconds: 300),
  expressive: Duration(milliseconds: 300),
  bg: Colors.black,
  surface: Color(0xFF111111),
  outline: Color(0xFF333333),
  text: Colors.white,
  textMuted: Color(0xFFAAAAAA),
  splashFactory: NoSplash.splashFactory,
  accent: Colors.white,
);

void main() {
  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
  });

  testWidgets('mpv players get a Subtitle Style item, ExoPlayer does not', (tester) async {
    await _pumpSheet(tester, _FakeMpvPlayer('exoplayer'));
    await tester.scrollUntilVisible(find.text('Subtitle sync'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Subtitle style'), findsNothing);

    final mpv = _FakeMpvPlayer('mpv');
    await _pumpSheet(tester, mpv);
    await tester.scrollUntilVisible(find.text('Subtitle style'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Subtitle style'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
  });

  testWidgets('picking a font size changes mpv, marks the item Changed, and Reset puts it back', (tester) async {
    final player = _FakeMpvPlayer('mpv');
    await _pumpSheet(tester, player);
    await tester.scrollUntilVisible(find.text('Subtitle style'), 300, scrollable: find.byType(Scrollable).first);

    await tester.tap(find.text('Subtitle style'));
    await tester.pumpAndSettle();
    expect(find.text('Changes apply to this video only.'), findsOneWidget);
    expect(find.text('Reset'), findsNothing);

    await tester.tap(find.text('Font size'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('52'));
    await tester.pumpAndSettle();

    expect(player.properties, contains(('sub-ass-override', 'force')));
    expect(player.properties, contains(('sub-font-size', '52')));
    expect(SubtitleLiveStyle.of(player).fontSize(SettingsService.instance), 52);

    // Back to the style list: the size now shows 52 and Reset is offered.
    await tester.tap(find.byIcon(Symbols.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Reset'), findsOneWidget);
    player.properties.clear();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(player.properties, contains(('sub-font-size', '38')));
    expect(SubtitleLiveStyle.of(player).isActive, isFalse);
  });

  testWidgets('colour options set the mpv colour', (tester) async {
    final player = _FakeMpvPlayer('mpv');
    await _pumpSheet(tester, player);
    await tester.scrollUntilVisible(find.text('Subtitle style'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Subtitle style'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Text colour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yellow'));
    await tester.pumpAndSettle();

    expect(player.properties, contains(('sub-color', '#FFFF00')));
  });
}

Future<void> _pumpSheet(WidgetTester tester, Player player) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: const [_testTokens]),
      home: Scaffold(
        body: SizedBox(
          width: 900,
          height: 700,
          child: VideoSettingsSheet(player: player, audioSyncOffset: 0, subtitleSyncOffset: 0, canControl: false),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeMpvPlayer implements Player {
  _FakeMpvPlayer(this.playerType)
    : _streams = PlayerStreams(
        playing: const Stream<bool>.empty(),
        completed: const Stream<bool>.empty(),
        buffering: const Stream<bool>.empty(),
        position: const Stream<Duration>.empty(),
        duration: const Stream<Duration>.empty(),
        seekable: const Stream<bool>.empty(),
        buffer: const Stream<Duration>.empty(),
        volume: const Stream<double>.empty(),
        rate: const Stream<double>.empty(),
        tracks: const Stream<Tracks>.empty(),
        track: const Stream<TrackSelection>.empty(),
        log: const Stream<PlayerLog>.empty(),
        error: const Stream<PlayerError>.empty(),
        audioDevice: const Stream<AudioDevice>.empty(),
        audioDevices: const Stream<List<AudioDevice>>.empty(),
        bufferRanges: const Stream<List<BufferRange>>.empty(),
        playbackRestart: const Stream<void>.empty(),
        backendSwitched: const Stream<void>.empty(),
      );

  final PlayerStreams _streams;

  @override
  PlayerState get state => const PlayerState();

  @override
  PlayerStreams get streams => _streams;

  @override
  final String playerType;

  final List<(String, String)> properties = [];

  @override
  Future<void> setProperty(String name, String value) async => properties.add((name, value));

  @override
  Future<void> setAudioPassthrough(bool enabled) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
