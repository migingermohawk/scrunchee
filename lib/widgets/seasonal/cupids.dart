part of 'seasonal_effects.dart';

/// An arrow in flight from one of the cupids.
class _Arrow {
  /// Which cupid fired it: false = top-left, true = top-right.
  final bool fromRight;
  final double targetY;
  double age = 0;

  _Arrow({required this.fromRight, required this.targetY});

  /// Seconds the arrow takes to cross the screen; then its hearts pop.
  static const flight = 2.6;
  static const pop = 1.0;
  bool get done => age > flight + pop;
}

/// Valentine's Day: a cupid hovering in each top corner (like Halloween's
/// cobwebs), wings fluttering, bows drawn. Every ~12s one of them fires an
/// arrow across the screen that leaves a trail of little hearts and bursts
/// into more where it lands.
class _Cupids {
  final math.Random _random;
  final _arrows = <_Arrow>[];
  double _nextShot = 5;
  bool _nextFromRight = false;

  _Cupids(this._random);

  @visibleForTesting
  int get arrowsInFlight => _arrows.length;

  void step(double dt) {
    for (final a in _arrows) {
      a.age += dt;
    }
    _arrows.removeWhere((a) => a.done);
    _nextShot -= dt;
    if (_nextShot <= 0) {
      _nextShot = 9 + _random.nextDouble() * 6;
      _arrows.add(_Arrow(fromRight: _nextFromRight, targetY: 0.35 + _random.nextDouble() * 0.35));
      _nextFromRight = !_nextFromRight;
    }
  }

  /// Whether [fromRight]'s cupid has just fired (its bow shows no arrow).
  bool _justFired(bool fromRight) => _arrows.any((a) => a.fromRight == fromRight && a.age < 1.2);

  void paint(Canvas canvas, Size size, double time) {
    final s = math.max(10.0, size.shortestSide * 0.032);
    final inset = size.shortestSide * 0.11;
    for (final right in [false, true]) {
      final bob = math.sin(time * 1.4 + (right ? 1.6 : 0)) * s * 0.35;
      final at = Offset(right ? size.width - inset : inset, inset * 0.95 + bob);
      _paintCupid(canvas, at, s, time + (right ? 0.4 : 0), mirror: right, arrowNocked: !_justFired(right));
    }
    for (final a in _arrows) {
      _paintArrow(canvas, size, a, s, inset);
    }
  }

