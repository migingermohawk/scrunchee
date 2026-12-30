import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../../services/seasonal/season_labels.dart';
import '../../services/seasonal/seasonal_content_provider.dart';
import '../../services/seasonal/seasons.dart';
import '../../theme/mono_tokens.dart';
import '../../utils/platform_detector.dart';

part 'cupids.dart';
part 'easter.dart';
part 'fireworks.dart';
part 'halloween.dart';
part 'summer.dart';

/// Feature 48 / BACKLOG-AA31: the season whose effect is showing, for the
/// poster cards underneath to add their small static touch (snow along the
/// top, a cobweb corner, an egg). Only Home and Discovery provide one, so
/// cards anywhere else stay plain.
class SeasonalEffectScope extends InheritedWidget {
  final Season? season;

  const SeasonalEffectScope({super.key, required this.season, required super.child});

  static Season? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SeasonalEffectScope>()?.season;

  @override
  bool updateShouldNotify(SeasonalEffectScope oldWidget) => oldWidget.season != season;
}

/// Wraps a screen (Home, Discovery) with the active season's effect: a
/// particle overlay over [child] plus [SeasonalEffectScope] for its cards.
/// Nothing at all while effects are off, no season is on, or the OS asks for
/// reduced motion.
///
/// The overlay never takes taps or focus ([IgnorePointer], no focus nodes),
/// repaints on its own layer ([RepaintBoundary]) from one ticker capped at
/// ~30fps, and pauses whenever its [TickerMode] does — the tab is hidden
/// (main screen's IndexedStack) or a route covers it (playback). Android TV
/// gets half the particles.
class SeasonalEffectsLayer extends StatelessWidget {
  final Widget child;

  /// Test hook: the season to show, bypassing the provider.
  final Season? debugSeason;

  const SeasonalEffectsLayer({super.key, required this.child, this.debugSeason});

  @override
  Widget build(BuildContext context) {
    final season = debugSeason ?? context.select<SeasonalContentProvider?, Season?>((p) => p?.effectSeason);
    final on = season != null && !MediaQuery.disableAnimationsOf(context);
    // Same shape on or off, so a season starting (or effects switching on)
    // never remounts the screen underneath — only the overlay comes and goes.
    return SeasonalEffectScope(
      season: on ? season : null,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          if (on)
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: _SeasonalParticles(season: season, density: PlatformDetector.isTV() ? 0.5 : 1.0),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SeasonalParticles extends StatefulWidget {
  final Season season;
  final double density;

  const _SeasonalParticles({required this.season, required this.density});

  @override
  State<_SeasonalParticles> createState() => _SeasonalParticlesState();
}

class _SeasonalParticlesState extends State<_SeasonalParticles> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late SeasonalScene _scene;
  final _repaint = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  Duration _lastPaint = Duration.zero;

  /// ~30fps: plenty for drifting particles, half the work of 60.
  static const _frameInterval = Duration(milliseconds: 33);

  @override
  void initState() {
    super.initState();
    _scene = SeasonalScene(widget.season, density: widget.density);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(_SeasonalParticles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.season != widget.season || oldWidget.density != widget.density) {
      _scene = SeasonalScene(widget.season, density: widget.density);
    }
  }

  void _onTick(Duration elapsed) {
    if (elapsed - _lastPaint < _frameInterval) return;
    // A long gap (ticker muted while the tab was hidden) mustn't teleport
    // every particle: cap the step.
    final dt = math.min((elapsed - _last).inMicroseconds / 1e6, 0.1);
    _last = elapsed;
    _lastPaint = elapsed;
    _scene.step(dt);
    _repaint.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ScenePainter(_scene, _repaint), size: Size.infinite);
}

class _ScenePainter extends CustomPainter {
  final SeasonalScene scene;

  _ScenePainter(this.scene, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) => scene.paint(canvas, size);

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) => oldDelegate.scene != scene;
}

enum _Shape { snowflake, confetti, heart, egg, butterfly, ember, leaf }

/// One particle, in screen fractions (0–1 across and down) so a resize just
/// rescales the scene.
class _Particle {
  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
  double size = 1;
  double rotation = 0;
  double spin = 0;
  double phase = 0;
  Color color = Colors.white;
}

/// A bat crossing (Halloween) or Santa's sleigh (Christmas).
class _Burst {
  final double x;
  final double y;
  final Color color;
  double age = 0;

  _Burst(this.x, this.y, this.color);
}

/// The simulation and drawing for one season — kept free of widgets so it can
/// be stepped and painted directly in tests.
class SeasonalScene {
  final Season season;
  final List<_Particle> _particles;
  final _random = math.Random(48);
  final _bursts = <_Burst>[];
  double _time = 0;
  double _nextBurst = 4;

  /// Halloween's spider: seconds since it started lowering itself from the
  /// top-left web, or null while it's hidden; and when it next comes down.
  double? _spiderAge;
  double _nextSpider = 9;

