import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/widgets/subtitle_preview.dart';

const _phone = Size(390, 844);
const _landscape = Size(844, 390);
const _window = Size(1280, 720);
const _desktop = Size(2560, 1440);
const _tv = Size(960, 540);
const _tv1080 = Size(1920, 1080);
const _smallPhone = Size(360, 800);

/// The settings column caps the strip on a wide desktop window.
final _stripWidths = {_desktop: 992.0};

SubtitlePreview _preview({
  int fontSize = 38,
  String textColor = '#FFFFFF',
  bool bold = false,
  bool italic = false,
  int borderSize = 3,
  String borderColor = '#000000',
  String backgroundColor = '#000000',
  int backgroundOpacity = 0,
  int position = 100,
  bool mpv = true,
}) => SubtitlePreview(
  fontSize: fontSize,
  textColor: textColor,
  bold: bold,
  italic: italic,
  borderSize: borderSize,
  borderColor: borderColor,
  backgroundColor: backgroundColor,
  backgroundOpacity: backgroundOpacity,
  position: position,
  mpv: mpv,
);

/// [preview] in a strip a fifth of the screen high, as the settings page draws it.
Future<void> _pump(WidgetTester tester, SubtitlePreview preview, {Size screen = _window, double? width}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(width: width ?? screen.width - 32, height: screen.height * 0.2, child: preview),
      ),
    ),
  );
}

/// The sample line, whichever words it is showing.
Finder _sample() => find.byWidgetPredicate(
  (w) => w is Text && (w.data == t.subtitlingStyling.previewText || w.data == t.subtitlingStyling.previewTextShort),
);

List<Text> _texts(WidgetTester tester) => tester.widgetList<Text>(_sample()).toList();

String _words(WidgetTester tester) => _texts(tester).last.data!;

/// The letters themselves; the outline, when there is one, is under them.
TextStyle _fill(WidgetTester tester) => _texts(tester).last.style!;

Paint? _outline(WidgetTester tester) => _texts(tester).length > 1 ? _texts(tester).first.style!.foreground : null;

Color? _box(WidgetTester tester) {
  final boxes = find.descendant(of: find.byType(SubtitlePreview), matching: find.byType(ColoredBox));
  return boxes.evaluate().isEmpty ? null : tester.widget<ColoredBox>(boxes).color;
}

