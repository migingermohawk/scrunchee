part of 'seasonal_effects.dart';

/// How a firework bursts.
enum _FireworkStyle {
  /// A full sphere of sparks in two colours.
  peony,

  /// One crisp ring that twinkles out.
  ring,

  /// Long golden trails that droop like willow branches.
  willow,

  /// Sparks that gather into "HAPPY NEW YEAR" and hang there (New Year).
  text,
}

/// One firework: a rocket climbing from the bottom of the screen, then its
/// burst. Positions are screen fractions; the burst itself is laid out in
/// pixels at paint time so it stays round on any screen.
class _Firework {
  final double launchX;
  final double x;
  final double y;
  final _FireworkStyle style;
  final Color primary;
  final Color secondary;

  /// Per spark: its direction (radians) and how far it flies (0–1).
  final List<(double, double)> sparks;
  double age = 0;

  _Firework({
    required this.launchX,
    required this.x,
    required this.y,
    required this.style,
    required this.primary,
    required this.secondary,
    required this.sparks,
  });

  /// Seconds the rocket climbs before it bursts.
  static const climb = 0.9;

  double get burstLength => switch (style) {
    _FireworkStyle.willow => 3.2,
    _FireworkStyle.text => 5.2,
    _ => 2.4,
  };

  bool get done => age > climb + burstLength;
}

/// Bonfire Night's and New Year's fireworks: a rocket every couple of
/// seconds (sometimes two at once), bursting in two colours. New Year also
/// sends up one every ~30s whose sparks spell "HAPPY NEW YEAR".
class _FireworksShow {
  final math.Random _random;
  final bool newYear;

  /// TV gets fewer sparks per burst, like its fewer particles.
  final double density;
  final _fireworks = <_Firework>[];
  double _nextLaunch = 1.2;
  double _nextText = 6;

  _FireworksShow(this._random, {required this.newYear, required this.density});

  static const _colours = [
    Color(0xFFFF4D4D), // red
    Color(0xFFFFD740), // gold
    Color(0xFF5CFF8A), // green
    Color(0xFF4FC3FF), // blue
    Color(0xFFD27BFF), // purple
    Color(0xFFFF7AC8), // pink
    Color(0xFFFF9A3C), // orange
    Color(0xFFFFFFFF), // white
  ];

  @visibleForTesting
  int get activeCount => _fireworks.length;

  @visibleForTesting
  bool get textShowing => _fireworks.any((f) => f.style == _FireworkStyle.text);

  double _rand(double min, double max) => min + _random.nextDouble() * (max - min);

  void step(double dt) {
    for (final f in _fireworks) {
      f.age += dt;
    }
    _fireworks.removeWhere((f) => f.done);

    _nextLaunch -= dt;
    if (_nextLaunch <= 0) {
      _nextLaunch = (newYear ? 4.0 : 1.8) * _rand(0.6, 1.4);
      _launch();
      // Now and then two go up together.
      if (_random.nextDouble() < (newYear ? 0.25 : 0.4)) _launch();
    }
    if (newYear) {
      _nextText -= dt;
      if (_nextText <= 0 && !textShowing) {
        _nextText = _rand(26, 34);
        _launchText();
      }
    }
  }

  void _launch() {
    final style = switch (_random.nextDouble()) {
      < 0.55 => _FireworkStyle.peony,
      < 0.8 => _FireworkStyle.ring,
      _ => _FireworkStyle.willow,
    };
    final primary = style == _FireworkStyle.willow
        ? const Color(0xFFFFD27A)
        : _colours[_random.nextInt(_colours.length)];
    var secondary = _colours[_random.nextInt(_colours.length)];
    if (secondary == primary) secondary = _colours[(_colours.indexOf(primary) + 3) % _colours.length];
    final count = ((style == _FireworkStyle.ring ? 44 : 64) * density).round().clamp(20, 64);
    final x = _rand(0.12, 0.88);
    _fireworks.add(
      _Firework(
        launchX: x + _rand(-0.06, 0.06),
        x: x,
        y: _rand(0.12, 0.42),
        style: style,
        primary: primary,
        secondary: secondary,
        sparks: [
          for (var i = 0; i < count; i++)
            (
              i * math.pi * 2 / count + _rand(-0.08, 0.08),
              style == _FireworkStyle.ring ? _rand(0.95, 1.0) : _rand(0.55, 1.0),
            ),
        ],
      ),
    );
  }

