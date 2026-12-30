/// Feature 47 / BACKLOG-AA30: turns a spoken-style search ("show me Halloween
/// movies", "recommend an action movie", "Christmas shows") into what to look
/// for — keyword/genre only, no AI. Pure: no I/O, so every phrasing is a unit
/// test.
///
/// A query only counts as a phrase ([PhraseQuery.isPhrase]) when it has a
/// lead-in ("show me", "recommend", …) or a kind word ("movies", "shows").
/// A bare word ("Halloween") stays a plain title search, as before.
library;

/// Which kinds of title the phrase asked for.
enum PhraseKinds { movies, tv, both }

/// "recommend …" / "best …" sort by rating; everything else by popularity.
enum PhraseSort { popular, rated }

/// One TMDB genre, by name per kind — TMDB's TV genres differ from its movie
/// ones ("Action & Adventure", "Sci-Fi & Fantasy") and some have no TV
/// equivalent at all (Horror, Romance, Thriller), in which case the word is
/// searched as a keyword for TV instead.
class PhraseGenre {
  final String movieName;
  final String? tvName;

  /// The word as typed ("scary"), for the keyword fallback and labels.
  final String word;

  const PhraseGenre(this.movieName, this.tvName, this.word);

  /// The canonical name, for group labels ("Horror movies").
  String get label => movieName;

  @override
  bool operator ==(Object other) =>
      other is PhraseGenre && other.movieName == movieName && other.tvName == tvName && other.word == word;

  @override
  int get hashCode => Object.hash(movieName, tvName, word);

  @override
  String toString() => 'PhraseGenre($movieName/$tvName, "$word")';
}

class PhraseQuery {
  /// What the user typed, trimmed.
  final String raw;

  /// True when it read as a request for a kind of title, not a title.
  final bool isPhrase;

  final PhraseKinds kinds;
  final PhraseSort sort;

  /// Genres named in the phrase ("action", "scary" → Horror).
  final List<PhraseGenre> genres;

  /// The rest — searched as a TMDB keyword ("halloween", "summer",
  /// "christmas"). Null when nothing is left.
  final String? theme;

  /// What the normal title search should look for: the phrase without its
  /// lead-in and kind words ("Halloween movies" → "halloween", so the
  /// *Halloween* films still show as title matches). [raw] when not a phrase.
  final String titleQuery;

  const PhraseQuery({
    required this.raw,
    required this.isPhrase,
    required this.kinds,
    required this.sort,
    required this.genres,
    required this.theme,
    required this.titleQuery,
  });

  /// Worth a theme lookup: a phrase that names a genre or a theme.
  bool get hasTheme => isPhrase && (theme != null || genres.isNotEmpty);

  bool get wantsMovies => kinds != PhraseKinds.tv;
  bool get wantsTv => kinds != PhraseKinds.movies;

  /// The theme as a heading: "Halloween", "Action summer", "Horror".
  String get label {
    final words = [...genres.map((g) => g.label), if (theme != null) theme!];
    final text = words.join(' ');
    return text.isEmpty ? raw : text[0].toUpperCase() + text.substring(1);
  }

  static PhraseQuery parse(String input) => _PhraseParser(input).parse();

  @override
  String toString() =>
      'PhraseQuery(isPhrase: $isPhrase, kinds: $kinds, sort: $sort, genres: $genres, theme: $theme, '
      'titleQuery: "$titleQuery")';
}

// Longest first, so "show me" wins over "show".
const _leadIns = [
  'can you please show me',
  'can you show me',
  'could you show me',
  'please show me',
  'i would like to watch',
  "i'd like to watch",
  'i want to watch',
  'i wanna watch',
  'what are some',
  'what are good',
  'search for',
  'look for',
  'show me',
  'find me',
  'give me',
  'find',
];

const _recommendLeadIns = ['recommend me', 'recommend', 'suggest me', 'suggest'];

// Dropped anywhere once it's a phrase.
const _fillers = {'a', 'an', 'some', 'any', 'the', 'me', 'please', 'to', 'watch', 'and', 'or', 'for', 'of', 'good'};
const _ratedWords = {'best', 'top', 'rated', 'great', 'greatest', 'highest', 'acclaimed'};

const _movieWords = {'movie', 'movies', 'film', 'films'};
const _tvWords = {'show', 'shows', 'series', 'tv', 'programme', 'programmes', 'program', 'programs'};

// Two-word genre names first.
const _genreBigrams = <String, (String, String?)>{
  'science fiction': ('Science Fiction', 'Sci-Fi & Fantasy'),
  'sci fi': ('Science Fiction', 'Sci-Fi & Fantasy'),
  'rom com': ('Romance', null),
};