  /// How long one spider visit lasts: down, hang about, back up.
  static const _spiderVisit = 9.0;
  final _Shape _shape;

  /// Each season's extras besides its particles — the same setup as
  /// Halloween (cobwebs, bats, spider) and Christmas (sleigh): fireworks
  /// (Bonfire Night, New Year, which also spells HAPPY NEW YEAR), cupids
  /// (Valentine's), bunnies and daffodils (Easter), the sun and a banner
  /// plane (Summer holidays). Null for the seasons without that extra.
  late final _FireworksShow? _fireworks;
  late final _Cupids? _cupids;
  late final _EasterBunnies? _bunnies;
  late final _SummerSky? _summer;

  SeasonalScene(this.season, {double density = 1.0})
    : _shape = _shapeFor(season),
      _particles = List.generate((_countFor(season) * density).round(), (_) => _Particle()) {
    for (final p in _particles) {
      _spawn(p, anywhere: true);
    }
    _fireworks = season == Season.bonfire || season == Season.newYear
        ? _FireworksShow(_random, newYear: season == Season.newYear, density: density)
        : null;
    _cupids = season == Season.valentines ? _Cupids(_random) : null;
    _bunnies = season == Season.easter ? _EasterBunnies(_random) : null;
    _summer = season == Season.summer ? _SummerSky(_random, bannerText: '${Season.summer.label}!') : null;
  }

  static _Shape _shapeFor(Season season) => switch (season) {
    Season.christmas => _Shape.snowflake,
    Season.halloween => _Shape.leaf,
    Season.newYear => _Shape.confetti,
    Season.valentines => _Shape.heart,
    Season.easter => _Shape.egg,
    Season.summer => _Shape.butterfly,
    Season.bonfire => _Shape.ember,
  };

  static int _countFor(Season season) => switch (season) {
    Season.christmas => 60,
    // A few leaves tumbling down; the cobwebs and the bat do the rest.
    Season.halloween => 14,
    Season.newYear => 40,
    Season.valentines => 16,
    // A few eggs tumbling down; the bunnies and daffodils do the rest.
    Season.easter => 12,
    Season.summer => 9,
    Season.bonfire => 34,
  };

  int get particleCount => _particles.length;

  /// Whether Halloween's spider is down from its web right now.
  @visibleForTesting
  bool get spiderVisible => _spiderAge != null;

  /// Fireworks in the air (rockets and bursts) — Bonfire Night, New Year.
  @visibleForTesting
  int get fireworksActive => _fireworks?.activeCount ?? 0;

  /// Whether New Year's HAPPY NEW YEAR firework is showing.
  @visibleForTesting
  bool get happyNewYearShowing => _fireworks?.textShowing ?? false;

  /// Cupids' arrows in flight (Valentine's).
  @visibleForTesting
  int get arrowsInFlight => _cupids?.arrowsInFlight ?? 0;

  /// Whether Easter's bunnies are hopping across.
  @visibleForTesting
  bool get bunniesHopping => _bunnies?.hopping ?? false;

  /// Whether the summer banner plane is crossing.
  @visibleForTesting
  bool get bannerPlaneFlying => _summer?.flying ?? false;

  /// Whether the particle drifts upwards (hearts, butterflies, embers)
  /// rather than falling.
  bool get _rises => switch (_shape) {
    _Shape.heart || _Shape.butterfly || _Shape.ember => true,
    _ => false,
  };

  List<Color> get _palette => switch (season) {
    Season.christmas => const [Color(0xFFFFFFFF), Color(0xFFE8F4FF)],
    // Autumn leaves: orange, rust, brown, mustard.
    Season.halloween => const [Color(0xFFD9822B), Color(0xFFB5442C), Color(0xFF8B5A2B), Color(0xFFE0A83A)],
    Season.newYear => const [
      Color(0xFFFFD54F),
      Color(0xFFFF6E9C),
      Color(0xFF7FDBFF),
      Color(0xFFB4F07A),
      Color(0xFFE0B0FF),
    ],
    Season.valentines => const [Color(0xFFFF5C8A), Color(0xFFFF8FB1), Color(0xFFE0245E)],
    // Plain milk chocolate twice as often as each foil.
    Season.easter => const [_chocolate, _chocolate, ..._easterFoils],
    Season.summer => const [
      Color(0xFFFF9800),
      Color(0xFF42A5F5),
      Color(0xFFEC407A),
      Color(0xFFFFEB3B),
      Color(0xFF66BB6A),
    ],
    Season.bonfire => const [Color(0xFFFFB347), Color(0xFFFF7A1A), Color(0xFFFFD27A)],
  };

  double _rand(double min, double max) => min + _random.nextDouble() * (max - min);