  void _launchText() {
    _fireworks.add(
      _Firework(
        launchX: 0.5,
        x: 0.5,
        y: 0.3,
        style: _FireworkStyle.text,
        primary: const Color(0xFFFFD740),
        secondary: const Color(0xFFFF7AC8),
        sparks: const [],
      ),
    );
  }

  void paint(Canvas canvas, Size size, double time) {
    for (final f in _fireworks) {
      if (f.age < _Firework.climb) {
        _paintRocket(canvas, size, f);
      } else if (f.style == _FireworkStyle.text) {
        _paintText(canvas, size, f, f.age - _Firework.climb, time);
      } else {
        _paintBurst(canvas, size, f, f.age - _Firework.climb, time);
      }
    }
  }

  /// The rocket: a bright head climbing on a slight curve, with a fading
  /// spark trail.
  void _paintRocket(Canvas canvas, Size size, _Firework f) {
    final t = Curves.easeOut.transform(f.age / _Firework.climb);
    Offset at(double t) =>
        Offset((f.launchX + (f.x - f.launchX) * t) * size.width, (1.05 + (f.y - 1.05) * t) * size.height);
    final head = at(t);
    final trail = Paint()..strokeCap = StrokeCap.round;
    for (var i = 1; i <= 6; i++) {
      final back = at((t - i * 0.035).clamp(0.0, 1.0));
      trail
        ..color = const Color(0xFFFFE0A0).withValues(alpha: 0.5 * (1 - i / 7))
        ..strokeWidth = math.max(1.5, size.shortestSide * 0.004) * (1 - i / 8);
      canvas.drawCircle(back, trail.strokeWidth, trail);
    }
    canvas
      ..drawCircle(head, size.shortestSide * 0.008, Paint()..color = const Color(0x66FFE0A0))
      ..drawCircle(head, size.shortestSide * 0.0035 + 1, Paint()..color = Colors.white);
  }

  void _paintBurst(Canvas canvas, Size size, _Firework f, double age, double time) {
    final t = (age / f.burstLength).clamp(0.0, 1.0);
    final origin = Offset(f.x * size.width, f.y * size.height);
    final radius = size.shortestSide * (f.style == _FireworkStyle.willow ? 0.22 : 0.27);
    final willow = f.style == _FireworkStyle.willow;
    // Fast out, then hanging; gravity pulls everything down as it fades.
    final spread = Curves.easeOutCubic.transform(math.min(1, t * (willow ? 1.6 : 2.2)));
    final gravity = size.shortestSide * (willow ? 0.22 : 0.09) * t * t;
    final fade = willow ? (1 - t) : (1 - Curves.easeIn.transform(t));

    // A soft flash as it bursts.
    if (age < 0.25) {
      final flash = 1 - age / 0.25;
      canvas
        ..drawCircle(origin, radius * 0.4, Paint()..color = f.primary.withValues(alpha: 0.25 * flash))
        ..drawCircle(origin, radius * 0.12, Paint()..color = Colors.white.withValues(alpha: 0.7 * flash));
    }

    final line = Paint()..strokeCap = StrokeCap.round;
    final dot = Paint();
    final width = math.max(2.0, size.shortestSide * 0.0045);
    for (var i = 0; i < f.sparks.length; i++) {
      final (angle, reach) = f.sparks[i];
      // Two colours in layers: an inner core in one, the outer shell in the
      // other.
      final colour = f.style == _FireworkStyle.peony && reach < 0.78 ? f.secondary : f.primary;
      final d = radius * reach * spread;
      final tip = origin + Offset(math.cos(angle) * d, math.sin(angle) * d + gravity);
      final tailLength = willow ? 0.5 : 0.35;
      final tail =
          origin +
          Offset(
            math.cos(angle) * d * (1 - tailLength),
            math.sin(angle) * d * (1 - tailLength) + gravity * (willow ? 0.55 : 0.8),
          );
      // Glitter: sparks twinkle as they burn out.
      final twinkle = t > 0.55 ? (0.5 + 0.5 * math.sin(time * 30 + i * 2.1)) : 1.0;
      final alpha = (fade * twinkle).clamp(0.0, 1.0);
      line
        ..color = colour.withValues(alpha: alpha * 0.85)
        ..strokeWidth = width;
      canvas.drawLine(tail, tip, line);
      dot.color = colour.withValues(alpha: alpha * 0.35);
      canvas.drawCircle(tip, width * 3, dot);
      dot.color = Color.lerp(colour, Colors.white, 0.5)!.withValues(alpha: alpha);
      canvas.drawCircle(tip, width * 0.9, dot);
    }
  }

