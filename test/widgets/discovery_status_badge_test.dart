import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/ids.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';
import 'package:scrunchee/media/media_server_client.dart';
import 'package:scrunchee/media/server_capabilities.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/discovery_media_card.dart';
import 'package:scrunchee/widgets/seerr_status_badge.dart';

import '../test_helpers/prefs.dart';

class _FakeLibrary implements MediaServerClient, TmdbLookupClient {
  final Set<int> movies;
  _FakeLibrary(this.movies);

  @override
  ServerId get serverId => ServerId('server_1');
  @override
  String? get serverName => 'Server';
  @override
  MediaBackend get backend => MediaBackend.jellyfin;
  @override
  ServerCapabilities get capabilities => ServerCapabilities.jellyfin;

  @override
  Future<MediaItem?> findByTmdbId(int tmdbId, {required bool isShow}) async => !isShow && movies.contains(tmdbId)
      ? MediaItem(id: 'm$tmdbId', backend: MediaBackend.jellyfin, kind: MediaKind.movie, title: 'Movie')
      : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// UI-04: a Discovery poster whose Seerr status says nothing ("not requested", or "unknown")
/// shows no badge, unless the library has the title: then the green "available" badge.
void main() {
  late DiscoverWatchedCache cache;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    final manager = MultiServerManager()..debugRegisterClientForTesting(_FakeLibrary({10}));
    cache = DiscoverWatchedCache(MultiServerProvider(manager, DataAggregationService(manager)));
  });

  Future<void> pump(WidgetTester tester, RequestStatus status, {int? tmdbId}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: monoTheme(dark: true),
        home: ChangeNotifierProvider<DiscoverWatchedCache>.value(
          value: cache,
          child: Scaffold(
            body: DiscoveryStatusBadge(status: status, tmdbId: tmdbId),
          ),
        ),
      ),
    );
    await tester.pump(); // the library lookup answers
  }

  Icon? shownIcon(WidgetTester tester) {
    final icons = find.descendant(of: find.byType(DiscoveryStatusBadge), matching: find.byType(Icon));
    return icons.evaluate().isEmpty ? null : tester.widget<Icon>(icons.first);
  }

  testWidgets('"unknown" and "not requested" show nothing for a title the library does not have', (tester) async {
    for (final status in [RequestStatus.unknown, RequestStatus.notRequested]) {
      await pump(tester, status, tmdbId: 99);
      expect(shownIcon(tester), isNull, reason: '$status');
    }
  });

  testWidgets('"unknown" and "not requested" show the green available badge when the library has it', (tester) async {
    for (final status in [RequestStatus.unknown, RequestStatus.notRequested]) {
      await pump(tester, status, tmdbId: 10);
      final icon = shownIcon(tester);
      expect(icon?.icon, Symbols.check_circle_rounded, reason: '$status');
      expect(icon?.color, seerrStatusGreen);
    }
  });

  testWidgets('a real request status is shown as before, whatever the library has', (tester) async {
    await pump(tester, RequestStatus.pending, tmdbId: 10);
    expect(shownIcon(tester)?.icon, Symbols.hourglass_top_rounded);
    await pump(tester, RequestStatus.available, tmdbId: 99);
    expect(shownIcon(tester)?.icon, Symbols.check_circle_rounded);
  });
}
