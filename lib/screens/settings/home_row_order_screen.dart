import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/discover_provider.dart';
import '../../providers/scrob_recommendations_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../providers/trakt_recommendations_provider.dart';
import '../../services/home_row_order.dart';
import '../../services/seasonal/season_labels.dart';
import '../../services/seasonal/seasonal_content_provider.dart';
import '../../services/seasonal/seasons.dart';
import '../../services/settings_service.dart';
import '../../utils/app_logger.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/settings_page.dart';

/// BACKLOG-D20: lets the user reorder and hide/show Home's rows. Jellyfin
/// only (Plex already reorders Home server-side); the entry point in
/// [AppearanceHomeScreenSettingsScreen] hides this screen entirely for a
/// Plex-only setup, same gate `_TaggedRowsSection` already uses.
///
/// One list (Feature 45 step 3 / BACKLOG-Z6): Home renders every row —
/// Continue Watching, library/tagged/seasonal hubs and Seerr's Discovery
/// rows (Trending Movies/TV, My Requests, Trakt's and scrob's
/// recommendations) — through one row list with one D-pad chain, so any
/// row can sit anywhere. Was two groups, Discovery always a block after
/// the rest, while those rows weren't part of Home's navigation chain.
///
/// Snapshots the live row list once at open time (via `context.read`, not
/// `watch`) rather than tracking `DiscoverProvider`/`SeerrProvider` live —
/// a `ReorderableListView` mid-drag fighting a concurrent provider-driven
/// rebuild is a real correctness risk this avoids, and "what rows exist"
/// isn't expected to change while this screen is open.
class HomeRowOrderScreen extends StatefulWidget {
  const HomeRowOrderScreen({super.key});

  @override
  State<HomeRowOrderScreen> createState() => _HomeRowOrderScreenState();
}

class _HomeRowOrderScreenState extends State<HomeRowOrderScreen> {
  late final String? _profileId;
  late List<HomeRowDescriptor> _rows;
  late Set<String> _hidden;

  StringListPref get _orderPref =>
      _profileId == null ? SettingsService.homeRowOrder : SettingsService.homeRowOrderForProfile(_profileId!);
  StringListPref get _hiddenPref =>
      _profileId == null ? SettingsService.homeHiddenRows : SettingsService.homeHiddenRowsForProfile(_profileId!);

  @override
  void initState() {
    super.initState();
    _profileId = context.read<ActiveProfileProvider>().activeId;

    final discover = context.read<DiscoverProvider>();
    final seerr = context.read<SeerrProvider>();
    final traktRec = context.read<TraktRecommendationsProvider>();
    final scrobRec = context.read<ScrobRecommendationsProvider>();
    // Feature 48: the active seasons' two rows each, while Seasonal rows is on.
    final seasonal = seasonalRowsOn(profileId: _profileId)
        ? context.read<SeasonalContentProvider?>()?.titles ?? const <SeasonalTitles>[]
        : const <SeasonalTitles>[];
    final activeProfileName = context.read<ActiveProfileProvider>().active?.displayName;
    final svc = SettingsService.instance;
    final showSeerrRows = _profileId == null
        ? svc.read(SettingsService.showSeerrRowsOnHome)
        : svc.read(SettingsService.showSeerrRowsOnHomeForProfile(_profileId!));

    final live = buildLiveHomeRowDescriptors(
      showContinueWatching: discover.onDeck.isNotEmpty,
      continueWatchingLabel: t.discover.continueWatching,
      hubs: [
        for (final s in seasonal)
          if (s.library.isNotEmpty)
            (id: seasonalLibraryRowId(s.season.key), label: t.seasons.inLibrary(season: s.season.label)),
        for (final hub in discover.hubs) (id: hub.homeRowId, label: hub.title),
      ],
      showSeerrRows: showSeerrRows,
      trendingMoviesAvailable: seerr.trendingMovies.isNotEmpty,
      trendingMoviesLabel: t.seerr.homeTrendingMovies,
      trendingTvAvailable: seerr.trendingTv.isNotEmpty,
      trendingTvLabel: t.seerr.homeTrendingTv,
      myRequestsAvailable: seerr.myRequests.isNotEmpty,
      myRequestsLabel: t.seerr.myRequests,
      traktRecommendationsAvailable: traktRec.isAvailable && (traktRec.movies.isNotEmpty || traktRec.tv.isNotEmpty),
      traktRecommendationsLabel: t.trakt.recommendationsRowTitle(name: activeProfileName ?? ''),
      scrobRecommendationsAvailable: scrobRec.isAvailable && (scrobRec.movies.isNotEmpty || scrobRec.tv.isNotEmpty),
      scrobRecommendationsLabel: t.trakt.scrobRecommendationsRowTitle,
      seasonalRequestRows: [
        for (final s in seasonal)
          if (s.toRequest.isNotEmpty && seasonalRequestRowsOn(profileId: _profileId))
            (id: seasonalRequestRowId(s.season.key), label: t.seasons.toRequest(season: s.season.label)),
      ],
    );
    final byId = {
      for (final d in live) d.id: d,
      // Same as the plugin's Home row order (user, 2026-10-16): all the tag
      // rows are one entry, all the seasonal rows another (each season's
      // library row, then its request row).
      taggedRowsSlotId: HomeRowDescriptor(id: taggedRowsSlotId, label: t.settings.homeRowTagRowsSlot),
      seasonalRowsSlotId: HomeRowDescriptor(id: seasonalRowsSlotId, label: t.settings.homeRowSeasonsSlot),
    };
    // A row saved on its own before the grouping (or hidden on its own)
    // counts for its group.
    List<String> grouped(Iterable<String> ids) => [
      ...{for (final id in ids) homeRowOrderEntryId(id)},
    ];
    _hidden = grouped(stripStaleServerPrefixes(svc.read(_hiddenPref))).toSet();
    final storedOrder = grouped(stripStaleServerPrefixes(svc.read(_orderPref)));

    final liveIds = grouped([for (final d in live) d.id]);
    _rows = [
      for (final id in resolveHomeRowOrder(liveRowIds: liveIds, storedOrder: storedOrder, hiddenIds: const {}))
        byId[id]!,
    ];
  }