  void _spawn(_Particle p, {bool anywhere = false}) {
    final palette = _palette;
    p
      ..x = _rand(0, 1)
      ..y = anywhere ? _rand(0, 1) : (_rises ? _rand(1.02, 1.1) : _rand(-0.1, -0.02))
      ..phase = _rand(0, math.pi * 2)
      ..rotation = _rand(0, math.pi * 2)
      ..spin = _rand(-2, 2)
      ..color = palette[_random.nextInt(palette.length)];
    switch (_shape) {
      case _Shape.snowflake:
        p
          ..size = _rand(1.5, 4)
          ..vy = _rand(0.03, 0.08)
          ..vx = _rand(-0.01, 0.01);
      case _Shape.confetti:
        p
          ..size = _rand(3, 6)
          ..vy = _rand(0.06, 0.12)
          ..vx = _rand(-0.02, 0.02);
      case _Shape.egg:
        // A fraction of the screen's short side, like the leaves.
        p
          ..size = _rand(0.036, 0.052)
          ..vy = _rand(0.04, 0.07)
          ..vx = _rand(-0.01, 0.01)
          ..spin = _rand(-1.4, 1.4);
      case _Shape.heart:
        p
          ..size = _rand(6, 12)
          ..vy = -_rand(0.025, 0.05)
          ..vx = 0;
      case _Shape.butterfly:
        p
          ..size = _rand(0.038, 0.054)
          ..vy = -_rand(0.015, 0.03)
          ..vx = _rand(-0.02, 0.02);
      case _Shape.ember:
        p
          ..size = _rand(1.2, 3)
          ..vy = -_rand(0.04, 0.09)
          ..vx = _rand(-0.01, 0.01);
      case _Shape.leaf:
        // A fraction of the screen's short side (see paint), so leaves read
        // as leaves on a 4K TV as well as a phone.
        p
          ..size = _rand(0.02, 0.035)
          ..vy = _rand(0.035, 0.07)
          ..vx = _rand(-0.015, 0.02)
          ..spin = _rand(-1.6, 1.6);
    }
  }

  /// Advance the scene by [dt] seconds.
  void step(double dt) {
    _time += dt;
    for (final p in _particles) {
      p
        ..y += p.vy * dt
        ..x +=
            (p.vx +
                math.sin(_time * 1.3 + p.phase) *
                    switch (_shape) {
                      _Shape.leaf => 0.035,
                      _Shape.butterfly => 0.06,
                      _ => 0.012,
                    }) *
            dt
        ..rotation += p.spin * dt;
      final gone = _rises ? p.y < -0.08 : p.y > 1.08;
      if (gone || p.x < -0.1 || p.x > 1.1) _spawn(p);
    }

    _fireworks?.step(dt);
    _cupids?.step(dt);
    _bunnies?.step(dt);
    _summer?.step(dt);

    // Occasional extras: a bat (Halloween), or Santa's sleigh and reindeer
    // crossing (Christmas).
    final burstEvery = switch (season) {
      Season.halloween => 11.0,
      Season.christmas => 25.0,
      _ => null,
    };
    if (burstEvery != null) {
      _nextBurst -= dt;
      if (_nextBurst <= 0) {
        _nextBurst = burstEvery * _rand(0.7, 1.3);
        _bursts.add(
          _Burst(
            season == Season.halloween ? -0.15 : _rand(0.15, 0.85),
            season == Season.halloween ? _rand(0.12, 0.4) : _rand(0.1, 0.28),
            const Color(0xFF1A1424),
          ),
        );
      }
      if (season == Season.halloween) _stepSpider(dt);
      for (final b in _bursts) {
        b.age += dt;
      }
      _bursts.removeWhere((b) => b.age > (season == Season.halloween ? 8 : _sleighCrossing));
    }
  }

  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (season) {
      case Season.summer:
        _paintSunGlare(canvas, size);
      case Season.halloween:
        _paintCornerWebs(canvas, size);
      case Season.bonfire:
        _paintBonfireGlow(canvas, size);
      default:
        break;
    }

