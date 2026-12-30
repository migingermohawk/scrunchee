import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/utils/content_rating_filter.dart';

void main() {
  group('contentRatingRank', () {
    test('known US movie ratings rank in order', () {
      expect(contentRatingRank('G'), 0);
      expect(contentRatingRank('PG'), 1);
      expect(contentRatingRank('PG-13'), 2);
      expect(contentRatingRank('R'), 3);
      expect(contentRatingRank('NC-17'), 4);
    });

    test('known UK ratings rank in order', () {
      expect(contentRatingRank('U'), 0);
      expect(contentRatingRank('PG'), 1);
      expect(contentRatingRank('12'), 2);
      expect(contentRatingRank('15'), 3);
      expect(contentRatingRank('18'), 4);
    });

    test('is case-insensitive', () {
      expect(contentRatingRank('pg-13'), 2);
      expect(contentRatingRank('Pg-13'), 2);
    });

    test('strips a country prefix the server left on', () {
      expect(contentRatingRank('GB-12A'), 2);
      expect(contentRatingRank('GB-PG'), 1);
      expect(contentRatingRank('gb/15'), 3);
      expect(contentRatingRank('US-PG-13'), 2);
      expect(contentRatingRank('TV-14'), 2);
      expect(contentRatingRank('TV-MA'), 3);
    });

    test('a GB-PG item drops a GB-12A suggestion', () {
      expect(
        shouldExcludeFromMoreLikeThis(
          viewedContentRating: 'GB-PG',
          viewedGenres: const ['Adventure'],
          candidateContentRating: 'GB-12A',
          candidateGenres: const ['Adventure'],
        ),
        isTrue,
      );
    });

    test('null/empty/unknown rating returns null', () {
      expect(contentRatingRank(null), isNull);
      expect(contentRatingRank(''), isNull);
      expect(contentRatingRank('Not Rated'), isNull);
      expect(contentRatingRank('XYZ'), isNull);
    });
  });

  group('shouldExcludeFromMoreLikeThis', () {
    test('excludes a candidate rated more restrictively than the viewed item', () {
      final excluded = shouldExcludeFromMoreLikeThis(
        viewedContentRating: 'PG',
        viewedGenres: const [],
        candidateContentRating: '18',
        candidateGenres: const [],
      );
      expect(excluded, isTrue);
    });

    test('keeps a candidate rated the same or less restrictive', () {
      expect(
        shouldExcludeFromMoreLikeThis(
          viewedContentRating: 'R',
          viewedGenres: const [],
          candidateContentRating: 'PG',
          candidateGenres: const [],
        ),
        isFalse,
      );
      expect(
        shouldExcludeFromMoreLikeThis(
          viewedContentRating: 'PG-13',
          viewedGenres: const [],
          candidateContentRating: 'PG-13',
          candidateGenres: const [],
        ),
        isFalse,
      );
    });

    test('never excludes when the candidate rating is unknown', () {
      final excluded = shouldExcludeFromMoreLikeThis(
        viewedContentRating: 'U',
        viewedGenres: const [],
        candidateContentRating: null,
        candidateGenres: const [],
      );
      expect(excluded, isFalse);
    });

    test('falls back to genre overlap when the viewed item has no rating', () {
      final sharesGenre = shouldExcludeFromMoreLikeThis(
        viewedContentRating: null,
        viewedGenres: const ['Comedy', 'Drama'],
        candidateContentRating: '18',
        candidateGenres: const ['Drama', 'Horror'],
      );
      expect(sharesGenre, isFalse, reason: 'shares "Drama" - should not be excluded');

      final noOverlap = shouldExcludeFromMoreLikeThis(
        viewedContentRating: null,
        viewedGenres: const ['Comedy'],
        candidateContentRating: null,
        candidateGenres: const ['Horror'],
      );
      expect(noOverlap, isTrue, reason: 'no shared genre - excluded via the genre fallback');
    });

    test('no rating and no genre data on either side never excludes', () {
      final excluded = shouldExcludeFromMoreLikeThis(
        viewedContentRating: null,
        viewedGenres: const [],
        candidateContentRating: null,
        candidateGenres: const [],
      );
      expect(excluded, isFalse);
    });

    test('genre overlap match is case-insensitive', () {
      final excluded = shouldExcludeFromMoreLikeThis(
        viewedContentRating: null,
        viewedGenres: const ['comedy'],
        candidateContentRating: null,
        candidateGenres: const ['Comedy'],
      );
      expect(excluded, isFalse);
    });
  });
}
