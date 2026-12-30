part of 'seasonal_effects.dart';

/// Halloween's witch on her broomstick, flying right, sized off [s] (her
/// broom is about 7×[s] long) — moonlit rims like the bats so she shows on
/// the dark background as well as over posters.
void _paintWitch(Canvas canvas, Offset at, double s, double time) {
  final rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, s * 0.07)
    ..color = const Color(0xFF9A82C4).withValues(alpha: 0.6);
  const robe = Color(0xFF241A30);
  final robePaint = Paint()..color = robe;
  // Bobs along and tilts a little, as if riding the wind.
  canvas
    ..save()
    ..translate(at.dx, at.dy + math.sin(time * 3) * s * 0.15)
    ..rotate(-0.08 + math.sin(time * 1.5) * 0.04);

  // Sparkles trailing off the bristles.
  final sparkle = Paint();
  for (var i = 1; i <= 6; i++) {
    final fade = 1 - i / 7;
    sparkle.color = const Color(0xFFB8F35A).withValues(alpha: 0.7 * fade);
    canvas.drawCircle(
      Offset(-s * 4.0 - i * s * 0.7, s * 0.25 + math.sin(time * 6 + i) * s * 0.3),
      s * 0.13 * fade + 0.6,
      sparkle,
    );
  }

  // Broom: stick, then a bound bundle of bristles at the back.
  final stick = Paint()
    ..color = const Color(0xFF8D5A3B)
    ..strokeWidth = math.max(1.5, s * 0.2)
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(Offset(-s * 3.0, s * 0.25), Offset(s * 3.4, -s * 0.15), stick);
  final bristles = Path()
    ..moveTo(-s * 2.9, s * 0.05)
    ..lineTo(-s * 4.3, -s * 0.35)
    ..lineTo(-s * 4.0, s * 0.3)
    ..lineTo(-s * 4.4, s * 0.85)
    ..lineTo(-s * 2.9, s * 0.45)
    ..close();
  canvas
    ..drawPath(bristles, Paint()..color = const Color(0xFFC9A04E))
    ..drawPath(bristles, rim)
    ..drawLine(
      Offset(-s * 2.9, s * 0.0),
      Offset(-s * 2.9, s * 0.5),
      Paint()
        ..color = const Color(0xFF6B3E26)
        ..strokeWidth = math.max(1, s * 0.16),
    );

  // Cape streaming out behind her, rippling.
  final ripple = math.sin(time * 9) * s * 0.25;
  final cape = Path()
    ..moveTo(-s * 0.1, -s * 1.7)
    ..quadraticBezierTo(-s * 1.4, -s * 1.6 + ripple, -s * 2.6, -s * 1.1 - ripple)
    ..quadraticBezierTo(-s * 2.0, -s * 0.8, -s * 2.4, -s * 0.35 + ripple)
    ..quadraticBezierTo(-s * 1.2, -s * 0.4, -s * 0.2, -s * 0.2)
    ..close();
  canvas
    ..drawPath(cape, Paint()..color = const Color(0xFF4A2763))
    ..drawPath(cape, rim);

  // Body sitting side-saddle on the broom, skirt draped over it.
  final body = Path()
    ..moveTo(-s * 0.55, -s * 1.75)
    ..quadraticBezierTo(s * 0.35, -s * 1.9, s * 0.45, -s * 1.0)
    ..quadraticBezierTo(s * 0.9, -s * 0.1, s * 0.6, s * 0.8)
    ..lineTo(-s * 0.9, s * 0.7)
    ..quadraticBezierTo(-s * 0.7, -s * 0.4, -s * 0.55, -s * 1.75)
    ..close();
  canvas
    ..drawPath(body, robePaint)
    ..drawPath(body, rim);
  // Striped stockings and a pointed boot dangling below.
  final leg = Paint()
    ..color = const Color(0xFF8E44AD)
    ..strokeWidth = math.max(1.2, s * 0.22)
    ..strokeCap = StrokeCap.round;
  final swing = math.sin(time * 2.5) * s * 0.12;
  canvas.drawLine(Offset(s * 0.1, s * 0.75), Offset(s * 0.35 + swing, s * 1.45), leg);
  canvas.drawPath(
    Path()
      ..moveTo(s * 0.2 + swing, s * 1.35)
      ..lineTo(s * 0.95 + swing, s * 1.45)
      ..quadraticBezierTo(s * 1.15 + swing, s * 1.25, s * 1.0 + swing, s * 1.15)
      ..lineTo(s * 0.4 + swing, s * 1.55)
      ..close(),
    robePaint,
  );
  // Arm reaching forward to hold the broom.
  canvas.drawLine(
    Offset(s * 0.2, -s * 1.25),
    Offset(s * 1.35, -s * 0.15),
    Paint()
      ..color = robe
      ..strokeWidth = math.max(1.5, s * 0.32)
      ..strokeCap = StrokeCap.round,
  );
  const skin = Color(0xFF8BC34A);
  canvas.drawCircle(Offset(s * 1.4, -s * 0.12), s * 0.16, Paint()..color = skin);

  // Head: green face, long nose, wild hair, and her hat.
  final head = Offset(s * 0.05, -s * 2.15);
  final hair = Paint()
    ..color = const Color(0xFFE64A19)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = math.max(1, s * 0.12);
  for (var i = 0; i < 4; i++) {
    final wave = math.sin(time * 8 + i) * s * 0.15;
    canvas.drawLine(
      head + Offset(-s * 0.25, -s * 0.05 + i * s * 0.12),
      head + Offset(-s * 1.0, s * 0.05 + i * s * 0.2 + wave),
      hair,
    );
  }
  canvas
    ..drawCircle(head, s * 0.42, Paint()..color = skin)
    ..drawPath(
      Path()
        ..moveTo(head.dx + s * 0.3, head.dy - s * 0.05)
        ..lineTo(head.dx + s * 0.75, head.dy + s * 0.12)
        ..lineTo(head.dx + s * 0.32, head.dy + s * 0.15)
        ..close(),
      Paint()..color = skin,
    )
    ..drawCircle(head + Offset(s * 0.18, -s * 0.08), s * 0.06, Paint()..color = Colors.black);
  // Hat: a wide brim and a tall crooked cone, with a purple band.
  final brim = Rect.fromCenter(center: head + Offset(0, -s * 0.32), width: s * 1.7, height: s * 0.32);
  final cone = Path()
    ..moveTo(head.dx - s * 0.5, head.dy - s * 0.36)
    ..lineTo(head.dx + s * 0.45, head.dy - s * 0.36)
    ..quadraticBezierTo(head.dx + s * 0.1, head.dy - s * 1.2, head.dx - s * 0.75, head.dy - s * 1.7)
    ..quadraticBezierTo(head.dx - s * 0.35, head.dy - s * 1.0, head.dx - s * 0.5, head.dy - s * 0.36)
    ..close();
  canvas
    ..drawOval(brim, robePaint)
    ..drawOval(brim, rim)
    ..drawPath(cone, robePaint)
    ..drawPath(cone, rim)
    ..drawLine(
      Offset(head.dx - s * 0.47, head.dy - s * 0.48),
      Offset(head.dx + s * 0.4, head.dy - s * 0.48),
      Paint()
        ..color = const Color(0xFF9C27B0)
        ..strokeWidth = math.max(1, s * 0.14),
    )
    ..restore();
}

