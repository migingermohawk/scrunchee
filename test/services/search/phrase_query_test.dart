import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/search/phrase_query.dart';

void main() {
  group('PhraseQuery.parse — Feature 47 phrasings (user, 2026-10-14)', () {
    test('"Halloween movies": theme, movies only, title search still finds the Halloween films', () {
      final q = PhraseQuery.parse('Halloween movies');
      expect(q.isPhrase, isTrue);
      expect(q.kinds, PhraseKinds.movies);
      expect(q.theme, 'halloween');
      expect(q.genres, isEmpty);
      expect(q.titleQuery, 'halloween');
      expect(q.sort, PhraseSort.popular);
      expect(q.label, 'Halloween');
    });

    test('"show me Halloween movies"', () {
      final q = PhraseQuery.parse('show me Halloween movies');
      expect((q.isPhrase, q.kinds, q.theme), (true, PhraseKinds.movies, 'halloween'));
    });

    test('"find me some Christmas shows" → TV only', () {
      final q = PhraseQuery.parse('find me some Christmas shows');
      expect((q.kinds, q.theme), (PhraseKinds.tv, 'christmas'));
    });

    test('"find Christmas films"', () {
      final q = PhraseQuery.parse('find Christmas films');
      expect((q.kinds, q.theme), (PhraseKinds.movies, 'christmas'));
    });

    test('"recommend an action movie" → genre, rated sort', () {
      final q = PhraseQuery.parse('recommend an action movie');
      expect(q.kinds, PhraseKinds.movies);
      expect(q.sort, PhraseSort.rated);
      expect(q.genres.single.movieName, 'Action');
      expect(q.genres.single.tvName, 'Action & Adventure');
      expect(q.theme, isNull);
      expect(q.titleQuery, 'action');
    });

    test('"action summer movies" → genre + keyword', () {
      final q = PhraseQuery.parse('action summer movies');
      expect(q.genres.map((g) => g.movieName), ['Action']);
      expect(q.theme, 'summer');
      expect(q.label, 'Action summer');
    });

    test('"I want to watch something scary" → Horror, no TV genre (keyword fallback)', () {
      final q = PhraseQuery.parse('I want to watch scary films');
      expect(q.genres.single.movieName, 'Horror');
      expect(q.genres.single.tvName, isNull);
      expect(q.genres.single.word, 'scary');
    });

    test('"I want to watch Christmas movies"', () {
      final q = PhraseQuery.parse('I want to watch Christmas movies');
      expect((q.isPhrase, q.kinds, q.theme), (true, PhraseKinds.movies, 'christmas'));
    });

    test('no kind word → both', () {
      final q = PhraseQuery.parse('show me Halloween');
      expect((q.isPhrase, q.kinds, q.theme), (true, PhraseKinds.both, 'halloween'));
    });

    test('"movies and shows" → both', () {
      expect(PhraseQuery.parse('Christmas movies and shows').kinds, PhraseKinds.both);
    });

    test('"TV shows" counts as one kind word', () {
      final q = PhraseQuery.parse('Halloween TV shows');
      expect((q.kinds, q.theme), (PhraseKinds.tv, 'halloween'));
    });

    test('"best sci fi films" → Science Fiction, rated', () {
      final q = PhraseQuery.parse('best sci fi films');
      expect(q.genres.single.movieName, 'Science Fiction');
      expect(q.sort, PhraseSort.rated);
      expect(q.theme, isNull);
    });

    test('"rom com movies" → Romance + Comedy', () {
      expect(PhraseQuery.parse('rom com movies').genres.map((g) => g.movieName), ['Romance', 'Comedy']);
    });

    test('punctuation and case are ignored', () {
      final q = PhraseQuery.parse('  Show me, HALLOWEEN movies!  ');
      expect((q.kinds, q.theme), (PhraseKinds.movies, 'halloween'));
    });
  });

  group('plain searches stay plain', () {
    test('a bare title is not a phrase', () {
      final q = PhraseQuery.parse('Halloween');
      expect(q.isPhrase, isFalse);
      expect(q.hasTheme, isFalse);
      expect(q.titleQuery, 'Halloween');
    });

    test('"Hotel Transylvania" is not a phrase', () {
      expect(PhraseQuery.parse('Hotel Transylvania').isPhrase, isFalse);
    });

    test('a title with a kind word keeps its other words for the title search', () {
      final q = PhraseQuery.parse('Bee Movie');
      expect(q.isPhrase, isTrue);
      expect(q.titleQuery, 'bee');
    });

    test('nothing but lead-in and kind word → search what was typed', () {
      final q = PhraseQuery.parse('show me movies');
      expect(q.isPhrase, isTrue);
      expect(q.hasTheme, isFalse);
      expect(q.titleQuery, 'show me movies');
    });
  });
}
