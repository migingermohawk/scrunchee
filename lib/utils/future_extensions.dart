import 'dart:async';

extension NamedTimeoutExtension<T> on Future<T> {
  /// Like [Future.timeout], but the [TimeoutException] includes [operation]
  /// so crash reports identify which call timed out.
  Future<T> namedTimeout(Duration timeLimit, {required String operation}) {
    return timeout(
      timeLimit,
      onTimeout: () {
        throw TimeoutException('$operation timed out', timeLimit);
      },
    );
  }
}

/// Runs [lookup] on [inputs] at most [concurrency] at a time and returns the
/// non-null results in the order of [inputs], however the lookups finish.
/// Stops starting new batches once [limit] results are in, or once
/// [isCancelled] says so (what was found so far is returned).
Future<List<R>> collectInBatches<T, R>(
  List<T> inputs, {
  required int concurrency,
  required Future<R?> Function(T input) lookup,
  int? limit,
  bool Function()? isCancelled,
}) async {
  assert(concurrency > 0);
  final results = <R>[];
  for (var i = 0; i < inputs.length; i += concurrency) {
    if (isCancelled?.call() ?? false) break;
    if (limit != null && results.length >= limit) break;
    final batch = await Future.wait(inputs.skip(i).take(concurrency).map(lookup));
    for (final result in batch) {
      if (result != null && (limit == null || results.length < limit)) results.add(result);
    }
  }
  return results;
}