    final paint = Paint()..isAntiAlias = true;
    for (final p in _particles) {
      final offset = Offset(p.x * size.width, p.y * size.height);
      switch (_shape) {
        case _Shape.snowflake:
          paint
            ..style = PaintingStyle.fill
            ..color = p.color.withValues(alpha: 0.75);
          canvas.drawCircle(offset, p.size, paint);
        case _Shape.confetti:
          paint
            ..style = PaintingStyle.fill
            ..color = p.color.withValues(alpha: 0.85);
          canvas
            ..save()
            ..translate(offset.dx, offset.dy)
            // Flip as it falls: squash one axis with the spin.
            ..rotate(p.rotation)
            ..scale(1, math.cos(p.rotation * 2).abs() * 0.8 + 0.2)
            // Sized up with the screen so it still reads on a TV.
            ..scale(math.max(1, size.shortestSide / 600))
            ..drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5), paint)
            ..restore();
        case _Shape.egg:
          canvas
            ..save()
            ..translate(offset.dx, offset.dy)
            ..rotate(math.sin(p.rotation) * 0.9);
          _paintChocolateEgg(
            canvas,
            math.max(14.0, p.size * size.shortestSide),
            foil: p.color == _chocolate ? null : p.color,
            alpha: 0.95,
          );
          canvas.restore();
        case _Shape.heart:
          paint
            ..style = PaintingStyle.fill
            ..color = p.color.withValues(alpha: 0.55 + 0.25 * math.sin(_time * 2 + p.phase).abs());
          canvas
            ..save()
            ..translate(offset.dx + math.sin(_time + p.phase) * 8, offset.dy)
            ..scale(math.max(1, size.shortestSide / 500))
            ..drawPath(_heartPath(p.size), paint)
            ..restore();
        case _Shape.butterfly:
          canvas
            ..save()
            ..translate(offset.dx, offset.dy)
            ..rotate(math.sin(_time * 0.7 + p.phase) * 0.35);
          _paintButterfly(
            canvas,
            math.max(14.0, p.size * size.shortestSide),
            (math.sin(_time * 12 + p.phase) + 1) / 2,
            p.color,
          );
          canvas.restore();
        case _Shape.ember:
          // Fades as it climbs, flickers on the way.
          final fade = p.y.clamp(0.0, 1.0);
          final flicker = 0.6 + 0.4 * math.sin(_time * 9 + p.phase);
          paint
            ..style = PaintingStyle.fill
            ..color = p.color.withValues(alpha: 0.18 * fade * flicker);
          canvas.drawCircle(offset, p.size * 3, paint);
          paint.color = p.color.withValues(alpha: 0.9 * fade * flicker);
          canvas.drawCircle(offset, p.size, paint);
        case _Shape.leaf:
          // Tumbles: spins and flips (one axis squashed with the spin).
          paint
            ..style = PaintingStyle.fill
            ..color = p.color.withValues(alpha: 0.85);
          canvas
            ..save()
            ..translate(offset.dx, offset.dy)
            ..rotate(p.rotation)
            ..scale(1, math.cos(p.rotation * 1.5).abs() * 0.7 + 0.3);
          final leaf = math.max(16.0, p.size * size.shortestSide);
          canvas.drawPath(_leafPath(leaf), paint);
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1, leaf / 14)
            ..color = Colors.black.withValues(alpha: 0.3);
          canvas
            ..drawLine(Offset(0, leaf * 0.55), Offset(0, -leaf * 0.45), paint)
            ..restore();
      }
    }

    if (season == Season.newYear) _paintSparkles(canvas, size);
    _fireworks?.paint(canvas, size, _time);
    _cupids?.paint(canvas, size, _time);
    _bunnies?.paint(canvas, size, _time);
    _summer?.paint(canvas, size, _time);
    for (final b in _bursts) {
      switch (season) {
        case Season.christmas:
          _paintSleigh(canvas, size, b);
        default:
          _paintBat(canvas, size, b);
      }
    }
  }

  /// Bonfire Night: a warm, flickering glow along the bottom of the screen,
  /// where the embers rise from.
  void _paintBonfireGlow(Canvas canvas, Size size) {
    final flicker = 0.8 + 0.12 * math.sin(_time * 7) + 0.08 * math.sin(_time * 13.3);
    final height = size.height * 0.22;
    final rect = Rect.fromLTWH(0, size.height - height, size.width, height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            const Color(0xFFFF6D00).withValues(alpha: 0.26 * flicker),
            const Color(0xFFFF9100).withValues(alpha: 0.1 * flicker),
            const Color(0x00FF9100),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
  }

  /// A pointed leaf, stem at the bottom, about [s] tall.
  static Path _leafPath(double s) => Path()
    ..moveTo(0, -s * 0.5)
    ..quadraticBezierTo(s * 0.45, -s * 0.15, 0, s * 0.45)
    ..quadraticBezierTo(-s * 0.45, -s * 0.15, 0, -s * 0.5)
    ..close()
    ..moveTo(0, s * 0.45)
    ..lineTo(0, s * 0.6);

  static Path _heartPath(double s) => Path()
    ..moveTo(0, s * 0.3)
    ..cubicTo(-s, -s * 0.4, -s * 0.4, -s, 0, -s * 0.45)
    ..cubicTo(s * 0.4, -s, s, -s * 0.4, 0, s * 0.3)
    ..close();

  void _paintSunGlare(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.92, size.height * 0.02);
    final radius = size.shortestSide * 0.7;
    final pulse = 0.14 + 0.04 * math.sin(_time * 0.6);
    final shader = RadialGradient(
      colors: [
        const Color(0xFFFFF3B0).withValues(alpha: pulse),
        const Color(0xFFFFD27A).withValues(alpha: pulse * 0.4),
        const Color(0x00FFD27A),
      ],
      stops: const [0, 0.35, 1],
    ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, Paint()..shader = shader);
  }

  void _stepSpider(double dt) {
    final age = _spiderAge;
    if (age == null) {
      _nextSpider -= dt;
      if (_nextSpider <= 0) _spiderAge = 0;
    } else if (age + dt > _spiderVisit) {
      _spiderAge = null;
      _nextSpider = _rand(14, 24);
    } else {
      _spiderAge = age + dt;
    }
  }

  void _paintCornerWebs(Canvas canvas, Size size) {
    final radius = size.shortestSide * 0.16;
    paintCobweb(canvas, Offset.zero, radius, quarter: 0, alpha: 0.28);
    paintCobweb(canvas, Offset(size.width, 0), radius, quarter: 1, alpha: 0.28);
    if (_spiderAge case final age?) _paintSpider(canvas, size, radius, age);
    _paintPumpkin(canvas, size, _time);
  }

  /// The spider lowers itself on a thread from the top-left web, hangs there
  /// swaying and wiggling its legs, then climbs back up.
  void _paintSpider(Canvas canvas, Size size, double webRadius, double age) {
    const down = 2.5;
    const up = 2.5;
    final drop = webRadius * 1.7;
    final double lowered;
    if (age < down) {
      lowered = Curves.easeOut.transform(age / down);
    } else if (age > _spiderVisit - up) {
      lowered = 1 - Curves.easeIn.transform((age - (_spiderVisit - up)) / up);
    } else {
      // Hanging: a little bounce on the thread.
      lowered = 1 + 0.03 * math.sin((age - down) * 3);
    }
    final s = math.max(9.0, size.shortestSide * 0.018);
    final anchor = Offset(webRadius * 0.45, webRadius * 0.25);
    final sway = math.sin(age * 1.6) * s * 0.8;
    final body = Offset(anchor.dx + sway, anchor.dy + drop * lowered);

    canvas.drawLine(
      anchor,
      body - Offset(0, s * 1.2),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = 0.8,
    );

    final legPaint = Paint()
      ..color = const Color(0xFF3A2C4A)
      ..strokeWidth = math.max(1, s * 0.22)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    // Eight legs, four a side, each bent at the knee; they wiggle out of step.
    for (var i = 0; i < 4; i++) {
      final wiggle = math.sin(age * 8 + i * 1.3) * 0.25;
      final a = -0.9 + i * 0.6 + wiggle;
      for (final side in [-1.0, 1.0]) {
        final hip = body + Offset(side * s * 0.4, s * (i - 1.5) * 0.25);
        final knee = hip + Offset(side * math.cos(a) * s * 1.3, math.sin(a) * s * 1.3 - s * 0.6);
        final foot = knee + Offset(side * s * 0.5, s * 1.2);
        canvas.drawPath(
          Path()
            ..moveTo(hip.dx, hip.dy)
            ..lineTo(knee.dx, knee.dy)
            ..lineTo(foot.dx, foot.dy),
          legPaint,
        );
      }
    }
    final bodyPaint = Paint()..color = const Color(0xFF2A2036);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, s * 0.1)
      ..color = const Color(0xFF9A82C4).withValues(alpha: 0.55);
    final abdomen = Rect.fromCenter(center: body - Offset(0, s * 0.5), width: s * 1.6, height: s * 1.9);
    final head = body + Offset(0, s * 0.75);
    canvas
      // Abdomen above (it hangs head-down from the thread), head below,
      // with the same moonlit rim as the bats.
      ..drawOval(abdomen, bodyPaint)
      ..drawOval(abdomen, rim)
      ..drawCircle(head, s * 0.6, bodyPaint)
      ..drawCircle(head, s * 0.6, rim)
      // A purple sheen so it shows up on the dark background.
      ..drawOval(
        Rect.fromCenter(center: body - Offset(s * 0.3, s * 0.85), width: s * 0.5, height: s * 0.7),
        Paint()..color = const Color(0xFF7E5BA6).withValues(alpha: 0.6),
      );
    final eye = Paint()..color = const Color(0xFFFF8A3C);
    canvas
      ..drawCircle(body + Offset(-s * 0.22, s * 0.95), s * 0.13, eye)
      ..drawCircle(body + Offset(s * 0.22, s * 0.95), s * 0.13, eye);
  }

  void _paintSparkles(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    for (var i = 0; i < 8; i++) {
      final twinkle = math.sin(_time * 2.2 + i * 1.7);
      if (twinkle <= 0) continue;
      // Fixed spots, spread by a cheap hash of the index.
      final x = ((i * 0.618034) % 1) * size.width;
      final y = ((i * 0.381966 + 0.1) % 0.6) * size.height;
      final r = 5 * twinkle;
      paint.color = const Color(0xFFFFF6D6).withValues(alpha: 0.85 * twinkle);
      final star = Path()
        ..moveTo(x, y - r)
        ..lineTo(x + r * 0.22, y - r * 0.22)
        ..lineTo(x + r, y)
        ..lineTo(x + r * 0.22, y + r * 0.22)
        ..lineTo(x, y + r)
        ..lineTo(x - r * 0.22, y + r * 0.22)
        ..lineTo(x - r, y)
        ..lineTo(x - r * 0.22, y - r * 0.22)
        ..close();
      canvas.drawPath(star, paint);
    }
  }

  /// Seconds Santa's sleigh takes to cross the screen.
  static const _sleighCrossing = 10.0;

  /// Santa's sleigh pulled by four reindeer (Rudolph leading, red nose),
  /// crossing left to right on a gentle rising arc with a gold sparkle trail.
  /// Everything is sized off one unit [s] so it reads on a phone and a TV.
  void _paintSleigh(Canvas canvas, Size size, _Burst b) {
    final s = math.max(12.0, size.shortestSide * 0.028);
    // The whole team spans about -2s (sleigh back) to +14.5s (Rudolph's
    // nose): start and finish fully off-screen.
    final t = b.age / _sleighCrossing;
    final x = -15 * s + t * (size.width + 18 * s);
    final y = b.y * size.height - math.sin(t * math.pi) * size.height * 0.04;
    final gallop = b.age * 9;

    canvas
      ..save()
      ..translate(x, y);

    // Sparkle trail behind the sleigh.
    final sparkle = Paint();
    for (var i = 1; i <= 7; i++) {
      final fade = 1 - i / 8;
      sparkle.color = const Color(0xFFFFE08A).withValues(alpha: 0.75 * fade);
      canvas.drawCircle(
        Offset(-1.6 * s - i * 0.9 * s, 0.6 * s + math.sin(gallop * 0.5 + i) * 0.35 * s),
        s * 0.16 * fade + 0.6,
        sparkle,
      );
    }

    final reins = Paint()
      ..color = const Color(0xFF6B4A2B)
      ..strokeWidth = math.max(1, s * 0.07)
      ..style = PaintingStyle.stroke;
    const reindeer = 4;
    for (var k = 0; k < reindeer; k++) {
      final rx = 3.6 * s + k * 2.9 * s;
      final bob = math.sin(gallop + k * 0.9) * 0.18 * s;
      canvas.drawLine(Offset(0.9 * s, -0.2 * s), Offset(rx - 0.6 * s, -0.2 * s + bob), reins);
      _paintReindeer(canvas, Offset(rx, bob), s, gallop + k * 0.9, rudolph: k == reindeer - 1);
    }

    // Santa, behind the sleigh's front.
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-1.0 * s, -1.5 * s, 1.3 * s, 1.5 * s), Radius.circular(0.4 * s)),
        Paint()..color = const Color(0xFFC62828),
      )
      ..drawCircle(Offset(-0.35 * s, -1.75 * s), 0.38 * s, Paint()..color = const Color(0xFFF2C6A0))
      // Beard.
      ..drawCircle(Offset(-0.25 * s, -1.5 * s), 0.32 * s, Paint()..color = Colors.white)
      // Hat, flopping back, with its bobble.
      ..drawPath(
        Path()
          ..moveTo(-0.75 * s, -1.95 * s)
          ..lineTo(0.05 * s, -1.95 * s)
          ..lineTo(-1.05 * s, -2.6 * s)
          ..close(),
        Paint()..color = const Color(0xFFC62828),
      )
      ..drawCircle(Offset(-1.1 * s, -2.6 * s), 0.16 * s, Paint()..color = Colors.white)
      ..drawRect(Rect.fromLTWH(-0.78 * s, -2.02 * s, 0.86 * s, 0.14 * s), Paint()..color = Colors.white);

    // Sleigh: red body with a curled front and a gold runner.
    final body = Path()
      ..moveTo(-1.8 * s, -0.9 * s)
      ..lineTo(0.7 * s, -0.9 * s)
      ..quadraticBezierTo(1.4 * s, -0.9 * s, 1.2 * s, -1.4 * s)
      ..quadraticBezierTo(1.6 * s, -0.6 * s, 1.1 * s, 0.1 * s)
      ..lineTo(-1.5 * s, 0.1 * s)
      ..quadraticBezierTo(-2.0 * s, 0.1 * s, -1.8 * s, -0.9 * s)
      ..close();
    final runner = Paint()
      ..color = const Color(0xFFE6B84A)
      ..strokeWidth = math.max(1.2, s * 0.12)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(body, Paint()..color = const Color(0xFFB71C1C))
      ..drawPath(
        Path()
          ..moveTo(-1.9 * s, 0.55 * s)
          ..lineTo(1.3 * s, 0.55 * s)
          ..quadraticBezierTo(1.9 * s, 0.55 * s, 1.8 * s, 0.05 * s),
        runner,
      )
      ..drawLine(Offset(-1.2 * s, 0.1 * s), Offset(-1.2 * s, 0.55 * s), runner)
      ..drawLine(Offset(0.6 * s, 0.1 * s), Offset(0.6 * s, 0.55 * s), runner)
      ..restore();
  }

  void _paintReindeer(Canvas canvas, Offset at, double s, double phase, {required bool rudolph}) {
    final brown = Paint()..color = const Color(0xFF8D5A3B);
    final legs = Paint()
      ..color = const Color(0xFF6D4129)
      ..strokeWidth = math.max(1, s * 0.13)
      ..strokeCap = StrokeCap.round;
    final antlers = Paint()
      ..color = const Color(0xFFD7B98E)
      ..strokeWidth = math.max(1, s * 0.09)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    // Legs: front and back pairs swinging out of step — a flying gallop.
    final swing = math.sin(phase) * 0.45 * s;
    for (final (hip, dir) in [(-0.6 * s, 1.0), (0.6 * s, -1.0)]) {
      canvas
        ..drawLine(Offset(hip, 0.1 * s), Offset(hip + swing * dir, 0.9 * s), legs)
        ..drawLine(Offset(hip + 0.15 * s, 0.1 * s), Offset(hip + 0.15 * s - swing * dir * 0.6, 0.85 * s), legs);
    }
    canvas
      ..drawOval(Rect.fromCenter(center: Offset.zero, width: 2.0 * s, height: 0.85 * s), brown)
      // Neck and head.
      ..drawLine(
        Offset(0.75 * s, -0.15 * s),
        Offset(1.1 * s, -0.75 * s),
        Paint()
          ..color = brown.color
          ..strokeWidth = 0.4 * s
          ..strokeCap = StrokeCap.round,
      )
      ..drawOval(Rect.fromCenter(center: Offset(1.3 * s, -0.85 * s), width: 0.75 * s, height: 0.42 * s), brown)
      // Antlers.
      ..drawPath(
        Path()
          ..moveTo(1.1 * s, -1.0 * s)
          ..lineTo(0.85 * s, -1.6 * s)
          ..moveTo(0.95 * s, -1.3 * s)
          ..lineTo(0.65 * s, -1.4 * s)
          ..moveTo(1.25 * s, -1.0 * s)
          ..lineTo(1.2 * s, -1.65 * s)
          ..moveTo(1.22 * s, -1.35 * s)
          ..lineTo(1.45 * s, -1.55 * s),
        antlers,
      )
      // Tail.
      ..drawCircle(Offset(-1.0 * s, -0.15 * s), 0.16 * s, Paint()..color = const Color(0xFFEFE3D0));
    if (rudolph) {
      canvas
        ..drawCircle(Offset(1.7 * s, -0.85 * s), 0.32 * s, Paint()..color = const Color(0x55FF3B30))
        ..drawCircle(Offset(1.7 * s, -0.85 * s), 0.15 * s, Paint()..color = const Color(0xFFFF3B30));
    } else {
      canvas.drawCircle(Offset(1.68 * s, -0.85 * s), 0.08 * s, Paint()..color = const Color(0xFF3E2723));
    }
    canvas.restore();
  }

  /// Halloween's crossing: a witch on her broomstick (user, 2026-10-16: in
  /// place of the bigger bat), with a bat following behind her.
  void _paintBat(Canvas canvas, Size size, _Burst b) {
    // Crosses left to right in ~6s on a gentle wave. Starts and ends
    // off-screen (the witch and her trail are ~8x [s] long, the bat behind).
    final x = (b.x + b.age / 5) * size.width;
    final y = (b.y + math.sin(b.age * 2) * 0.03) * size.height;
    // Big enough to read on a phone as well as a TV.
    final s = math.max(14.0, size.shortestSide * 0.032);
    _paintWitch(canvas, Offset(x, y), s, b.age);
    final paint = Paint()..color = b.color.withValues(alpha: 0.85);
    final y2 = (b.y + 0.06 + math.sin(b.age * 2 + 1.2) * 0.03) * size.height;
    _drawBat(canvas, Offset(x - s * 11, y2), s * 0.8, math.sin(b.age * 14 + 2) * 0.6, paint);
  }

  static void _drawBat(Canvas canvas, Offset at, double s, double flap, Paint paint) {
    final bat = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-s * 1.2, -s * (1 + flap), -s * 2.4, -s * 0.2 * (1 + flap))
      ..quadraticBezierTo(-s * 1.6, s * 0.1, -s * 1.2, s * 0.5)
      ..quadraticBezierTo(-s * 0.6, s * 0.2, 0, s * 0.6)
      ..quadraticBezierTo(s * 0.6, s * 0.2, s * 1.2, s * 0.5)
      ..quadraticBezierTo(s * 1.6, s * 0.1, s * 2.4, -s * 0.2 * (1 + flap))
      ..quadraticBezierTo(s * 1.2, -s * (1 + flap), 0, 0)
      ..close();
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..drawPath(bat, paint)
      // A faint moonlit rim so it shows against the dark background too,
      // not just over posters.
      ..drawPath(
        bat,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, s * 0.07)
          ..color = const Color(0xFF9A82C4).withValues(alpha: 0.55),
      )
      ..restore();
  }
}

