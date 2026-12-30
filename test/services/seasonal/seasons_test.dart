import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/seasonal/seasons.dart';

void main() {
  group('SeasonWindow.contains', () {
    const halloween = SeasonWindow(Season.halloween, startMonth: 10, startDay: 1, endMonth: 10, endDay: 31);
    const newYear = SeasonWindow(Season.newYear, startMonth: 12, startDay: 28, endMonth: 1, endDay: 2);

    test('includes both ends', () {
      expect(halloween.contains(DateTime(2026, 10, 1)), isTrue);
      expect(halloween.contains(DateTime(2026, 10, 31)), isTrue);
      expect(halloween.contains(DateTime(2026, 9, 30)), isFalse);
      expect(halloween.contains(DateTime(2026, 11, 1)), isFalse);
    });

    test('an end before the start wraps over New Year', () {
      expect(newYear.contains(DateTime(2026, 12, 31)), isTrue);
      expect(newYear.contains(DateTime(2027, 1, 2)), isTrue);
      expect(newYear.contains(DateTime(2027, 1, 3)), isFalse);
      expect(newYear.contains(DateTime(2026, 12, 27)), isFalse);
    });

    test('startedOn is last year for a wrapped window in January', () {
      expect(newYear.startedOn(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
      expect(newYear.startedOn(DateTime(2026, 12, 30)), DateTime(2026, 12, 28));
    });
  });

  group('decodeSeasonWindows', () {
    test('empty (never synced) falls back to the defaults', () {
      expect(decodeSeasonWindows(''), defaultSeasonWindows);
    });

    test('round-trips and drops unknown or invalid entries', () {
      final raw = encodeSeasonWindows(defaultSeasonWindows);
      expect(decodeSeasonWindows(raw), defaultSeasonWindows);
      expect(
        decodeSeasonWindows(
          '[{"Season":"diwali","StartMonth":11,"StartDay":1,"EndMonth":11,"EndDay":5},'
          '{"Season":"easter","StartMonth":0,"StartDay":1,"EndMonth":4,"EndDay":5}]',
        ),
        isEmpty,
      );
    });

    test('an empty list from the plugin means no seasons, not the defaults', () {
      expect(decodeSeasonWindows('[]'), isEmpty);
    });

    test('garbage falls back to the defaults', () {
      expect(decodeSeasonWindows('not json'), defaultSeasonWindows);
    });
  });
}
