import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../i18n/strings.g.dart';
import '../../media/discover_media_item.dart';
import '../../mixins/refreshable.dart';
import '../../navigation/discovery_section.dart';
import '../../providers/discover_watched_cache.dart';
import '../../providers/scrob_recommendations_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../providers/trakt_recommendations_provider.dart';
import '../../utils/layout_constants.dart';
import '../../utils/platform_detector.dart';
import '../../utils/scroll_utils.dart';
import '../../widgets/sidebar_bleed.dart';
import '../../widgets/seasonal/seasonal_effects.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/desktop_app_bar.dart';
import '../../widgets/focusable_tab_chip.dart';
import '../../widgets/pull_to_refresh.dart';
import '../../widgets/screen_refresh_action.dart';
import '../main_screen.dart';
import '../../widgets/swipe_tab_switcher.dart';
import 'discover_kind_screen.dart';
import 'my_requests_screen.dart';

/// The single top-level screen behind `NavigationTabId.discovery` —
/// mirrors `LibrariesScreen`'s role for `NavigationTabId.libraries`: one
/// nav destination, exactly three sub-sections (unlike Libraries' dynamic
/// list), collapsed to one icon on mobile per the user's request that the
/// bottom nav bar was getting squashed.
///
/// **Desktop/TV (side nav)** (2026-07-13, replacing the desktop/TV-only
/// sidebar picker from BACKLOG-D11): this screen owns its own Movies/TV/My
/// Requests tab-chip switcher at the top, exactly like the Downloads
/// screen's tab chips — `FocusableTabChip` gives D-pad/keyboard LEFT/RIGHT/
/// SELECT/BACK navigation for free, and (unlike a plain `ChoiceChip`)
/// already colours its selected state from `colorScheme.primary`, so it
/// correctly reflects the active theme preset.
///
/// **Mobile (bottom nav)** (BACKLOG-Y13, 2026-09-23): the chip row is
/// replaced by a dropdown app bar title, mirroring `LibrariesScreen`'s own
/// mobile-vs-side-nav split (`_buildAppBarTitle`) exactly — real-device
/// feedback was that Discovery's section switcher looked inconsistent next
/// to Library's dropdown even though both pick "which top-level content
/// set". TV/desktop are untouched (still side nav → still chips, so no
/// D-pad navigation regresses — that's what the chips were built for).
class SeerrDiscoveryScreen extends StatefulWidget {
  const SeerrDiscoveryScreen({super.key});

  @override
  State<SeerrDiscoveryScreen> createState() => _SeerrDiscoveryScreenState();
}

class _SeerrDiscoveryScreenState extends State<SeerrDiscoveryScreen> with FocusableTab {
  DiscoverySection _selectedSection = DiscoverySection.movies;
  final _focusNodes = {for (final section in DiscoverySection.values) section: FocusNode(debugLabel: '$section')};

  final _moviesKey = GlobalKey<DiscoverKindScreenState>();
  final _tvKey = GlobalKey<DiscoverKindScreenState>();
  final _myRequestsKey = GlobalKey<MyRequestsScreenState>();
  final _serverRequestsKey = GlobalKey<MyRequestsScreenState>();
  final _refreshActionKey = GlobalKey<ScreenRefreshActionState>();

  @override
  void initState() {
    super.initState();
    // FocusableTabChip has no auto-scroll-into-view of its own — pressing UP
    // from the bottom-most content row correctly moved keyboard focus back
    // to a pill, but nothing scrolled the page back up to actually show it,
    // so it looked like UP had done nothing at all (#29 follow-up: "I can go
    // all the way down... but I don't seem to be able to click back up").
    for (final node in _focusNodes.values) {
      node.addListener(_handleChipFocusChange);
    }
  }

  // Discovery had no arrival auto-focus at all — Home and Library both
  // already focus their first content item the moment you land, so this was
  // inconsistent (#29 follow-up: "the first item to always be selected").
  // A single post-first-frame attempt (the original fix) almost always found
  // nothing to focus yet, since trending/popular/genres all load
  // asynchronously — this flag instead tells whichever section initially
  // opens to keep trying until IT has something to focus (see
  // DiscoverKindScreenState._autoFocused / MyRequestsScreenState._autoFocused).
  // Consumed after the first read so later rebuilds (switching sections,
  // etc.) don't keep re-arming it.
  bool _hasArmedInitialAutofocus = false;

  void _handleChipFocusChange() {
    for (final node in _focusNodes.values) {
      if (node.hasFocus) {
        scrollContextToCenter(node.context);
        return;
      }
    }
  }