Rect _line(WidgetTester tester) => tester.getRect(_sample().last);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = FontLoader(SubtitlePreview.playerFontFamily)
      ..addFont(rootBundle.load('assets/go-noto-current-regular.ttf'));
    await font.load();
  });

  testWidgets('the line is as big as the player draws it', (tester) async {
    // Measured with the app's libmpv on a 1280x720 picture: a box 838 by 80 at size 80, and 398 by
    // 38 at size 38.
    for (final (size, width) in [(80, 838.0), (38, 398.0)]) {
      await _pump(tester, _preview(fontSize: size, borderSize: 0));
      expect(_line(tester).width, closeTo(width, 2));
      expect(_line(tester).height, closeTo(size.toDouble(), 1));
    }
  });

  testWidgets('sizes follow the short side of the screen', (tester) async {
    await _pump(tester, _preview(fontSize: 40), screen: _desktop, width: 992);
    expect(_fill(tester).fontSize, closeTo(40 * 2 / 1.519, 0.01));
    expect(_outline(tester)!.strokeWidth, closeTo(3 * 2 * 2, 0.01));

    await _pump(tester, _preview(fontSize: 40), screen: _phone);
    expect(_fill(tester).fontSize, closeTo(40 * 390 / 720 / 1.519, 0.01));
  });

  testWidgets('ExoPlayer takes the size as the em size of the system font', (tester) async {
    await _pump(tester, _preview(fontSize: 40, mpv: false));
    expect(_fill(tester).fontSize, 40);
    expect(_fill(tester).fontFamily, isNull);
  });

  testWidgets('colour, bold and italic are the saved ones', (tester) async {
    await _pump(tester, _preview());
    expect(_fill(tester).color, const Color(0xFFFFFFFF));
    expect(_fill(tester).fontWeight, FontWeight.normal);
    expect(_fill(tester).fontStyle, FontStyle.normal);
    expect(_fill(tester).fontFamily, SubtitlePreview.playerFontFamily);

    await _pump(tester, _preview(textColor: '#FFEE00', bold: true, italic: true));
    expect(_fill(tester).color, const Color(0xFFFFEE00));
    expect(_fill(tester).fontWeight, FontWeight.bold);
    expect(_fill(tester).fontStyle, FontStyle.italic);
  });

  testWidgets('outline size and colour; size 0 means none, with or without a box', (tester) async {
    await _pump(tester, _preview(borderSize: 5, borderColor: '#FF0000'));
    expect(_outline(tester)!.strokeWidth, 10);
    expect(_outline(tester)!.color, const Color(0xFFFF0000));

    for (final opacity in [0, 50]) {
      await _pump(tester, _preview(borderSize: 0, backgroundOpacity: opacity));
      expect(_outline(tester), isNull);
    }
  });

  testWidgets('no background gives an outline and no box; a background gives both', (tester) async {
    await _pump(tester, _preview(backgroundColor: '#0000FF'));
    expect(_outline(tester), isNotNull);
    expect(_box(tester), isNull);

    await _pump(tester, _preview(backgroundColor: '#0000FF', backgroundOpacity: 50));
    expect(_outline(tester), isNotNull);
    // The same value mpv is given.
    expect(_box(tester), const Color(0x7F0000FF));
  });

  testWidgets('the box hugs the line and its outline, not the strip', (tester) async {
    await _pump(tester, _preview(backgroundOpacity: 100, borderSize: 5));
    final box = tester.getRect(find.descendant(of: find.byType(SubtitlePreview), matching: find.byType(ColoredBox)));
    final line = _line(tester);
    expect(box.left, closeTo(line.left - 5, 0.1));
    expect(box.right, closeTo(line.right + 5, 0.1));
    expect(box.top, closeTo(line.top - 5, 0.1));
    expect(box.bottom, closeTo(line.bottom + 5, 0.1));
    expect(box.width, lessThan(tester.getSize(find.byType(SubtitlePreview)).width / 2));
  });

  testWidgets('the position moves the line between the top and the bottom of the strip', (tester) async {
    final tops = <double>[];
    for (final position in [0, 50, 100]) {
      await _pump(tester, _preview(position: position));
      tops.add(_line(tester).top);
    }
    final strip = tester.getRect(find.byType(SubtitlePreview));
    expect(tops[0], lessThan(tops[1]));
    expect(tops[1], lessThan(tops[2]));
    expect(tops[0] - strip.top, lessThan(strip.height * 0.15));
    expect(strip.bottom - _line(tester).bottom, lessThan(strip.height * 0.15));
    expect(_line(tester).center.dx, closeTo(strip.center.dx, 0.5));
  });

  testWidgets('sizes 10 and 80 stay inside the strip on every screen', (tester) async {
    for (final screen in [_phone, _smallPhone, _landscape, _window, _desktop, _tv, _tv1080]) {
      for (final size in [10, 80]) {
        await _pump(
          tester,
          _preview(fontSize: size, bold: true, italic: true, borderSize: 5, backgroundOpacity: 100),
          screen: screen,
          width: _stripWidths[screen],
        );
        final reason = 'size $size on $screen';
        expect(tester.takeException(), isNull, reason: reason);
        final strip = tester.getRect(find.byType(SubtitlePreview));
        final line = _line(tester);
        expect(line.left, greaterThanOrEqualTo(strip.left), reason: reason);
        expect(line.right, lessThanOrEqualTo(strip.right), reason: reason);
        expect(line.top, greaterThanOrEqualTo(strip.top), reason: reason);
        expect(line.bottom, lessThanOrEqualTo(strip.bottom), reason: reason);
      }
    }
  });

  testWidgets('large sizes are drawn at their real size, never shrunk to fit', (tester) async {
    for (final screen in [_desktop, _smallPhone, _tv1080]) {
      final heights = <double>[];
      for (final size in [47, 60, 80]) {
        await _pump(
          tester,
          _preview(fontSize: size, bold: true, borderSize: 5),
          screen: screen,
          width: _stripWidths[screen],
        );
        final height = _line(tester).height;
        // The height on screen is the size itself; a shrunk line would be lower.
        expect(height, closeTo(size * screen.shortestSide / 720, 1), reason: 'size $size on $screen');
        heights.add(height);
      }
      expect(heights[0], lessThan(heights[1] - 1), reason: '$screen');
      expect(heights[1], lessThan(heights[2] - 1), reason: '$screen');
    }
  });

  testWidgets('a strip too narrow for the sentence shows one word, the same at every size', (tester) async {
    for (final (screen, sentence) in [
      (_desktop, false),
      (_phone, false),
      (_smallPhone, false),
      (_landscape, true),
      (_window, true),
      (_tv, true),
      (_tv1080, true),
    ]) {
      final expected = sentence ? t.subtitlingStyling.previewText : t.subtitlingStyling.previewTextShort;
      for (final size in [10, 38, 80]) {
        await _pump(
          tester,
          _preview(fontSize: size),
          screen: screen,
          width: _stripWidths[screen],
        );
        expect(_words(tester), expected, reason: 'size $size on $screen');
      }
    }
  });

  testWidgets('is one thing to a screen reader and takes no focus', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _preview());
    expect(find.bySemanticsLabel(t.subtitlingStyling.previewLabel), findsOneWidget);
    expect(find.bySemanticsLabel(t.subtitlingStyling.previewText), findsNothing);
    expect(find.bySemanticsLabel(t.subtitlingStyling.previewTextShort), findsNothing);
    expect(find.descendant(of: find.byType(SubtitlePreview), matching: find.byType(Focus)), findsNothing);
    semantics.dispose();
  });
}
