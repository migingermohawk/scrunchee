import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/models/trackers/tracker_context.dart';
import 'package:scrunchee/providers/discover_watched_cache.dart';
import 'package:scrunchee/providers/multi_server_provider.dart';
import 'package:scrunchee/services/data_aggregation_service.dart';
import 'package:scrunchee/services/multi_server_manager.dart';
import 'package:scrunchee/services/settings_service.dart';
import 'package:scrunchee/services/watch_state/watch_state_service.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/discovery_media_card.dart';

import '../test_helpers/prefs.dart';

void main() {
  late DiscoverWatchedCache cache;

  setUp(() async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    await SettingsService.getInstance();
    final manager = MultiServerManager();
    cache = DiscoverWatchedCache(MultiServerProvider(manager, DataAggregationService(manager)));
  });

  Widget host() => MaterialApp(
    theme: monoTheme(dark: true),
    home: ChangeNotifierProvider<DiscoverWatchedCache>.value(
      value: cache,
      child: const Scaffold(body: DiscoveryWatchedBadge(tmdbId: 5, isShow: false)),
    ),
  );

  testWidgets('shows the check only once the title is marked watched', (tester) async {
    await tester.pumpWidget(host());
    expect(find.byIcon(Symbols.check_rounded), findsNothing);

    cache.applyMark(const WatchMark(tmdbId: 5, isShow: false, watched: true, origin: WatchOrigin.discovery));
    await tester.pump();
    expect(find.byIcon(Symbols.check_rounded), findsOneWidget);

    cache.applyMark(const WatchMark(tmdbId: 5, isShow: false, watched: false, origin: WatchOrigin.discovery));
    await tester.pump();
    expect(find.byIcon(Symbols.check_rounded), findsNothing);
  });
}
