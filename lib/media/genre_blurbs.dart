/// Hand-written one-line descriptions for the Discovery TV spotlight's genre
/// tiles (BACKLOG-AA11). TMDB/Seerr genre data is just `{id, name}` — no
/// description exists to fetch — so this is authored copy, keyed by TMDB
/// genre id (movie and TV id spaces combined; TV's merged genres have their
/// own ids). English only; an unknown id simply gets no blurb.
const Map<int, String> genreBlurbs = {
  28: 'High-stakes set pieces, fights and chases that keep the adrenaline up.',
  12: 'Epic journeys and daring quests into the unknown.',
  16: 'Stories told through animation, from family favourites to bold adult fare.',
  35: 'Stories built to make you laugh, from sharp satire to feel-good silliness.',
  80: 'Heists, investigations and the people on both sides of the law.',
  99: 'Real stories, people and events, explored in depth.',
  18: 'Character-driven stories that dig into real emotion and conflict.',
  10751: 'Something the whole household can sit down and enjoy together.',
  14: 'Magic, myth and invented worlds beyond the ordinary.',
  36: 'The past brought to life, from landmark events to forgotten lives.',
  27: 'Dread, suspense and scares for when you want to be unsettled.',
  10402: 'Stories shaped by music, performers and the stage.',
  9648: 'Puzzles and secrets that reward paying close attention.',
  10749: 'Love stories, from slow-burn longing to big romantic gestures.',
  878: 'Speculative futures, technology and ideas pushed to their limits.',
  10770: 'Made-for-television films.',
  53: 'Tense, twisty stories that keep you on the edge of your seat.',
  10752: 'Conflict and its human cost, on and off the battlefield.',
  37: 'Frontier tales of outlaws, lawmen and wide open country.',
  10759: 'Action and adventure, serialised over a full season.',
  10762: 'Shows made for younger viewers.',
  10763: 'Current events and reporting.',
  10764: 'Unscripted competition and real people in constructed situations.',
  10765: 'Science fiction and fantasy worlds, told across episodes.',
  10766: 'Ongoing serialised drama that plays out over years.',
  10767: 'Conversation, interviews and live-feel entertainment.',
  10768: 'Politics and conflict on screen.',
};