  @override
  void dispose() {
    for (final node in _focusNodes.values) {
      node.removeListener(_handleChipFocusChange);
      node.dispose();
    }
    super.dispose();
  }

  /// BACKLOG-AA33: reloads what Discovery shows — the Seerr trending/popular
  /// rows and My Requests, the genre/studio/network catalog, the Trakt and
  /// scrob recommendation rows, the Friends summary and the watched state.
  /// Pull-to-refresh on mobile, the Refresh chip on desktop and TV.
  Future<void> _refreshDiscovery() async {
    final seerr = context.read<SeerrProvider>();
    final trakt = context.read<TraktRecommendationsProvider>();
    final scrob = context.read<ScrobRecommendationsProvider>();
    final watched = context.read<DiscoverWatchedCache>();
    seerr.clearDiscoverCatalogCache();
    await Future.wait<void>([
      seerr.refresh(),
      trakt.refresh(),
      scrob.refresh(),
      watched.refreshScrob(),
      _moviesKey.currentState?.reload() ?? Future<void>.value(),
      _tvKey.currentState?.reload() ?? Future<void>.value(),
    ]);
  }

  /// The refresh icon (desktop and TV; phones pull to refresh instead), the
  /// same icon Home has.
  Widget _buildRefreshAction(int lastIndex) {
    final sections = DiscoverySection.values;
    return ScreenRefreshAction(
      key: _refreshActionKey,
      onRefresh: () => unawaited(_refreshDiscovery()),
      onNavigateLeft: () => _focusNodes[sections[lastIndex]]?.requestFocus(),
      onNavigateDown: _focusContent,
      onBack: _focusSidebar,
    );
  }

