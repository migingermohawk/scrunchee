import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/seasonal/seasons.dart';
import 'package:scrunchee/widgets/seasonal/seasonal_effects.dart';

void main() {
  group('SeasonalScene', () {
    for (final season in Season.values) {
      test('${season.key}: steps and paints for a minute of frames without throwing', () {
        final scene = SeasonalScene(season);
        expect(scene.particleCount, greaterThan(0));
        for (var i = 0; i < 1800; i++) {
          scene.step(1 / 30);
          if (i % 60 == 0) {
            final recorder = ui.PictureRecorder();
            scene.paint(Canvas(recorder), const Size(1920, 1080));
            recorder.endRecording().dispose();
          }
        }
      });
    }

    test('Halloween: the spider comes down from its web and climbs back up', () {
      final scene = SeasonalScene(Season.halloween);
      final seen = <bool>[];
      for (var i = 0; i < 60 * 30; i++) {
        scene.step(1 / 30);
        if (seen.isEmpty || seen.last != scene.spiderVisible) seen.add(scene.spiderVisible);
      }
      // Hidden, then at least two visits in a minute (first after ~9s, then every 14-24s + 9s).
      expect(seen.first, isFalse);
      expect(seen.where((v) => v).length, greaterThanOrEqualTo(2));
    });

    test('no spider outside Halloween', () {
      final scene = SeasonalScene(Season.christmas);
      for (var i = 0; i < 60 * 30; i++) {
        scene.step(1 / 30);
        expect(scene.spiderVisible, isFalse);
      }
    });

    test('TV density halves the particles', () {
      expect(
        SeasonalScene(Season.christmas, density: 0.5).particleCount,
        (SeasonalScene(Season.christmas).particleCount / 2).round(),
      );
    });

    test('card decorations: Christmas, Halloween, Easter and Valentine\'s only', () {
      expect(
        [
          for (final s in Season.values)
            if (SeasonalCardDecoration.hasDecoration(s)) s,
        ],
        [Season.valentines, Season.easter, Season.halloween, Season.christmas],
      );
    });

    // Every season has the same setup as Halloween and Christmas: something
    // that comes along now and then besides its particles (user, 2026-10-16).
    // Watches two minutes of frames for [happened], painting as it goes.
    bool within2Minutes(Season season, bool Function(SeasonalScene scene) happened) {
      final scene = SeasonalScene(season);
      var seen = false;
      for (var i = 0; i < 120 * 30; i++) {
        scene.step(1 / 30);
        seen |= happened(scene);
        if (i % 15 == 0) {
          final recorder = ui.PictureRecorder();
          scene.paint(Canvas(recorder), const Size(1920, 1080));
          recorder.endRecording().dispose();
        }
      }
      return seen;
    }

    test('Bonfire Night: several fireworks in the air at once', () {
      expect(within2Minutes(Season.bonfire, (s) => s.fireworksActive >= 2), isTrue);
    });

    test('New Year: fireworks, and one that spells HAPPY NEW YEAR', () {
      expect(within2Minutes(Season.newYear, (s) => s.fireworksActive > 0), isTrue);
      expect(within2Minutes(Season.newYear, (s) => s.happyNewYearShowing), isTrue);
      expect(within2Minutes(Season.bonfire, (s) => s.happyNewYearShowing), isFalse);
    });

    test("Valentine's Day: the cupids fire arrows", () {
      expect(within2Minutes(Season.valentines, (s) => s.arrowsInFlight > 0), isTrue);
    });

    test('Easter: bunnies hop across', () {
      expect(within2Minutes(Season.easter, (s) => s.bunniesHopping), isTrue);
    });

    test('Summer holidays: the banner plane flies over', () {
      expect(within2Minutes(Season.summer, (s) => s.bannerPlaneFlying), isTrue);
    });

    test('no fireworks, cupids, bunnies or plane outside their season', () {
      expect(
        within2Minutes(
          Season.christmas,
          (s) => s.fireworksActive > 0 || s.arrowsInFlight > 0 || s.bunniesHopping || s.bannerPlaneFlying,
        ),
        isFalse,
      );
    });
  });

  group('SeasonalEffectsLayer', () {
    Widget host({Season? season, bool reduceMotion = false, Widget? child}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(800, 600), disableAnimations: reduceMotion),
        child: SeasonalEffectsLayer(
          debugSeason: season,
          child: child ?? const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );

    testWidgets('paints over the screen without taking taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          season: Season.christmas,
          child: Scaffold(
            body: Center(
              child: ElevatedButton(onPressed: () => taps++, child: const Text('Play')),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(RepaintBoundary), findsWidgets);
      await tester.tap(find.text('Play'));
      expect(taps, 1);
    });

    testWidgets('nothing over the screen with reduced motion, and the screen keeps its state', (tester) async {
      final key = GlobalKey<_CounterState>();
      await tester.pumpWidget(
        host(
          season: Season.halloween,
          child: _Counter(key: key),
        ),
      );
      expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_SeasonalParticles'), findsOneWidget);
      key.currentState!.count = 3;
      await tester.pumpWidget(
        host(
          season: Season.halloween,
          reduceMotion: true,
          child: _Counter(key: key),
        ),
      );
      expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_SeasonalParticles'), findsNothing);
      // Switching the effect off again didn't remount the screen.
      await tester.pumpWidget(host(child: _Counter(key: key)));
      expect(key.currentState!.count, 3);
    });

    testWidgets('cards decorate only under a seasonal scope', (tester) async {
      const card = SizedBox(width: 100, height: 150, child: Stack(children: [SeasonalCardDecoration()]));
      await tester.pumpWidget(
        host(
          season: Season.easter,
          child: const Center(child: card),
        ),
      );
      expect(
        find.descendant(of: find.byType(SeasonalCardDecoration), matching: find.byType(Positioned)),
        findsOneWidget,
      );
      await tester.pumpWidget(host(child: const Center(child: card)));
      expect(find.descendant(of: find.byType(SeasonalCardDecoration), matching: find.byType(Positioned)), findsNothing);
    });
  });
}

class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
