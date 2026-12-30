part of 'seasonal_effects.dart';

/// Milk chocolate, and the foil colours a wrapped egg can come in.
const _chocolate = Color(0xFF6B3E26);
const _easterFoils = [Color(0xFFE6B84A), Color(0xFFE57AA8), Color(0xFF6FB7E9), Color(0xFF9C7FD8)];

/// A chocolate egg about [h] tall at the canvas origin: plain milk chocolate
/// with a sheen, or ([foil] non-null) wrapped in coloured foil with a band.
void _paintChocolateEgg(Canvas canvas, double h, {Color? foil, double alpha = 1}) {
  final w = h * 0.76;
  final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  // Eggs are narrower at the top.
  final egg = Path()
    ..moveTo(0, -h / 2)
    ..cubicTo(w * 0.62, -h / 2, w * 0.56, h / 2, 0, h / 2)
    ..cubicTo(-w * 0.56, h / 2, -w * 0.62, -h / 2, 0, -h / 2)
    ..close();
  final base = foil ?? _chocolate;
  canvas.drawPath(
    egg,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(base, Colors.white, foil == null ? 0.15 : 0.35)!.withValues(alpha: alpha),
          base.withValues(alpha: alpha),
          Color.lerp(base, Colors.black, 0.35)!.withValues(alpha: alpha),
        ],
      ).createShader(rect),
  );
  if (foil != null) {
    // A crinkled band round the middle in a lighter shade.
    canvas
      ..save()
      ..clipPath(egg);
    final band = Path()..moveTo(-w, h * 0.02);
    for (var i = 0; i <= 8; i++) {
      band.lineTo(-w / 2 + w * i / 8, h * (i.isEven ? -0.06 : 0.0));
    }
    for (var i = 8; i >= 0; i--) {
      band.lineTo(-w / 2 + w * i / 8, h * (i.isEven ? 0.12 : 0.18));
    }
    band.close();
    canvas
      ..drawPath(band, Paint()..color = Color.lerp(foil, Colors.white, 0.55)!.withValues(alpha: alpha))
      ..restore();
  }
  // Highlight.
  canvas.drawOval(
    Rect.fromCenter(center: Offset(-w * 0.18, -h * 0.22), width: w * 0.22, height: h * 0.2),
    Paint()..color = Colors.white.withValues(alpha: (foil == null ? 0.22 : 0.45) * alpha),
  );
}

/// Easter: tufts of grass with daffodils in the bottom corners, and every
/// ~16s a pair of bunnies hopping across the bottom of the screen.
class _EasterBunnies {
  final math.Random _random;
  double? _crossingAge;
  double _nextCrossing = 4;

  _EasterBunnies(this._random);

  /// Seconds a crossing takes.
  static const crossing = 11.0;

  @visibleForTesting
  bool get hopping => _crossingAge != null;

  void step(double dt) {
    final age = _crossingAge;
    if (age == null) {
      _nextCrossing -= dt;
      if (_nextCrossing <= 0) _crossingAge = 0;
    } else if (age + dt > crossing) {
      _crossingAge = null;
      _nextCrossing = 12 + _random.nextDouble() * 8;
    } else {
      _crossingAge = age + dt;
    }
  }

  void paint(Canvas canvas, Size size, double time) {
    final s = math.max(10.0, size.shortestSide * 0.042);
    final ground = size.height - s * 0.8;
    _paintGrass(canvas, size, s, time, left: true);
    _paintGrass(canvas, size, s, time, left: false);
    final age = _crossingAge;
    if (age == null) return;
    // The lead bunny and a smaller one behind, hopping out of step.
    for (final (lag, scale, phase) in [(0.0, 1.0, 0.0), (5.5, 0.75, 1.9)]) {
      final x = -6 * s - lag * s + (age / crossing) * (size.width + 14 * s);
      final bs = s * scale;
      final hop = (age * 2.4 + phase) % 1.0;
      final lift = math.sin(hop * math.pi) * bs * 2.2;
      _paintBunny(canvas, Offset(x, ground - lift), bs, hop);
    }
  }