/// A quarter-circle cobweb anchored at [corner]: [quarter] 0 = top-left,
/// 1 = top-right, 2 = bottom-right, 3 = bottom-left.
void paintCobweb(Canvas canvas, Offset corner, double radius, {required int quarter, double alpha = 0.5}) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(0.6, radius / 90)
    ..color = Colors.white.withValues(alpha: alpha)
    ..isAntiAlias = true;
  final start = quarter * math.pi / 2;
  const threads = 5;
  final angles = [for (var i = 0; i < threads; i++) start + i * (math.pi / 2) / (threads - 1)];
  Offset at(double angle, double r) => corner + Offset(math.cos(angle) * r, math.sin(angle) * r);
  for (final a in angles) {
    canvas.drawLine(corner, at(a, radius), paint);
  }
  for (var ring = 1; ring <= 4; ring++) {
    final r = radius * ring / 4.4;
    final path = Path()..moveTo(at(angles.first, r).dx, at(angles.first, r).dy);
    for (var i = 1; i < angles.length; i++) {
      // Each strand sags toward the corner between threads.
      final mid = (angles[i - 1] + angles[i]) / 2;
      final control = at(mid, r * 0.82);
      final end = at(angles[i], r);
      path.quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    }
    canvas.drawPath(path, paint);
  }
}