  void _paintArrow(Canvas canvas, Size size, _Arrow a, double s, double inset) {
    final start = Offset(a.fromRight ? size.width - inset - s * 2 : inset + s * 2, inset);
    final end = Offset(a.fromRight ? size.width * 0.18 : size.width * 0.82, a.targetY * size.height);
    final t = (a.age / _Arrow.flight).clamp(0.0, 1.0);
    // A gentle arc: up a little, then down to the target.
    Offset along(double t) => Offset.lerp(start, end, t)! - Offset(0, math.sin(t * math.pi) * size.height * 0.08);

    final hearts = Paint();
    // Trail of little hearts it leaves behind, fading.
    for (var i = 1; i <= 8; i++) {
      final back = t - i * 0.05;
      if (back <= 0) break;
      final fade = (1 - i / 9) * (a.age < _Arrow.flight ? 1 : 1 - (a.age - _Arrow.flight) / _Arrow.pop);
      hearts.color = const Color(0xFFFF7AA2).withValues(alpha: 0.7 * fade.clamp(0.0, 1.0));
      canvas
        ..save()
        ..translate(along(back).dx, along(back).dy + math.sin(i * 1.3) * s * 0.3)
        ..drawPath(SeasonalScene._heartPath(s * 0.35), hearts)
        ..restore();
    }

    if (a.age < _Arrow.flight) {
      final head = along(t);
      final ahead = along(math.min(1, t + 0.01));
      _paintArrowShape(canvas, head, math.atan2(ahead.dy - head.dy, ahead.dx - head.dx), s);
    } else {
      // Lands in a burst of hearts.
      final p = (a.age - _Arrow.flight) / _Arrow.pop;
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4 + 0.3;
        final d = s * 3.2 * Curves.easeOut.transform(p);
        hearts.color = (i.isEven ? const Color(0xFFFF4F7B) : const Color(0xFFFF9EBB)).withValues(alpha: 1 - p);
        canvas
          ..save()
          ..translate(end.dx + math.cos(angle) * d, end.dy + math.sin(angle) * d - p * s)
          ..drawPath(SeasonalScene._heartPath(s * 0.5), hearts)
          ..restore();
      }
    }
  }

  /// An arrow pointing along [angle] with its heart-shaped tip at [tip].
  static void _paintArrowShape(Canvas canvas, Offset tip, double angle, double s) {
    canvas
      ..save()
      ..translate(tip.dx, tip.dy)
      ..rotate(angle)
      ..drawLine(
        Offset(-s * 2.6, 0),
        Offset.zero,
        Paint()
          ..color = const Color(0xFFC9A26B)
          ..strokeWidth = math.max(1.2, s * 0.12)
          ..strokeCap = StrokeCap.round,
      );
    // Fletching.
    final feather = Paint()..color = Colors.white.withValues(alpha: 0.9);
    for (final side in [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(-s * 2.6, 0)
          ..lineTo(-s * 2.9, side * s * 0.35)
          ..lineTo(-s * 2.3, side * s * 0.3)
          ..lineTo(-s * 2.1, 0)
          ..close(),
        feather,
      );
    }
    canvas
      ..rotate(math.pi / 2)
      ..drawPath(
        SeasonalScene._heartPath(s * 0.42).shift(Offset(0, s * 0.05)),
        Paint()..color = const Color(0xFFE0245E),
      )
      ..restore();
  }

  /// A cherub facing right (mirrored for the top-right corner): fluttering
  /// wings, golden curls, rosy cheeks, holding a bow drawn towards the screen.
  void _paintCupid(Canvas canvas, Offset at, double s, double time, {required bool mirror, required bool arrowNocked}) {
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    if (mirror) canvas.scale(-1, 1);

    // Wings behind the back, fluttering.
    final flap = math.sin(time * 11) * 0.35;
    final wing = Paint()..color = Colors.white.withValues(alpha: 0.92);
    final wingEdge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, s * 0.06)
      ..color = const Color(0xFFFFB3C7);
    for (final (angle, scale) in [(-0.5 + flap, 1.0), (-0.2 + flap * 0.7, 0.8)]) {
      canvas
        ..save()
        ..translate(-s * 0.35, -s * 0.35)
        ..rotate(angle)
        ..scale(scale);
      final path = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(-s * 0.6, -s * 1.5, -s * 1.7, -s * 1.1)
        ..quadraticBezierTo(-s * 1.4, -s * 0.6, -s * 1.6, -s * 0.2)
        ..quadraticBezierTo(-s * 1.0, -s * 0.15, -s * 1.1, s * 0.35)
        ..quadraticBezierTo(-s * 0.5, s * 0.3, 0, 0)
        ..close();
      canvas
        ..drawPath(path, wing)
        ..drawPath(path, wingEdge)
        ..restore();
    }

    const skin = Color(0xFFF6C9A8);
    final skinPaint = Paint()..color = skin;
    // Little legs, kicking.
    final kick = math.sin(time * 3) * 0.25;
    final leg = Paint()
      ..color = skin
      ..strokeWidth = s * 0.32
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(-s * 0.15, s * 0.55), Offset(-s * 0.35 + kick * s, s * 1.1), leg)
      ..drawLine(Offset(s * 0.15, s * 0.55), Offset(s * 0.2 - kick * s, s * 1.15), leg)
      // Chubby body and a white sash.
      ..drawOval(Rect.fromCenter(center: Offset(0, s * 0.2), width: s * 1.15, height: s * 1.2), skinPaint)
      ..drawOval(
        Rect.fromCenter(center: Offset(0, s * 0.62), width: s * 1.05, height: s * 0.42),
        Paint()..color = Colors.white,
      )
      // Head, curls, cheek, eye.
      ..drawCircle(Offset(s * 0.1, -s * 0.75), s * 0.55, skinPaint);
    final curls = Paint()..color = const Color(0xFFF2C14E);
    for (final (dx, dy) in [(-0.3, -1.15), (0.05, -1.3), (0.4, -1.15), (-0.4, -0.85)]) {
      canvas.drawCircle(Offset(dx * s, dy * s), s * 0.22, curls);
    }
    canvas
      ..drawCircle(Offset(s * 0.35, -s * 0.6), s * 0.12, Paint()..color = const Color(0x88FF6F91))
      ..drawCircle(Offset(s * 0.3, -s * 0.82), s * 0.06, Paint()..color = const Color(0xFF4A2C2A));

    // Arm out front holding the bow.
    canvas.drawLine(
      Offset(s * 0.3, s * 0.05),
      Offset(s * 1.05, -s * 0.05),
      Paint()
        ..color = skin
        ..strokeWidth = s * 0.24
        ..strokeCap = StrokeCap.round,
    );
    final bow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, s * 0.13)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFC08A3E);
    final bowRect = Rect.fromCenter(center: Offset(s * 0.85, -s * 0.05), width: s * 0.9, height: s * 1.9);
    canvas
      ..drawArc(bowRect, -math.pi / 2, math.pi, false, bow)
      ..drawLine(
        Offset(s * 0.85, -s * 1.0),
        Offset(s * 0.85, s * 0.9),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..strokeWidth = math.max(0.6, s * 0.04),
      );
    if (arrowNocked) _paintArrowShape(canvas, Offset(s * 1.75, -s * 0.05), 0, s * 0.8);
    canvas.restore();
  }
}
