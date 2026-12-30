import '../mpv/mpv.dart';
import 'settings_service.dart';

/// The subtitle properties that can be changed while a video is playing.
enum SubtitleStyleField { fontSize, textColor, position, borderSize, borderColor, backgroundColor, backgroundOpacity }

/// Subtitle style changes made from the player for the video being watched
/// (BACKLOG-AA78). They apply to this video only: the saved Settings values
/// stay as they are and come back on [reset], which the player screen calls when
/// a different video is loaded on the same player.
///
/// mpv only. The style is held per [Player] instance, so it needs no plumbing
/// through the player controls.
class SubtitleLiveStyle {
  SubtitleLiveStyle._();

  static final Expando<SubtitleLiveStyle> _byPlayer = Expando<SubtitleLiveStyle>('SubtitleLiveStyle');

  /// The live style of [player] (created empty on first use).
  static SubtitleLiveStyle of(Player player) => _byPlayer[player] ??= SubtitleLiveStyle._();

  final Map<SubtitleStyleField, Object> _overrides = {};

  /// Whether anything has been changed from the saved Settings values.
  bool get isActive => _overrides.isNotEmpty;

  /// Whether [field] has been changed for this video.
  bool isChanged(SubtitleStyleField field) => _overrides.containsKey(field);

  int fontSize(SettingsService s) => _int(SubtitleStyleField.fontSize, s.read(SettingsService.subtitleFontSize));
  String textColor(SettingsService s) => _str(SubtitleStyleField.textColor, s.read(SettingsService.subtitleTextColor));
  int position(SettingsService s) => _int(SubtitleStyleField.position, s.read(SettingsService.subtitlePosition));
  int borderSize(SettingsService s) => _int(SubtitleStyleField.borderSize, s.read(SettingsService.subtitleBorderSize));
  String borderColor(SettingsService s) =>
      _str(SubtitleStyleField.borderColor, s.read(SettingsService.subtitleBorderColor));
  String backgroundColor(SettingsService s) =>
      _str(SubtitleStyleField.backgroundColor, s.read(SettingsService.subtitleBackgroundColor));
  int backgroundOpacity(SettingsService s) =>
      _int(SubtitleStyleField.backgroundOpacity, s.read(SettingsService.subtitleBackgroundOpacity));

  int _int(SubtitleStyleField f, int fallback) => (_overrides[f] as int?) ?? fallback;
  String _str(SubtitleStyleField f, String fallback) => (_overrides[f] as String?) ?? fallback;

  /// Changes [field] to [value] (an `int` for size, position, border size and
  /// opacity; a `#RRGGBB` string for the colours) on the playing video.
  ///
  /// The first change also tells mpv to let these settings override styled
  /// (ASS) subtitles, otherwise they would not change (user choice, AA78).
  Future<void> set(Player player, SettingsService settings, SubtitleStyleField field, Object value) async {
    final wasActive = isActive;
    _overrides[field] = value;
    if (!wasActive) await player.setProperty('sub-ass-override', 'force');
    for (final entry in propertiesFor(field, this, settings).entries) {
      await player.setProperty(entry.key, entry.value);
    }
  }

  /// Drops every change and puts the saved Settings values back on [player].
  Future<void> reset(Player player, SettingsService settings) async {
    if (!isActive) return;
    _overrides.clear();
    for (final entry in baseProperties(settings).entries) {
      await player.setProperty(entry.key, entry.value);
    }
    // The initial setup only sets the box style when a background is wanted;
    // going back to no background has to say so explicitly.
    if (settings.read(SettingsService.subtitleBackgroundOpacity) <= 0) {
      await player.setProperty('sub-border-style', 'outline-and-shadow');
    }
  }

  /// The mpv properties to set when [field] changes, using the values in [live]
  /// (which already holds the new one) and [settings] for the rest.
  static Map<String, String> propertiesFor(SubtitleStyleField field, SubtitleLiveStyle live, SettingsService settings) {
    switch (field) {
      case SubtitleStyleField.fontSize:
        return {'sub-font-size': live.fontSize(settings).toString()};
      case SubtitleStyleField.textColor:
        return {'sub-color': live.textColor(settings)};
      case SubtitleStyleField.position:
        return {'sub-pos': live.position(settings).toString()};
      case SubtitleStyleField.borderSize:
        return {'sub-border-size': live.borderSize(settings).toString()};
      case SubtitleStyleField.borderColor:
        return {'sub-border-color': live.borderColor(settings)};
      case SubtitleStyleField.backgroundColor:
      case SubtitleStyleField.backgroundOpacity:
        final opacity = live.backgroundOpacity(settings);
        return {
          'sub-back-color': backColor(live.backgroundColor(settings), opacity),
          'sub-border-style': opacity > 0 ? 'background-box' : 'outline-and-shadow',
        };
    }
  }

  /// mpv's `#AARRGGBB` value for a `#RRGGBB` [color] and an opacity of 0 to 100.
  static String backColor(String color, int opacityPercent) {
    final alpha = (opacityPercent.clamp(0, 100) * 255 / 100).toInt();
    return '#${alpha.toRadixString(16).padLeft(2, '0').toUpperCase()}${color.replaceFirst('#', '')}';
  }

  /// The subtitle style that is set on mpv when playback starts, from the saved
  /// Settings. `sub-border-style` is left out when there is no background (mpv's
  /// default already is the outline).
  static Map<String, String> baseProperties(SettingsService s) {
    final opacity = s.read(SettingsService.subtitleBackgroundOpacity);
    return {
      'sub-font-size': s.read(SettingsService.subtitleFontSize).toString(),
      'sub-color': s.read(SettingsService.subtitleTextColor),
      'sub-border-size': s.read(SettingsService.subtitleBorderSize).toString(),
      'sub-border-color': s.read(SettingsService.subtitleBorderColor),
      'sub-bold': s.read(SettingsService.subtitleBold) ? 'yes' : 'no',
      'sub-italic': s.read(SettingsService.subtitleItalic) ? 'yes' : 'no',
      'sub-back-color': backColor(s.read(SettingsService.subtitleBackgroundColor), opacity),
      if (opacity > 0) 'sub-border-style': 'background-box',
      'sub-ass-override': s.read(SettingsService.subAssOverride).name,
      'sub-ass-video-aspect-override': '1',
      'sub-pos': s.read(SettingsService.subtitlePosition).toString(),
    };
  }
}