  void _persistOrder() {
    final order = [for (final d in _rows) d.id];
    appLogger.d('HomeRowOrder: writing order to "${_orderPref.key}" (profileId=$_profileId): $order');
    SettingsService.instance
        .write(_orderPref, order)
        .then(
          (_) => appLogger.d(
            'HomeRowOrder: write to "${_orderPref.key}" completed, now reads: ${SettingsService.instance.read(_orderPref)}',
          ),
        );
  }

  void _persistHidden() {
    final hidden = _hidden.toList();
    appLogger.d('HomeRowOrder: writing hidden to "${_hiddenPref.key}" (profileId=$_profileId): $hidden');
    SettingsService.instance
        .write(_hiddenPref, hidden)
        .then(
          (_) => appLogger.d(
            'HomeRowOrder: write to "${_hiddenPref.key}" completed, now reads: ${SettingsService.instance.read(_hiddenPref)}',
          ),
        );
  }

  void _reorder(List<HomeRowDescriptor> list, int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = list.removeAt(oldIndex);
      list.insert(newIndex, item);
    });
    _persistOrder();
  }

  /// Move-adjacent alternative to the drag handle above — reported
  /// 2026-09-09 (Android TV): dragging has no D-pad/remote equivalent at
  /// all, so this screen's core interaction was unusable without a touch
  /// or mouse pointer. A plain swap with the neighbor at [delta] (-1 up,
  /// +1 down), clamped at the list edges — deliberately not routed through
  /// [_reorder] above, whose index math is calibrated for
  /// ReorderableListView's specific "target index in the pre-removal list"
  /// contract, not a simple adjacent swap.
  void _moveRow(List<HomeRowDescriptor> list, int index, int delta) {
    final newIndex = index + delta;
    if (newIndex < 0 || newIndex >= list.length) return;
    setState(() {
      final item = list.removeAt(index);
      list.insert(newIndex, item);
    });
    _persistOrder();
  }

  void _toggleHidden(String id) {
    setState(() {
      if (!_hidden.add(id)) _hidden.remove(id);
    });
    _persistHidden();
  }

  Widget _rowTile(HomeRowDescriptor descriptor, ThemeData theme, int index, List<HomeRowDescriptor> list) {
    final isHidden = _hidden.contains(descriptor.id);
    return ListTile(
      key: ValueKey(descriptor.id),
      // ReorderableListView.builder's default handles are disabled below
      // (buildDefaultDragHandles: false) — on desktop it otherwise auto-
      // appends its own second drag-handle icon at the trailing edge of
      // every row, overlapping the visibility toggle there (reported on a
      // real Windows build, 2026-09-04). This leading icon is the drag
      // handle instead.
      leading: ReorderableDragStartListener(
        index: index,
        child: const AppIcon(Symbols.drag_indicator_rounded, fill: 1),
      ),
      title: Text(descriptor.label, style: isHidden ? TextStyle(color: theme.colorScheme.onSurfaceVariant) : null),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Move-up/down buttons alongside the drag handle - reported
          // 2026-09-09 (Android TV): dragging has no D-pad equivalent, so
          // this is the only way to reorder rows there. Kept on every
          // platform rather than gated behind PlatformDetector.isTV(), so
          // mouse/touch users get the same fallback rather than two
          // divergent UIs to maintain.
          IconButton(
            icon: const AppIcon(Symbols.keyboard_arrow_up_rounded, fill: 1),
            tooltip: t.settings.homeRowMoveUp,
            onPressed: index > 0 ? () => _moveRow(list, index, -1) : null,
          ),
          IconButton(
            icon: const AppIcon(Symbols.keyboard_arrow_down_rounded, fill: 1),
            tooltip: t.settings.homeRowMoveDown,
            onPressed: index < list.length - 1 ? () => _moveRow(list, index, 1) : null,
          ),
          IconButton(
            icon: AppIcon(
              isHidden ? Symbols.visibility_off_rounded : Symbols.visibility_rounded,
              fill: 1,
              color: isHidden ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.primary,
            ),
            tooltip: isHidden ? t.settings.homeRowShow : t.settings.homeRowHide,
            onPressed: () => _toggleHidden(descriptor.id),
          ),
        ],
      ),
    );
  }

  Widget _groupDescription(String text, ThemeData theme) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SettingsPage(
      title: Text(t.settings.homeRowOrder),
      children: [
        _groupDescription(t.settings.homeRowOrderDescription, theme),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _rows.length,
          onReorder: (oldIndex, newIndex) => _reorder(_rows, oldIndex, newIndex),
          itemBuilder: (context, index) => _rowTile(_rows[index], theme, index, _rows),
        ),
      ],
    );
  }
}
