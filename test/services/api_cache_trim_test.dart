import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/services/api_cache.dart';
import 'package:scrunchee/services/jellyfin_api_cache.dart';

import '../test_helpers/prefs.dart';

/// SP-09 and SP-21 (BACKLOG-AB14): the response cache is trimmed, never touching pinned offline
/// metadata, and small rows are read and written without starting a background isolate.
void main() {
  late AppDatabase db;
  late JellyfinApiCache cache;
  final now = DateTime(2026, 12, 24, 12);

  setUp(() {
    resetSharedPreferencesForTest();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    JellyfinApiCache.initialize(db);
    cache = JellyfinApiCache.instance;
  });

  tearDown(() => db.close());

  Future<void> row(String key, {required DateTime cachedAt, bool pinned = false}) => db
      .into(db.apiCache)
      .insert(
        ApiCacheCompanion(
          cacheKey: Value(key),
          data: const Value('{}'),
          cachedAt: Value(cachedAt),
          pinned: Value(pinned),
        ),
      );

  Future<List<String>> keys() async => [for (final r in await db.select(db.apiCache).get()) r.cacheKey]..sort();

  test('drops rows older than 14 days, keeps newer ones and every pinned row', () async {
    await row('s:old', cachedAt: now.subtract(const Duration(days: 20)));
    await row('s:recent', cachedAt: now.subtract(const Duration(days: 3)));
    await row('s:pinned-old', cachedAt: now.subtract(const Duration(days: 200)), pinned: true);

    final removed = await cache.trimVolatile(now: now);

    expect(removed, 1);
    expect(await keys(), ['s:pinned-old', 's:recent']);
  });

  test('keeps only the newest rows past the cap, pinned rows not counted', () async {
    for (var i = 0; i < 6; i++) {
      await row('s:r$i', cachedAt: now.subtract(Duration(hours: i)));
    }
    await row('s:pinned', cachedAt: now.subtract(const Duration(days: 1)), pinned: true);

    final removed = await cache.trimVolatile(now: now, keepNewest: 4);

    expect(removed, 2);
    expect(await keys(), ['s:pinned', 's:r0', 's:r1', 's:r2', 's:r3']);
  });

  test('get and put still round-trip small and large rows', () async {
    final server = ServerId('srv');
    await cache.put(server, '/small', {'Id': 'a', 'Name': 'Small'});
    final large = {
      'Items': [
        for (var i = 0; i < 3000; i++) {'Id': 'item-$i', 'Name': 'Title $i'},
      ],
    };
    await cache.put(server, '/large', large);

    expect(await cache.get(server, '/small'), {'Id': 'a', 'Name': 'Small'});
    expect(((await cache.get(server, '/large'))!['Items'] as List).length, 3000);
  });

  test('isLargeJson tells a page of results from a single item', () {
    expect(
      ApiCache.isLargeJson({
        'Id': 'a',
        'Name': 'Small',
        'Genres': ['Drama'],
      }),
      isFalse,
    );
    expect(
      ApiCache.isLargeJson({
        'Items': [
          for (var i = 0; i < 1000; i++) {'Id': '$i', 'Name': 'n'},
        ],
      }),
      isTrue,
    );
  });
}
