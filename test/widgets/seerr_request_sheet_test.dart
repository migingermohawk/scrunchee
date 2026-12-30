import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrunchee/connection/request_service_registry.dart';
import 'package:scrunchee/database/app_database.dart';
import 'package:scrunchee/i18n/strings.g.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/seerr_media_detail.dart';
import 'package:scrunchee/profiles/profile_request_service_registry.dart';
import 'package:scrunchee/providers/seerr_provider.dart';
import 'package:scrunchee/theme/mono_theme.dart';
import 'package:scrunchee/widgets/overlay_sheet.dart';
import 'package:scrunchee/widgets/seerr_request_sheet.dart';

/// BACKLOG-Y3 phase 3: season selection (TV) and a permission-gated 4K
/// toggle, opened by `RequestDetailScreen._request` only when there's
/// something to configure. An unconfigured [SeerrProvider] (no connected
/// [SeerrClient], as built here) always reports `canRequest4k == false` —
/// this file can only exercise the season-picker half and the "no 4K
/// toggle without permission" default; a client-connected "toggle IS
/// shown" case would need the same `CredentialVault`-under-`testWidgets`
/// workaround `trakt_recommendations_provider_test.dart` documents (real
/// API key setup hangs under the FakeAsync test zone) and isn't worth
/// fighting for this widget's own test — the underlying permission math
/// itself is fully covered in `seerr_client_test.dart`'s `canRequest4k`
/// group.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const movie = DiscoverMediaItem(tmdbId: 1, title: 'A Movie', mediaType: DiscoverMediaKind.movie);
  const tvShow = DiscoverMediaItem(tmdbId: 2, title: 'A Show', mediaType: DiscoverMediaKind.tv);

  const season1 = SeerrSeason(seasonNumber: 1, name: 'Season 1', episodeCount: 10);
  const season2 = SeerrSeason(seasonNumber: 2, name: 'Season 2', episodeCount: 8);
  const season3Available = SeerrSeason(
    seasonNumber: 3,
    name: 'Season 3',
    episodeCount: 6,
    status: RequestStatus.available,
  );

  Widget wrap(Widget child) {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final seerrProvider = SeerrProvider(
      registry: RequestServiceRegistry(db),
      profileRegistry: ProfileRequestServiceRegistry(db),
    );
    addTearDown(seerrProvider.dispose);
    return ChangeNotifierProvider<SeerrProvider>.value(
      value: seerrProvider,
      child: TranslationProvider(
        child: MaterialApp(
          theme: monoTheme(dark: true),
          home: Scaffold(body: child),
        ),
      ),
    );
  }

  testWidgets('no 4K toggle when the provider has no connected client (fails closed)', (tester) async {
    await tester.pumpWidget(wrap(SeerrRequestSheet(item: movie, seasons: const [])));
    await tester.pumpAndSettle();

    expect(find.text(t.seerr.request4kLabel), findsNothing);
  });

  testWidgets('a movie renders no season UI at all', (tester) async {
    await tester.pumpWidget(wrap(SeerrRequestSheet(item: movie, seasons: const [])));
    await tester.pumpAndSettle();

    expect(find.text(t.seerr.requestAllSeasonsLabel), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets('lists every season, pre-selecting the requestable ones and disabling the available one', (tester) async {
    await tester.pumpWidget(wrap(SeerrRequestSheet(item: tvShow, seasons: const [season1, season2, season3Available])));
    await tester.pumpAndSettle();

    expect(find.text('Season 1'), findsOneWidget);
    expect(find.text('Season 2'), findsOneWidget);
    expect(find.text('Season 3'), findsOneWidget);
    // The already-available season shows its real status label instead of
    // a checkbox a tap on would do nothing useful with.
    // (with the name of the request it applies to in front of it)
    expect(find.textContaining(t.seerr.statusAvailable), findsOneWidget);

    final tiles = tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile));
    // "All Seasons" master tile + one per season = 4.
    expect(tiles.length, 4);
    final season3Tile = tiles.firstWhere((t) => t.title is Text && (t.title! as Text).data == 'Season 3');
    expect(season3Tile.onChanged, isNull);
    expect(season3Tile.value, isFalse);
  });

  testWidgets('unchecking a season, then confirming, submits only the remaining selected season numbers', (
    tester,
  ) async {
    SeerrRequestSheetResult? result;
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await showSeerrRequestSheet(context, item: tvShow, seasons: const [season1, season2]);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Season 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.seerr.request));
    await tester.pumpAndSettle();

    expect(result?.seasons, [1]);
    expect(result?.is4k, isNull);
  });

  testWidgets('inside a tab (an overlay sheet host), confirming returns the choice and keeps the page under it', (
    tester,
  ) async {
    // Feature 76: a title page inside a tab opens the sheet as an overlay, not
    // a route. Closing it with Navigator.pop closed the title page instead,
    // leaving a black screen, and the request was never sent.
    SeerrRequestSheetResult? result;
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OverlaySheetHost(
                  child: Scaffold(
                    body: Builder(
                      builder: (context) => ElevatedButton(
                        onPressed: () async {
                          result = await showSeerrRequestSheet(
                            context,
                            item: tvShow,
                            seasons: const [season1, season2],
                          );
                        },
                        child: const Text('title page'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: const Text('tab root'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('tab root'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('title page'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.seerr.request));
    await tester.pumpAndSettle();

    expect(result?.seasons, [1, 2]);
    expect(find.text('title page'), findsOneWidget);
    expect(find.byType(SeerrRequestSheet), findsNothing);
  });

  testWidgets('confirm is disabled with zero seasons selected, for a TV item', (tester) async {
    await tester.pumpWidget(wrap(SeerrRequestSheet(item: tvShow, seasons: const [season1])));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Season 1'));
    await tester.pumpAndSettle();

    final confirmButton = tester.widget<FilledButton>(find.widgetWithText(FilledButton, t.seerr.request));
    expect(confirmButton.onPressed, isNull);
    expect(find.text(t.seerr.requestSelectAtLeastOneSeason), findsOneWidget);
  });

  testWidgets('the "All Seasons" master checkbox selects/deselects every requestable season at once', (tester) async {
    await tester.pumpWidget(wrap(SeerrRequestSheet(item: tvShow, seasons: const [season1, season2])));
    await tester.pumpAndSettle();

    await tester.tap(find.text(t.seerr.requestAllSeasonsLabel));
    await tester.pumpAndSettle();

    final confirmButton = tester.widget<FilledButton>(find.widgetWithText(FilledButton, t.seerr.request));
    expect(confirmButton.onPressed, isNull);
  });
}