/// A jack-o'-lantern sitting in the bottom-left corner, its face glowing
/// with a flickering candle.
void _paintPumpkin(Canvas canvas, Size size, double time) {
  final r = math.max(18.0, size.shortestSide * 0.045);
  final centre = Offset(r * 1.5, size.height - r * 1.05);
  final flicker = 0.75 + 0.15 * math.sin(time * 9) + 0.1 * math.sin(time * 23.7);

  // Warm glow on the ground around it.
  canvas.drawCircle(
    centre,
    r * 2.4,
    Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFF9100).withValues(alpha: 0.28 * flicker),
          const Color(0x00FF9100),
        ],
      ).createShader(Rect.fromCircle(center: centre, radius: r * 2.4)),
  );

  // Body: overlapping ribbed lobes, darker at the sides.
  final body = Rect.fromCenter(center: centre, width: r * 2.3, height: r * 1.8);
  for (final (dx, w, shade) in [
    (-0.62, 0.95, 0.25),
    (0.62, 0.95, 0.25),
    (-0.3, 1.05, 0.1),
    (0.3, 1.05, 0.1),
    (0.0, 1.1, 0.0),
  ]) {
    final lobe = Rect.fromCenter(center: centre + Offset(dx * r, 0), width: w * r, height: r * 1.8);
    canvas
      ..drawOval(lobe, Paint()..color = Color.lerp(const Color(0xFFF57C00), Colors.black, shade)!)
      ..drawOval(
        lobe,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, r * 0.04)
          ..color = const Color(0xFFBF360C).withValues(alpha: 0.6),
      );
  }
  // Highlight.
  canvas.drawOval(
    Rect.fromCenter(center: centre + Offset(-r * 0.45, -r * 0.45), width: r * 0.4, height: r * 0.25),
    Paint()..color = Colors.white.withValues(alpha: 0.18),
  );

  // Stem and a curly vine.
  canvas
    ..drawPath(
      Path()
        ..moveTo(centre.dx - r * 0.12, body.top + r * 0.1)
        ..lineTo(centre.dx - r * 0.05, body.top - r * 0.35)
        ..lineTo(centre.dx + r * 0.2, body.top - r * 0.38)
        ..lineTo(centre.dx + r * 0.14, body.top + r * 0.12)
        ..close(),
      Paint()..color = const Color(0xFF5D4037),
    )
    ..drawPath(
      Path()
        ..moveTo(centre.dx + r * 0.15, body.top - r * 0.2)
        ..quadraticBezierTo(centre.dx + r * 0.7, body.top - r * 0.6, centre.dx + r * 0.6, body.top - r * 0.15)
        ..quadraticBezierTo(centre.dx + r * 0.5, body.top + r * 0.05, centre.dx + r * 0.75, body.top),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r * 0.06)
        ..color = const Color(0xFF558B2F),
    );

  // Carved face, lit from inside.
  final glow = Paint()..color = Color.lerp(const Color(0xFFFFC107), const Color(0xFFFFF59D), flicker - 0.6)!;
  final halo = Paint()
    ..color = const Color(0xFFFFD54F).withValues(alpha: 0.35 * flicker)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
  Path eye(double dx) => Path()
    ..moveTo(centre.dx + dx * r, centre.dy - r * 0.45)
    ..lineTo(centre.dx + (dx + 0.22) * r, centre.dy - r * 0.08)
    ..lineTo(centre.dx + (dx - 0.22) * r, centre.dy - r * 0.08)
    ..close();
  final nose = Path()
    ..moveTo(centre.dx, centre.dy - r * 0.05)
    ..lineTo(centre.dx + r * 0.12, centre.dy + r * 0.15)
    ..lineTo(centre.dx - r * 0.12, centre.dy + r * 0.15)
    ..close();
  // A zigzag grin with two teeth.
  final mouth = Path()
    ..moveTo(centre.dx - r * 0.7, centre.dy + r * 0.25)
    ..quadraticBezierTo(centre.dx, centre.dy + r * 0.45, centre.dx + r * 0.7, centre.dy + r * 0.25)
    ..lineTo(centre.dx + r * 0.5, centre.dy + r * 0.6)
    ..lineTo(centre.dx + r * 0.3, centre.dy + r * 0.48)
    ..lineTo(centre.dx + r * 0.15, centre.dy + r * 0.66)
    ..lineTo(centre.dx - r * 0.15, centre.dy + r * 0.66)
    ..lineTo(centre.dx - r * 0.3, centre.dy + r * 0.48)
    ..lineTo(centre.dx - r * 0.5, centre.dy + r * 0.6)
    ..close();
  for (final part in [eye(-0.42), eye(0.42), nose, mouth]) {
    canvas
      ..drawPath(part, halo)
      ..drawPath(part, glow);
  }
}
