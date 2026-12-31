import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/services/cached_playback_metadata_service.dart';

/// BACKLOG-AB38: these returned the lookup's `Future` without awaiting it, so
/// its failure skipped the `catch` and reached the player. No cache is set up
/// here, so every lookup fails.
void main() {
  for (final backend in MediaBackend.values) {
    test('${backend.name}: saved details that cannot be read count as none', () async {
      expect(
        await CachedPlaybackMetadataService.fetchMediaSourceInfo(backend: backend, cacheServerId: 's', itemId: '1'),
        isNull,
      );
      expect(
        await CachedPlaybackMetadataService.fetchPlaybackExtras(backend: backend, cacheServerId: 's', itemId: '1'),
        isNull,
      );
    });
  }
}