const _genreWords = <String, (String, String?)>{
  'action': ('Action', 'Action & Adventure'),
  'adventure': ('Adventure', 'Action & Adventure'),
  'adventures': ('Adventure', 'Action & Adventure'),
  'animated': ('Animation', 'Animation'),
  'animation': ('Animation', 'Animation'),
  'cartoon': ('Animation', 'Animation'),
  'cartoons': ('Animation', 'Animation'),
  'comedy': ('Comedy', 'Comedy'),
  'comedies': ('Comedy', 'Comedy'),
  'funny': ('Comedy', 'Comedy'),
  'crime': ('Crime', 'Crime'),
  'documentary': ('Documentary', 'Documentary'),
  'documentaries': ('Documentary', 'Documentary'),
  'drama': ('Drama', 'Drama'),
  'dramas': ('Drama', 'Drama'),
  'family': ('Family', 'Family'),
  'kids': ('Family', 'Kids'),
  'childrens': ('Family', 'Kids'),
  "children's": ('Family', 'Kids'),
  'fantasy': ('Fantasy', 'Sci-Fi & Fantasy'),
  'history': ('History', null),
  'historical': ('History', null),
  'horror': ('Horror', null),
  'scary': ('Horror', null),
  'music': ('Music', null),
  'musical': ('Music', null),
  'musicals': ('Music', null),
  'mystery': ('Mystery', 'Mystery'),
  'mysteries': ('Mystery', 'Mystery'),
  'romance': ('Romance', null),
  'romantic': ('Romance', null),
  'romcom': ('Romance', null),
  'scifi': ('Science Fiction', 'Sci-Fi & Fantasy'),
  'sci-fi': ('Science Fiction', 'Sci-Fi & Fantasy'),
  'thriller': ('Thriller', null),
  'thrillers': ('Thriller', null),
  'war': ('War', 'War & Politics'),
  'western': ('Western', 'Western'),
  'westerns': ('Western', 'Western'),
};

class _PhraseParser {
  _PhraseParser(String input) : raw = input.trim();

  final String raw;

  PhraseQuery parse() {
    var text = raw.toLowerCase().replaceAll(RegExp(r"[^\w\s'&-]"), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

    var isPhrase = false;
    var sort = PhraseSort.popular;

    // Lead-ins, possibly stacked ("can you recommend me …" → both lists).
    var stripped = true;
    while (stripped) {
      stripped = false;
      for (final lead in _recommendLeadIns) {
        if (_startsWithWord(text, lead)) {
          text = text.substring(lead.length).trim();
          isPhrase = true;
          sort = PhraseSort.rated;
          stripped = true;
        }
      }
      for (final lead in _leadIns) {
        if (_startsWithWord(text, lead)) {
          text = text.substring(lead.length).trim();
          isPhrase = true;
          stripped = true;
        }
      }
    }

    var tokens = text.isEmpty ? <String>[] : text.split(' ');

    var wantsMovies = false;
    var wantsTv = false;
    final rest = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      // "tv shows" / "tv series" are one kind word.
      if (token == 'tv' && i + 1 < tokens.length && _tvWords.contains(tokens[i + 1])) continue;
      if (_movieWords.contains(token)) {
        wantsMovies = true;
      } else if (_tvWords.contains(token)) {
        wantsTv = true;
      } else {
        rest.add(token);
      }
    }
    if (wantsMovies || wantsTv) isPhrase = true;
    final kinds = wantsMovies == wantsTv
        ? PhraseKinds.both
        : wantsMovies
        ? PhraseKinds.movies
        : PhraseKinds.tv;

    if (!isPhrase) {
      return PhraseQuery(
        raw: raw,
        isPhrase: false,
        kinds: PhraseKinds.both,
        sort: PhraseSort.popular,
        genres: const [],
        theme: null,
        titleQuery: raw,
      );
    }

    tokens = [];
    for (final token in rest) {
      if (_fillers.contains(token)) continue;
      if (_ratedWords.contains(token)) {
        sort = PhraseSort.rated;
        continue;
      }
      tokens.add(token);
    }

    final genres = <PhraseGenre>[];
    final themeWords = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      if (i + 1 < tokens.length) {
        final pair = '${tokens[i]} ${tokens[i + 1]}';
        final bigram = _genreBigrams[pair];
        if (bigram != null) {
          _addGenre(genres, PhraseGenre(bigram.$1, bigram.$2, pair));
          if (pair == 'rom com') _addGenre(genres, const PhraseGenre('Comedy', 'Comedy', 'com'));
          i++;
          continue;
        }
      }
      final genre = _genreWords[tokens[i]];
      if (genre != null) {
        _addGenre(genres, PhraseGenre(genre.$1, genre.$2, tokens[i]));
        if (tokens[i] == 'romcom') _addGenre(genres, const PhraseGenre('Comedy', 'Comedy', 'com'));
      } else {
        themeWords.add(tokens[i]);
      }
    }

    final theme = themeWords.isEmpty ? null : themeWords.join(' ');
    final titleWords = [...genres.map((g) => g.word).where((w) => w != 'com'), ...themeWords];
    return PhraseQuery(
      raw: raw,
      isPhrase: true,
      kinds: kinds,
      sort: sort,
      genres: genres,
      theme: theme,
      // Nothing left ("show me movies") → search what was typed, as before.
      titleQuery: titleWords.isEmpty ? raw : titleWords.join(' '),
    );
  }

  static void _addGenre(List<PhraseGenre> genres, PhraseGenre genre) {
    if (genres.every((g) => g.movieName != genre.movieName)) genres.add(genre);
  }

  static bool _startsWithWord(String text, String lead) => text == lead || text.startsWith('$lead ');
}