  /// The pills (scrolling sideways when they don't fit) with the refresh icon
  /// fixed at the right edge, where Home and Social have it (Windows test
  /// feedback, 2026-10-23: it sat right after the last pill).
  Widget _buildPillBar({EdgeInsetsGeometry padding = EdgeInsets.zero}) => Padding(
    padding: padding,
    child: Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // A 4th chip (Friends, BACKLOG-X2) no longer reliably fits an
            // unscrollable Row on narrow phones.
            child: Row(children: DiscoverySection.values.map(_buildChip).toList()),
          ),
        ),
        _buildRefreshAction(DiscoverySection.values.length - 1),
      ],
    ),
  );

  void _selectSection(DiscoverySection section) {
    if (_selectedSection == section) return;
    setState(() => _selectedSection = section);
  }

  void _focusSidebar() {
    MainScreenFocusScope.of(context, listen: false)?.focusSidebar();
  }

  // Explicit keys are load-bearing here, not decorative: without one,
  // switching sections just patches the *same* DiscoverKindScreen element
  // (same runtime type, `kind` is only a field) via didUpdateWidget rather
  // than remounting it — since there's no didUpdateWidget override,
  // _genres/_companyPages stay whatever they were fetched for the
  // *previous* kind. That's exactly the bug reported: Discover TV's
  // Networks row rendered empty (its stale-from-Movies _companyPages keys
  // are movie studio ids, which don't match the TV catalog's network ids,
  // so the row's tiles filter to nothing) and tapping a genre tile called
  // fetchTvByGenre with a stale *movie* genre id, which fetched nothing.
  Widget _buildSectionContent(DiscoverySection section) {
    void focusChip() => _focusNodes[section]?.requestFocus();
    // Only ever true for the very first build's section — consumed
    // immediately so switching sections afterwards doesn't keep re-arming
    // auto-focus (that would steal focus back from wherever the user
    // deliberately navigated to).
    final autofocusOnLoad = !_hasArmedInitialAutofocus;
    _hasArmedInitialAutofocus = true;
    return switch (section) {
      DiscoverySection.movies => DiscoverKindScreen(
        key: _moviesKey,
        kind: DiscoverMediaKind.movie,
        onNavigateUpFromContent: focusChip,
        onNavigateToSidebar: _focusSidebar,
        autofocusOnLoad: autofocusOnLoad,
      ),
      DiscoverySection.tv => DiscoverKindScreen(
        key: _tvKey,
        kind: DiscoverMediaKind.tv,
        onNavigateUpFromContent: focusChip,
        onNavigateToSidebar: _focusSidebar,
        autofocusOnLoad: autofocusOnLoad,
      ),
      DiscoverySection.myRequests => MyRequestsScreen(
        key: _myRequestsKey,
        onNavigateUpFromContent: focusChip,
        onNavigateToSidebar: _focusSidebar,
        autofocusOnLoad: autofocusOnLoad,
      ),
      DiscoverySection.serverRequests => MyRequestsScreen(
        key: _serverRequestsKey,
        serverWide: true,
        onNavigateUpFromContent: focusChip,
        onNavigateToSidebar: _focusSidebar,
        autofocusOnLoad: autofocusOnLoad,
      ),
    };
  }

  // BACKLOG-AA5 (2026-10-10, real Android TV report): the top-level nav
  // shell (`main_screen.dart`'s `_focusContent`/`_selectTab`) hands off
  // focus from the side-nav rail into a section's own content via the
  // `FocusableTab` mixin — every other section (Library, Home, Search,
  // Downloads, Settings, Live TV) implements it; this screen never did,
  // so focus silently stayed on the side-nav icon on fresh navigation
  // into Discovery instead of reaching this screen's own `_focusContent`
  // chain below (itself correct, already reachable via DOWN-from-chips —
  // just never invoked from the top-level handoff).
  @override
  void focusActiveTabIfReady() => _focusContent();

  @override
  bool get resetsFocusOnReturn => PlatformDetector.isTV();

  // Previously used FocusScope.of(context).nextFocus() — Flutter's default
  // "next focusable in traversal order" fell through every remaining chip
  // to the right before ever reaching content below, since chips are
  // earlier in traversal order than any row beneath them (#29 follow-up:
  // "taken through all the pills at the top then down instead of just
  // down"). Each section now exposes its own focusFirst() to jump straight
  // into its first row instead.
  void _focusContent() {
    switch (_selectedSection) {
      case DiscoverySection.movies:
        _moviesKey.currentState?.focusFirst();
      case DiscoverySection.tv:
        _tvKey.currentState?.focusFirst();
      case DiscoverySection.myRequests:
        _myRequestsKey.currentState?.focusFirst();
      case DiscoverySection.serverRequests:
        _serverRequestsKey.currentState?.focusFirst();
    }
  }

  // Mirrors TabNavigationMixin.buildTabChip (library screens): moving focus
  // via LEFT/RIGHT switches the section immediately, same as the library
  // tabs already do — a separate Select press to "confirm" was the gap the
  // user flagged versus that existing pattern (#29 follow-up).
  void _focusAndSelect(DiscoverySection section) {
    _focusNodes[section]?.requestFocus();
    _selectSection(section);
  }

  static IconData _sectionIcon(DiscoverySection section) => switch (section) {
    DiscoverySection.movies => Symbols.movie_rounded,
    DiscoverySection.tv => Symbols.tv_rounded,
    DiscoverySection.myRequests => Symbols.bookmark_rounded,
    DiscoverySection.serverRequests => Symbols.groups_rounded,
  };

  // Mobile equivalent of LibrariesScreen._buildLibraryDropdownTitle — same
  // AppMenuButton pattern (BACKLOG-AA40), so it opens as a bottom sheet on
  // mobile exactly like the library picker does.
  Widget _buildDropdownTitle(BuildContext context) {
    return AppMenuButton<DiscoverySection>(
      tooltip: t.navigation.discovery,
      sheetTitle: t.navigation.discovery,
      onSelected: _selectSection,
      entriesBuilder: (context) => [
        for (final section in DiscoverySection.values)
          AppMenuItem<DiscoverySection>(
            value: section,
            label: section.label,
            icon: _sectionIcon(section),
            selected: section == _selectedSection,
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(_sectionIcon(_selectedSection), fill: 1, size: 20),
            const SizedBox(width: 8),
            Text(_selectedSection.label, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(width: 4),
            const AppIcon(Symbols.arrow_drop_down_rounded, fill: 1, size: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(DiscoverySection section) {
    final sections = DiscoverySection.values;
    final index = sections.indexOf(section);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FocusableTabChip(
        label: section.label,
        isSelected: _selectedSection == section,
        focusNode: _focusNodes[section],
        onSelect: () => _selectSection(section),
        onNavigateLeft: index > 0 ? () => _focusAndSelect(sections[index - 1]) : _focusSidebar,
        onNavigateRight: index < sections.length - 1
            ? () => _focusAndSelect(sections[index + 1])
            : () => _refreshActionKey.currentState?.requestFocus(),
        onNavigateDown: _focusContent,
        onBack: _focusSidebar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SeasonalEffectsLayer(child: _buildBody(context));

  Widget _buildBody(BuildContext context) {
    final useSideNav = PlatformDetector.shouldUseSideNavigation(context);

    // BACKLOG-AA9 follow-up (2026-10-10): Movies/TV on TV now render their
    // own pinned TvSpotlightBackground + spotlight HubRowList (see
    // DiscoverKindScreen._buildTvContent) — a full-bleed Stack, not a
    // sliver, so it can no longer sit inside this screen's CustomScrollView.
    // Composition mirrors `libraries_screen.dart`'s own TvSpotlightBackground
    // overlay exactly: the section's content fills the whole body, and the
    // tab chips float over it in a transparent bar instead of a separate
    // opaque one above a scroll view — matching the real reference screen
    // the user pointed at, not a bespoke variant. My Requests/Friends aren't
    // part of this rebuild and keep the CustomScrollView shape below.
    final isTvSpotlightSection =
        PlatformDetector.isTV() &&
        (_selectedSection == DiscoverySection.movies || _selectedSection == DiscoverySection.tv);
    if (isTvSpotlightSection) {
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            _buildSectionContent(_selectedSection),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ExcludeFocusTraversal(
                child: AppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  automaticallyImplyLeading: false,
                  title: _buildPillBar(),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // BACKLOG-AA50 (Feature 53 test feedback, 2026-10-19): on desktop the Movies
    // and TV hero runs up behind the pills, like TV and Home, instead of
    // starting below a separate pill row.
    final pillsOverHero =
        useSideNav &&
        !PlatformDetector.isTV() &&
        (_selectedSection == DiscoverySection.movies || _selectedSection == DiscoverySection.tv);
    if (pillsOverHero) {
      return SidebarBleed(
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                CustomScrollView(slivers: [_buildSectionContent(_selectedSection)]),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black.withValues(alpha: 0.55), Colors.transparent],
                      ),
                    ),
                    child: SidebarBleedInset(child: _buildPillBar(padding: const EdgeInsets.fromLTRB(12, 8, 12, 16))),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    const sections = DiscoverySection.values;
    final sectionIndex = sections.indexOf(_selectedSection);
    return Scaffold(
      body: SafeArea(
        // Phones: swipe sideways for the next or previous section, as on Library.
        child: SwipeTabSwitcher(
          onPrevious: sectionIndex > 0 ? () => _selectSection(sections[sectionIndex - 1]) : null,
          onNext: sectionIndex < sections.length - 1 ? () => _selectSection(sections[sectionIndex + 1]) : null,
          // Pull-to-refresh is for touch screens; desktop and TV have the
          // refresh icon after the pills instead.
          child: PullToRefresh(
            onRefresh: _refreshDiscovery,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                // BACKLOG-AA9 follow-up (2026-10-10, real device report, two
                // rounds): the pill row right below this already shows which
                // section is selected — a separate "My Requests"/"Friends" text
                // title was redundant. First fix just nulled the title, but the
                // app bar sliver itself still reserves its toolbar height even
                // with no title, so the pills stayed pushed down by an empty
                // bar — not visibly different from before. Omitting the sliver
                // entirely for useSideNav (desktop/TV) is what actually removes
                // the gap, matching Movies/TV's own transparent-overlay chips
                // (no separate app bar sliver at all there either). Mobile's
                // dropdown title is the only selector on that layout, so it
                // keeps its app bar.
                if (!useSideNav) DesktopSliverAppBar(title: _buildDropdownTitle(context), floating: true),
                if (useSideNav)
                  SliverToBoxAdapter(child: _buildPillBar(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4))),
                // BACKLOG-Y16 (2026-09-23, real device report): on TV, the first
                // hub row's focused card pops/glows via a scale transform
                // (DiscoveryHubSection's focusScale) that isn't clipped to the
                // row's own bounds — with nothing but this chip row directly
                // above it, that pop painted over the chips. Real breathing
                // room here (not present at all before) gives it somewhere to
                // expand into. Scoped to TV only, not `useSideNav` generally —
                // desktop's own focus-scale is smaller (1.02-1.03, same as
                // everywhere else in the app) and wasn't reported as
                // overlapping anything. Movies/TV no longer hit this path on TV
                // (see isTvSpotlightSection above) — still applies to My
                // Requests/Friends.
                if (PlatformDetector.isTV())
                  SliverToBoxAdapter(child: SizedBox(height: 20 * TvLayoutConstants.scaleOf(context))),
                _buildSectionContent(_selectedSection),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