  /// The New Year firework: sparks fly out from the burst into the letters
  /// of HAPPY / NEW YEAR, hang there twinkling, then droop and fade.
  void _paintText(Canvas canvas, Size size, _Firework f, double age, double time) {
    const lines = ['HAPPY', 'NEW YEAR'];
    const cols = 5;
    const rows = 7;
    // The longer line sets the spacing: 8 letters of 5 dots plus gaps.
    const widestCols = 8 * (cols + 1) - 1;
    final spacing = math.min(size.width * 0.82 / widestCols, size.height * 0.36 / (rows * 2 + 2));
    final origin = Offset(f.x * size.width, f.y * size.height);
    final top = origin.dy - spacing * (rows + 1);

    const gather = 0.7;
    const hold = 3.4;
    final fly = Curves.easeOutCubic.transform((age / gather).clamp(0.0, 1.0));
    final fall = age > gather + hold ? (age - gather - hold) / (f.burstLength - gather - hold) : 0.0;
    final droop = size.shortestSide * 0.12 * fall * fall;
    final alpha = (1 - fall).clamp(0.0, 1.0);

    if (age < 0.3) {
      canvas.drawCircle(
        origin,
        size.shortestSide * 0.12,
        Paint()..color = f.primary.withValues(alpha: 0.25 * (1 - age / 0.3)),
      );
    }

    final glow = Paint();
    final core = Paint();
    final r = math.max(1.4, spacing * 0.32);
    var n = 0;
    for (var line = 0; line < lines.length; line++) {
      final text = lines[line];
      final lineCols = text.length * (cols + 1) - 1;
      final left = origin.dx - lineCols * spacing / 2;
      final lineTop = top + line * (rows + 2) * spacing;
      for (var c = 0; c < text.length; c++) {
        final glyph = _dotFont[text[c]];
        if (glyph == null) continue;
        final colour = line == 0 ? f.primary : f.secondary;
        for (var row = 0; row < rows; row++) {
          for (var col = 0; col < cols; col++) {
            if (glyph[row][col] != '1') continue;
            final target = Offset(left + (c * (cols + 1) + col) * spacing, lineTop + row * spacing);
            final at = Offset.lerp(origin, target, fly)! + Offset(0, droop);
            final twinkle = 0.7 + 0.3 * math.sin(time * 6 + n * 1.7);
            glow.color = colour.withValues(alpha: 0.3 * alpha * twinkle);
            core.color = Color.lerp(colour, Colors.white, 0.45)!.withValues(alpha: alpha * twinkle);
            canvas
              ..drawCircle(at, r * 2.2, glow)
              ..drawCircle(at, r, core);
            n++;
          }
        }
      }
    }
  }
}

/// A 5×7 dot font, just the letters "HAPPY NEW YEAR" needs.
const _dotFont = <String, List<String>>{
  'H': ['10001', '10001', '10001', '11111', '10001', '10001', '10001'],
  'A': ['01110', '10001', '10001', '11111', '10001', '10001', '10001'],
  'P': ['11110', '10001', '10001', '11110', '10000', '10000', '10000'],
  'Y': ['10001', '10001', '01010', '00100', '00100', '00100', '00100'],
  'N': ['10001', '11001', '10101', '10011', '10001', '10001', '10001'],
  'E': ['11111', '10000', '10000', '11110', '10000', '10000', '11111'],
  'W': ['10001', '10001', '10001', '10101', '10101', '10101', '01010'],
  'R': ['11110', '10001', '10001', '11110', '10100', '10010', '10001'],
};
