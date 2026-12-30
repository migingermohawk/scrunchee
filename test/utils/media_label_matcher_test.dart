import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/utils/media_label_matcher.dart';

void main() {
  group('MediaLabelMatcher.hasLabel', () {
    test('matches case-insensitively', () {
      expect(MediaLabelMatcher.hasLabel(['Stream'], 'stream'), isTrue);
      expect(MediaLabelMatcher.hasLabel(['STREAM'], 'stream'), isTrue);
    });

    test('matches with surrounding whitespace trimmed on both sides', () {
      expect(MediaLabelMatcher.hasLabel([' stream '], ' stream'), isTrue);
    });

    test('returns false when labels is null', () {
      expect(MediaLabelMatcher.hasLabel(null, 'stream'), isFalse);
    });

    test('returns false when target is empty or blank', () {
      expect(MediaLabelMatcher.hasLabel(['stream'], ''), isFalse);
      expect(MediaLabelMatcher.hasLabel(['stream'], '   '), isFalse);
    });

    test('returns false when no label matches', () {
      expect(MediaLabelMatcher.hasLabel(['anime', '4k'], 'stream'), isFalse);
    });
  });
}
