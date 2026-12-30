import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:scrunchee/utils/hub_icon_matcher.dart';

/// BACKLOG-Y9 phase 3.1 follow-up (2026-09-20): `discover_screen.dart` and
/// `library_recommended_tab.dart` used to each hand-roll their own copy of
/// this matching logic. A real device report caught them disagreeing on the
/// exact same hub ("Recently Added in Movies": a clock on Home, a "NEW"
/// badge on Library's Recommended tab). This pins the shared function's
/// choices so the two screens can't silently drift apart again.
void main() {
  test('"Recently Added in Movies" matches the clock icon, not a "new" badge', () {
    expect(hubIconFor('Recently Added in Movies'), Symbols.schedule_rounded);
  });

  test('Continue Watching / On Deck match the play icon', () {
    expect(hubIconFor('Continue Watching'), Symbols.play_circle_rounded);
    expect(hubIconFor('On Deck'), Symbols.play_circle_rounded);
  });

  test('Recommended matches the thumbs-up icon', () {
    expect(hubIconFor('Recommended For You'), Symbols.thumb_up_rounded);
  });

  test('unrecognized titles fall back to the generic default', () {
    expect(hubIconFor('Something Unusual'), Symbols.auto_awesome_rounded);
  });
}
