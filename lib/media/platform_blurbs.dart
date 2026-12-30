/// Hand-written one-line descriptions for the Discovery TV spotlight's
/// Streaming Platforms tiles (BACKLOG-AA2 follow-up, 2026-10-12: "a
/// description like we have for genre and studio"). TMDB's watch-provider
/// data is just `{id, name, logo}` - no description exists to fetch - so this
/// is authored copy, same approach as `genreBlurbs`. Keyed by TMDB provider
/// id (taken from Seerr's live GB provider list); English only, an unknown id
/// simply gets no blurb.
const Map<int, String> platformBlurbs = {
  8: 'Subscription streaming with a huge mix of films, series and its own originals.',
  9: "Amazon's streaming service, included with Prime, plus titles to rent or buy.",
  350: "Apple's subscription service, built around its own original films and series.",
  337: 'Disney, Pixar, Marvel, Star Wars and National Geographic under one roof.',
  39: "Sky's contract-free streaming service for films, entertainment and HBO series.",
  29: 'Watch Sky channels and on-demand boxsets with a Sky subscription.',
  130: "Sky's digital store for renting and buying films and series.",
  531: 'Paramount, CBS, Nickelodeon and Showtime films and series.',
  2303: 'Paramount+ with its premium tier of films and series.',
  582: 'Paramount+ subscribed through Prime Video Channels.',
  38: "The BBC's free streaming service for its channels, boxsets and live TV.",
  41: "ITV's free streaming service for its channels, boxsets and live TV.",
  103: "Channel 4's free streaming service for its channels and boxsets.",
  283: 'Anime streaming, with new episodes soon after they air in Japan.',
  1968: 'Crunchyroll anime subscribed through Prime Video Channels.',
  1825: 'HBO Max films and series subscribed through Prime Video Channels.',
  223: 'Reality TV streaming, home of the big US reality franchises.',
  524: 'Real-life, documentary and factual entertainment from the Discovery networks.',
  190: 'Documentaries and factual series covering science, nature and history.',
  224: "The British Film Institute's streaming service for classic, independent and world cinema.",
  35: 'Rent or buy films and series, with some free-to-watch titles.',
  3: "Google's digital store for renting and buying films.",
  2: "Apple's digital store for renting and buying films and series.",
  192: 'Free and paid films, plus series and channels from YouTube.',
  309: 'South Indian films and series in Tamil, Telugu, Malayalam and Kannada.',
};
