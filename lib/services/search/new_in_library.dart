import 'dart:math' as math;

import '../../media/media_hub.dart';
import '../../media/media_item.dart';

/// AB30: one "New in library" row out of every library's hubs: the first title
/// of each "Recently added" row, then the second of each, and so on, each title
/// once, [limit] at most. The servers don't send the date added with these
/// rows, so they can't be merged by date.
List<MediaItem> newInLibraryItems(List<MediaHub> hubs, {required int limit}) {
  final rows = [
    for (final hub in hubs)
      if (_isRecentlyAdded(hub)) hub.items,
  ];
  final longest = rows.fold(0, (length, row) => math.max(length, row.length));
  final items = <String, MediaItem>{};
  for (var i = 0; i < longest; i++) {
    for (final row in rows) {
      if (i < row.length) items.putIfAbsent(row[i].globalKey, () => row[i]);
    }
  }
  return items.values.take(limit).toList();
}

bool _isRecentlyAdded(MediaHub hub) {
  final id = (hub.identifier ?? hub.id).toLowerCase();
  return id.endsWith('.recent') || id.contains('recentlyadded');
}
