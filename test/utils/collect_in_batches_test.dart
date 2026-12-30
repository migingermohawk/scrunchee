import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/utils/future_extensions.dart';

void main() {
  test('results keep the order of the inputs, however the lookups finish', () async {
    // Later inputs answer first.
    final out = await collectInBatches<int, String>(
      [1, 2, 3, 4, 5, 6],
      concurrency: 4,
      lookup: (n) => Future.delayed(Duration(milliseconds: (7 - n) * 5), () => 'item $n'),
    );
    expect(out, ['item 1', 'item 2', 'item 3', 'item 4', 'item 5', 'item 6']);
  });

  test('no more than the concurrency run at once', () async {
    var running = 0;
    var most = 0;
    await collectInBatches<int, int>(
      List.generate(10, (i) => i),
      concurrency: 4,
      lookup: (n) async {
        running++;
        if (running > most) most = running;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        running--;
        return n;
      },
    );
    expect(most, 4);
  });

  test('nulls are left out, and no new batch starts once the limit is reached', () async {
    final asked = <int>[];
    final out = await collectInBatches<int, int>(
      List.generate(12, (i) => i),
      concurrency: 4,
      lookup: (n) async {
        asked.add(n);
        return n.isEven ? n : null;
      },
      limit: 3,
    );
    expect(out, [0, 2, 4]);
    expect(asked, [0, 1, 2, 3, 4, 5, 6, 7], reason: 'the third batch never starts');
  });

  test('stops when cancelled and returns what it found', () async {
    var cancelled = false;
    final out = await collectInBatches<int, int>(
      [1, 2, 3, 4],
      concurrency: 2,
      lookup: (n) async {
        cancelled = true;
        return n;
      },
      isCancelled: () => cancelled,
    );
    expect(out, [1, 2]);
  });
}
