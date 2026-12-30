import 'package:flutter/material.dart';

import '../i18n/strings.g.dart';
import '../screens/settings/settings_utils.dart';
import '../services/subtitle_live_style.dart';

/// UI-21: a sample subtitle on a dark, film-like strip, drawn the way the player draws it from the
/// saved style. Fills the space it is given. It only draws (no player, no video, no focus).
///
/// Sizes are mpv's: pixels on a 720-high picture, scaled to the screen's short side. So that the size
/// shown is always the real one, a strip too narrow for the sample sentence at the largest size shows
/// a single word instead. Only if even that is too wide (a long translation) does the line, with its
/// outline and box, shrink to the width; never for height.
class SubtitlePreview extends StatelessWidget {
  /// The font mpv is given for subtitles (`SubtitleFontLoader`), declared in pubspec.yaml.
  static const playerFontFamily = 'Go Noto Current';

  /// What mpv's `sub-font-size` measures in that font: the height of the line, not the em size. It is
  /// the font's Windows ascent plus descent (1124 + 395 per 1000 units), measured with libmpv.
  static const playerLineToEm = 1.519;

  /// The largest size and outline that can be chosen.
  static const largestSize = 80;
  static const largestOutline = 5;

  /// Between the strip's sides and the line.
  static const _sidePadding = 12.0;

  final int fontSize;
  final String textColor;
  final bool bold;
  final bool italic;
  final int borderSize;
  final String borderColor;
  final String backgroundColor;
  final int backgroundOpacity;

  /// 0 (top) to 100 (bottom), within the strip.
  final int position;

  /// False for ExoPlayer, which takes the size as the em size of the system's own font.
  final bool mpv;

  const SubtitlePreview({
    super.key,
    required this.fontSize,
    required this.textColor,
    required this.bold,
    required this.italic,
    required this.borderSize,
    required this.borderColor,
    required this.backgroundColor,
    required this.backgroundOpacity,
    required this.position,
    this.mpv = true,
  });

  TextStyle _style(double line, {required bool bold, required bool italic}) => TextStyle(
    inherit: false,
    textBaseline: TextBaseline.alphabetic,
    fontFamily: mpv ? playerFontFamily : null,
    fontSize: mpv ? line / playerLineToEm : line,
    height: mpv ? playerLineToEm : null,
    leadingDistribution: TextLeadingDistribution.even,
    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
  );

  /// The sentence when it fits [width] at its widest (largest size, bold, largest outline), else the
  /// single word. It depends on the width alone, so the words never change while a value does.
  String _sampleText(double width, double unit) {
    final sentence = t.subtitlingStyling.previewText;
    final painter = TextPainter(
      text: TextSpan(text: sentence, style: _style(largestSize * unit, bold: true, italic: false)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final widest = painter.width + 2 * largestOutline * unit;
    painter.dispose();
    return widest <= width ? sentence : t.subtitlingStyling.previewTextShort;
  }

  /// The line in the saved style, with its outline and box.
  Widget _subtitle(String text, double unit) {
    final outline = borderSize * unit;
    final style = _style(fontSize * unit, bold: bold, italic: italic);
    Widget sample(TextStyle style) => Text(
      text,
      style: style,
      maxLines: 1,
      softWrap: false,
      // The player takes no notice of the system's text size.
      textScaler: TextScaler.noScaling,
    );

    Widget subtitle = Stack(
      children: [
        // The outline is a stroke under the letters; half of it shows outside them.
        if (borderSize > 0)
          sample(
            style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = outline * 2
                ..strokeJoin = StrokeJoin.round
                ..color = hexToColor(borderColor),
            ),
          ),
        sample(style.copyWith(color: hexToColor(textColor))),
      ],
    );
    // The box hugs the line and its outline, as mpv's `background-box` does.
    subtitle = Padding(padding: EdgeInsets.all(outline), child: subtitle);
    if (backgroundOpacity > 0) {
      subtitle = ColoredBox(
        color: hexToColor(SubtitleLiveStyle.backColor(backgroundColor, backgroundOpacity)),
        child: subtitle,
      );
    }
    return subtitle;
  }

  @override
  Widget build(BuildContext context) {
    // One pixel of a 720-high picture, on a screen whose short side is the picture's height.
    final unit = MediaQuery.sizeOf(context).shortestSide / 720;

    return Semantics(
      container: true,
      label: t.subtitlingStyling.previewLabel,
      child: ExcludeSemantics(
        // Dark in every theme: it stands for the picture.
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A4452), Color(0xFF15181E)],
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Padding(
              padding: EdgeInsets.symmetric(horizontal: _sidePadding, vertical: constraints.maxHeight * 0.05),
              child: Align(
                alignment: Alignment(0, position.clamp(0, 100) / 50 - 1),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _subtitle(_sampleText(constraints.maxWidth - 2 * _sidePadding, unit), unit),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