/// The poster card's own touch for the active season: snow along the top
/// (Christmas), a cobweb in the top-right corner (Halloween), a chocolate egg
/// in the bottom-right corner (Easter), a little heart in the top-right
/// corner (Valentine's). Other seasons have none. Static — no ticker per
/// card.
class SeasonalCardDecoration extends StatelessWidget {
  const SeasonalCardDecoration({super.key});

  static bool hasDecoration(Season season) =>
      season == Season.christmas ||
      season == Season.halloween ||
      season == Season.easter ||
      season == Season.valentines;

  @override
  Widget build(BuildContext context) {
    final season = SeasonalEffectScope.maybeOf(context);
    if (season == null || !hasDecoration(season)) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Theme.of(context).extension<MonoTokens>()?.radiusSm ?? 0),
          child: CustomPaint(painter: SeasonalCardPainter(season)),
        ),
      ),
    );
  }
}

class SeasonalCardPainter extends CustomPainter {
  final Season season;

  const SeasonalCardPainter(this.season);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (season) {
      case Season.christmas:
        _snowCap(canvas, size);
      case Season.halloween:
        paintCobweb(canvas, Offset(size.width, 0), size.width * 0.32, quarter: 1, alpha: 0.6);
      case Season.easter:
        _egg(canvas, size);
      case Season.valentines:
        _heart(canvas, size);
      default:
        break;
    }
  }

  void _snowCap(Canvas canvas, Size size) {
    final w = size.width;
    final depth = w * 0.06;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, depth * 0.8);
    // Lumpy lower edge, right to left, with the odd drip.
    const lumps = 6;
    for (var i = lumps; i > 0; i--) {
      final x0 = w * i / lumps;
      final x1 = w * (i - 1) / lumps;
      final sag = depth * (i.isEven ? 1.5 : 1.0) + (i == 3 ? depth * 1.2 : 0);
      path.quadraticBezierTo((x0 + x1) / 2, sag, x1, depth * (i.isOdd ? 0.7 : 0.9));
    }
    path.close();
    // A soft edge from a slightly lower copy — no blur, it paints on every
    // poster.
    canvas
      ..drawPath(path.shift(const Offset(0, 1.5)), Paint()..color = Colors.black.withValues(alpha: 0.18))
      ..drawPath(path, Paint()..color = const Color(0xFFF7FBFF));
  }

  void _egg(Canvas canvas, Size size) {
    final h = size.width * 0.2;
    canvas
      ..save()
      ..translate(size.width - h * 0.55 - size.width * 0.05, size.height - h * 0.55 - size.width * 0.05)
      ..rotate(0.25)
      ..drawOval(
        Rect.fromCenter(center: Offset(0, h * 0.45), width: h * 0.8, height: h * 0.18),
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      );
    _paintChocolateEgg(canvas, h, foil: _easterFoils.first);
    canvas.restore();
  }

  void _heart(Canvas canvas, Size size) {
    final s = size.width * 0.075;
    final at = Offset(size.width - s * 1.6, s * 1.6);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..drawPath(
        SeasonalScene._heartPath(s * 1.25).shift(const Offset(0, 1.5)),
        Paint()..color = Colors.black.withValues(alpha: 0.25),
      )
      ..drawPath(SeasonalScene._heartPath(s * 1.25), Paint()..color = const Color(0xFFE0245E))
      ..drawCircle(Offset(-s * 0.45, -s * 0.5), s * 0.18, Paint()..color = Colors.white.withValues(alpha: 0.5))
      ..restore();
  }

  @override
  bool shouldRepaint(SeasonalCardPainter oldDelegate) => oldDelegate.season != season;
}
