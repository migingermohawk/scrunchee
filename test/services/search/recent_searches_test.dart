import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/services/search/recent_searches.dart';

void main() {
  test('newest first, trimmed', () {
    expect(withRecentSearch(['dune'], '  alien '), ['alien', 'dune']);
  });

  test('fewer than two characters is not kept', () {
    expect(withRecentSearch(['dune'], ' a '), ['dune']);
    expect(withRecentSearch(['dune'], 'up'), ['up', 'dune']);
  });

  test('the same term again moves to the front, whatever its capitals', () {
    expect(withRecentSearch(['alien', 'Dune', 'up'], 'DUNE'), ['DUNE', 'alien', 'up']);
  });

  test('a ninth drops the oldest', () {
    var recent = <String>[];
    for (var i = 1; i <= 9; i++) {
      recent = withRecentSearch(recent, 'term $i');
    }
    expect(recent, [for (var i = 9; i >= 2; i--) 'term $i']);
  });
}
