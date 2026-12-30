part of 'seasonal_effects.dart';

/// Summer holidays: a sun in the top-right corner with slowly turning rays
/// (over the soft glare), and every ~25s a little propeller plane crossing
/// the sky towing a "Summer holidays!" banner.
class _SummerSky {
  final math.Random _random;
  final String bannerText;
  double? _flightAge;
  double _nextFlight = 5;
  TextPainter? _banner;
  double _bannerFontSize = 0;

  _SummerSky(this._random, {required this.bannerText});

  /// Seconds the plane takes to cross.
  static const flight = 13.0;

  @visibleForTesting
  bool get flying => _flightAge != null;

  void step(double dt) {
    final age = _flightAge;
    if (age == null) {
      _nextFlight -= dt;
      if (_nextFlight <= 0) _flightAge = 0;
    } else if (age + dt > flight) {
      _flightAge = null;
      _nextFlight = 18 + _random.nextDouble() * 12;
    } else {
      _flightAge = age + dt;
    }
  }

  void paint(Canvas canvas, Size size, double time) {
    _paintSun(canvas, size, time);
    final age = _flightAge;
    if (age != null) _paintPlane(canvas, size, age, time);
  }

  void _paintSun(Canvas canvas, Size size, double time) {
    final r = size.shortestSide * 0.06;
    final centre = Offset(size.width - r * 0.75, r * 0.75);
    // See-through as a whole, like Halloween's cobwebs: it shares the corner
    // with the refresh and profile buttons, which must show through.
    canvas.saveLayer(
      Rect.fromCircle(center: centre, radius: r * 2),
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
    final rays = Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.7);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(time * 0.15);
    const count = 12;
    for (var i = 0; i < count; i++) {
      final a = i * math.pi * 2 / count;
      final long = i.isEven ? 1.9 : 1.55;
      final spread = math.pi / count * 0.45;
      canvas.drawPath(
        Path()
          ..moveTo(math.cos(a - spread) * r * 1.15, math.sin(a - spread) * r * 1.15)
          ..lineTo(math.cos(a) * r * long, math.sin(a) * r * long)
          ..lineTo(math.cos(a + spread) * r * 1.15, math.sin(a + spread) * r * 1.15)
          ..close(),
        rays,
      );
    }
    canvas
      ..restore()
      ..drawCircle(centre, r * 1.15, Paint()..color = const Color(0x44FFE082))
      ..drawCircle(
        centre,
        r,
        Paint()
          ..shader = const RadialGradient(
            colors: [Color(0xFFFFF59D), Color(0xFFFFCA28), Color(0xFFFFA000)],
          ).createShader(Rect.fromCircle(center: centre, radius: r)),
      )
      // Sunglasses — it's the holidays.
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: centre + Offset(-r * 0.32, -r * 0.08), width: r * 0.55, height: r * 0.34),
          Radius.circular(r * 0.12),
        ),
        Paint()..color = const Color(0xFF263238),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: centre + Offset(r * 0.32, -r * 0.08), width: r * 0.55, height: r * 0.34),
          Radius.circular(r * 0.12),
        ),
        Paint()..color = const Color(0xFF263238),
      )
      ..drawLine(
        centre + Offset(-r * 0.06, -r * 0.12),
        centre + Offset(r * 0.06, -r * 0.12),
        Paint()
          ..color = const Color(0xFF263238)
          ..strokeWidth = math.max(1, r * 0.06),
      )
      ..drawArc(
        Rect.fromCenter(center: centre + Offset(0, r * 0.2), width: r * 0.8, height: r * 0.5),
        0.3,
        math.pi - 0.6,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1, r * 0.07)
          ..color = const Color(0xFFE65100),
      );
    canvas.restore();
  }

  void _paintPlane(Canvas canvas, Size size, double age, double time) {
    final s = math.max(10.0, size.shortestSide * 0.022);
    final banner = _bannerPainter(s * 1.25);
    final bannerWidth = banner.width + s * 2.4;
    final bannerHeight = banner.height + s * 0.9;
    final rope = s * 3;
    // Whole tow spans from the banner's tail to the plane's nose.
    final span = bannerWidth + rope + s * 4;
    final x = -s * 4 + (age / flight) * (size.width + span + s * 4);
    final y = size.height * 0.13 + math.sin(age * 0.8) * s * 0.6;

    // Banner first, behind the plane, rippling.
    final bannerRight = x - s * 2.4 - rope;
    final bannerLeft = bannerRight - bannerWidth;
    Path ripple() {
      final path = Path();
      const steps = 16;
      for (var i = 0; i <= steps; i++) {
        final bx = bannerLeft + bannerWidth * i / steps;
        final wave = math.sin(time * 6 - i * 0.7) * s * 0.18 * (1 - i / steps);
        i == 0 ? path.moveTo(bx, y - bannerHeight / 2 + wave) : path.lineTo(bx, y - bannerHeight / 2 + wave);
      }
      for (var i = steps; i >= 0; i--) {
        final bx = bannerLeft + bannerWidth * i / steps;
        final wave = math.sin(time * 6 - i * 0.7) * s * 0.18 * (1 - i / steps);
        path.lineTo(bx, y + bannerHeight / 2 + wave);
      }
      return path..close();
    }

    final rope1 = Paint()
      ..color = Colors.white.withValues(alpha: 0.7)
      ..strokeWidth = math.max(0.8, s * 0.06);
    canvas
      ..drawLine(Offset(bannerRight, y - bannerHeight / 2), Offset(x - s * 2.4, y), rope1)
      ..drawLine(Offset(bannerRight, y + bannerHeight / 2), Offset(x - s * 2.4, y), rope1)
      ..drawPath(ripple().shift(const Offset(0, 2)), Paint()..color = Colors.black.withValues(alpha: 0.2))
      ..drawPath(ripple(), Paint()..color = const Color(0xFFFFF8E1))
      ..drawPath(
        ripple(),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, s * 0.1)
          ..color = const Color(0xFFFF7043),
      );
    banner.paint(canvas, Offset(bannerLeft + s * 1.2, y - banner.height / 2));

    // The plane, nose to the right.
    canvas
      ..save()
      ..translate(x, y);
    final body = Paint()..color = Colors.white;
    final stripe = Paint()..color = const Color(0xFF1E88E5);
    canvas
      // Tail fin and tailplane.
      ..drawPath(
        Path()
          ..moveTo(-s * 2.4, -s * 0.1)
          ..lineTo(-s * 2.7, -s * 1.1)
          ..lineTo(-s * 2.0, -s * 1.0)
          ..lineTo(-s * 1.5, -s * 0.2)
          ..close(),
        stripe,
      )
      // Fuselage.
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-s * 2.5, -s * 0.45, s * 4.6, s * 0.9), Radius.circular(s * 0.45)),
        body,
      )
      ..drawRect(Rect.fromLTWH(-s * 2.3, -s * 0.05, s * 4.1, s * 0.2), stripe)
      // Cockpit window.
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(s * 0.4, -s * 0.38, s * 0.8, s * 0.32), Radius.circular(s * 0.12)),
        Paint()..color = const Color(0xFF90CAF9),
      )
      // Wing.
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-s * 0.6, s * 0.0, s * 1.8, s * 0.32), Radius.circular(s * 0.16)),
        Paint()..color = const Color(0xFFE53935),
      )
      // Propeller, a spinning blur.
      ..drawOval(
        Rect.fromCenter(
          center: Offset(s * 2.2, 0),
          width: s * 0.25,
          height: s * (1.2 + 0.4 * math.sin(time * 40).abs()),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      )
      ..drawCircle(Offset(s * 2.15, 0), s * 0.15, Paint()..color = const Color(0xFF455A64))
      ..restore();
  }

  TextPainter _bannerPainter(double fontSize) {
    final cached = _banner;
    if (cached != null && _bannerFontSize == fontSize) return cached;
    cached?.dispose();
    _bannerFontSize = fontSize;
    return _banner = TextPainter(
      text: TextSpan(
        text: bannerText,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: const Color(0xFFE65100),
          letterSpacing: fontSize * 0.04,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }
}

/// A butterfly at the canvas origin, [s] across, wings at [flap] (0 open,
/// 1 closed), in [colour] with a lighter edge.
void _paintButterfly(Canvas canvas, double s, double flap, Color colour) {
  final open = 1 - flap * 0.85;
  final wing = Paint()..color = colour.withValues(alpha: 0.9);
  final edge = Paint()..color = Color.lerp(colour, Colors.white, 0.55)!.withValues(alpha: 0.9);
  for (final side in [-1.0, 1.0]) {
    canvas
      ..save()
      ..scale(side * open, 1);
    final upper = Rect.fromCenter(center: Offset(s * 0.38, -s * 0.2), width: s * 0.7, height: s * 0.6);
    final lower = Rect.fromCenter(center: Offset(s * 0.3, s * 0.22), width: s * 0.5, height: s * 0.45);
    canvas
      ..drawOval(upper, wing)
      ..drawOval(lower, wing)
      ..drawCircle(Offset(s * 0.52, -s * 0.28), s * 0.1, edge)
      ..restore();
  }
  canvas
    ..drawOval(
      Rect.fromCenter(center: Offset.zero, width: s * 0.12, height: s * 0.7),
      Paint()..color = const Color(0xFF3E2723),
    )
    ..drawLine(
      Offset(0, -s * 0.32),
      Offset(-s * 0.15, -s * 0.55),
      Paint()
        ..color = const Color(0xFF3E2723)
        ..strokeWidth = math.max(0.6, s * 0.03),
    )
    ..drawLine(
      Offset(0, -s * 0.32),
      Offset(s * 0.15, -s * 0.55),
      Paint()
        ..color = const Color(0xFF3E2723)
        ..strokeWidth = math.max(0.6, s * 0.03),
    );
}