  /// Grass blades with two daffodils, swaying, in the bottom [left] or right
  /// corner.
  void _paintGrass(Canvas canvas, Size size, double s, double time, {required bool left}) {
    canvas
      ..save()
      ..translate(left ? 0 : size.width, size.height);
    if (!left) canvas.scale(-1, 1);
    final sway = math.sin(time * 1.2) * 0.08;
    final blade = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.4, s * 0.16);
    for (var i = 0; i < 14; i++) {
      final x = i * s * 0.42;
      final h = s * (1.6 + (i * 0.618 % 1) * 1.8) * (1 - i / 22);
      blade.color = Color.lerp(const Color(0xFF4E9A3A), const Color(0xFF8BC34A), (i * 0.37) % 1)!;
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..quadraticBezierTo(x + s * 0.2, -h * 0.6, x + s * 0.5 + sway * h, -h),
        blade,
      );
    }
    for (final (x, h) in [(s * 1.4, s * 3.6), (s * 3.4, s * 2.8)]) {
      final top = Offset(x + sway * h, -h);
      canvas.drawLine(
        Offset(x, 0),
        top,
        Paint()
          ..color = const Color(0xFF3F8A30)
          ..strokeWidth = math.max(1.2, s * 0.13),
      );
      // Six petals and a trumpet.
      final petal = Paint()..color = const Color(0xFFFFE35C);
      for (var k = 0; k < 6; k++) {
        final a = k * math.pi / 3 + time * 0.1;
        canvas.drawCircle(top + Offset(math.cos(a), math.sin(a)) * s * 0.42, s * 0.32, petal);
      }
      canvas
        ..drawCircle(top, s * 0.34, Paint()..color = const Color(0xFFFFA726))
        ..drawCircle(top, s * 0.18, Paint()..color = const Color(0xFFFF8F00));
    }
    canvas.restore();
  }

  /// A bunny facing right, [hop] 0–1 through its hop (legs stretch out in
  /// the air, tuck in on landing).
  void _paintBunny(Canvas canvas, Offset feet, double s, double hop) {
    const fur = Color(0xFFE9DCCB);
    const shade = Color(0xFFCDBBA7);
    const pink = Color(0xFFF4A7B9);
    final furPaint = Paint()..color = fur;
    final stretch = math.sin(hop * math.pi);
    canvas
      ..save()
      ..translate(feet.dx, feet.dy)
      // Leans forward mid-hop.
      ..rotate(-0.15 * stretch);
    // Back foot, stretched out behind in the air.
    canvas
      ..drawOval(
        Rect.fromCenter(center: Offset(-s * (0.7 + 0.5 * stretch), -s * 0.15), width: s * 1.3, height: s * 0.42),
        Paint()..color = shade,
      )
      // Body.
      ..drawOval(Rect.fromCenter(center: Offset(0, -s * 0.9), width: s * 2.1, height: s * 1.5), furPaint)
      // Front paw reaching forward.
      ..drawOval(
        Rect.fromCenter(center: Offset(s * (0.75 + 0.35 * stretch), -s * 0.3), width: s * 0.55, height: s * 0.32),
        Paint()..color = shade,
      )
      // Fluffy tail.
      ..drawCircle(Offset(-s * 1.05, -s * 1.15), s * 0.36, Paint()..color = Colors.white);
    // Head and ears.
    final head = Offset(s * 0.95, -s * 1.6);
    for (final (dx, tilt) in [(-0.15, -0.35), (0.12, -0.12)]) {
      canvas
        ..save()
        ..translate(head.dx + dx * s, head.dy - s * 0.3)
        ..rotate(tilt - 0.15 * stretch)
        ..drawOval(Rect.fromCenter(center: Offset(0, -s * 0.75), width: s * 0.5, height: s * 1.55), furPaint)
        ..drawOval(
          Rect.fromCenter(center: Offset(0, -s * 0.75), width: s * 0.24, height: s * 1.15),
          Paint()..color = pink,
        )
        ..restore();
    }
    canvas
      ..drawCircle(head, s * 0.58, furPaint)
      ..drawCircle(head + Offset(s * 0.2, -s * 0.1), s * 0.09, Paint()..color = const Color(0xFF3A2A22))
      ..drawCircle(head + Offset(s * 0.56, s * 0.08), s * 0.1, Paint()..color = pink)
      ..drawCircle(head + Offset(s * 0.1, s * 0.22), s * 0.14, Paint()..color = const Color(0x55F48FB1))
      ..restore();
  }
}
