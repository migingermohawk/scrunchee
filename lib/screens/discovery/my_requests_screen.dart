import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../media/discover_media_item.dart';
import '../../focus/input_mode_tracker.dart';
import '../../i18n/strings.g.dart';
import '../../providers/seerr_provider.dart';
import '../../widgets/media_context_menu.dart';
import '../../widgets/media_poster_grid.dart';

/// The "My Requests" section behind `NavigationTabId.discovery` — the full
/// list (not just the Home page's row preview) of everything the
/// signed-in profile has requested via Seerr, each with its live status.
///
/// Poster grid (2026-07-13: previously
/// a plain vertical list with a small 44x66 thumbnail, which read as
/// noticeably smaller/different-styled than a normal poster elsewhere in
/// the app — the user specifically asked for this to match Trending's own
/// grid/card look instead of a distinct list treatment). Since Feature 40
/// it's the shared library [MediaPosterGrid] itself, so posters match
/// Library browse exactly.
///
/// Returns a single sliver rather than owning its own `Scaffold`/app bar —
/// see `DiscoverKindScreen`'s doc comment for why (`SeerrDiscoveryScreen`
/// supplies the shared chrome).
class MyRequestsScreen extends StatefulWidget {
  /// Focuses whatever should receive focus when the user presses UP from
  /// this grid's first row — the Movies/TV/My Requests tab chips one level
  /// up, owned by the parent `SeerrDiscoveryScreen` (#29 follow-up).
  final VoidCallback? onNavigateUpFromContent;

  /// Focuses the left-hand sidebar when the user presses LEFT from the
  /// first column — every other library/browse grid supports this, this one
  /// no-opped instead (#29 follow-up).
  final VoidCallback? onNavigateToSidebar;

  /// When true, focuses the first grid cell the moment there's something to
  /// focus — set only for the section this screen initially opens on, by
  /// the parent `SeerrDiscoveryScreen` (#29 follow-up).
  final bool autofocusOnLoad;

  /// BACKLOG-AA1: when true, lists every person on the server's active
  /// (pending/approved/processing, not declined) requests instead of just
  /// the signed-in profile's own.
  final bool serverWide;

  const MyRequestsScreen({
    super.key,
    this.onNavigateUpFromContent,
    this.onNavigateToSidebar,
    this.autofocusOnLoad = false,
    this.serverWide = false,
  });

  @override
  State<MyRequestsScreen> createState() => MyRequestsScreenState();
}

/// Public so `SeerrDiscoveryScreen` can reach [focusFirst] via a `GlobalKey`
/// — this grid previously had no D-pad support at all, pure `GestureDetector`
/// (#29 follow-up).
class MyRequestsScreenState extends State<MyRequestsScreen> {
  final Map<int, FocusNode> _focusNodes = {};

  /// Guards [MyRequestsScreen.autofocusOnLoad] to a single attempt, made
  /// once [myRequests] actually has something in it (#29 follow-up — same
  /// reasoning as DiscoverKindScreenState._autoFocused).
  bool _autoFocused = false;

  FocusNode _nodeFor(int index) => _focusNodes.putIfAbsent(index, () => FocusNode(debugLabel: 'my_request_$index'));

  @override
  void dispose() {
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void focusFirst() => _nodeFor(0).requestFocus();

  @override
  Widget build(BuildContext context) {
    final seerr = context.watch<SeerrProvider>();
    final requests = widget.serverWide
        ? seerr.serverRequests
              .where(
                (r) =>
                    // BACKLOG-X4: a restricted profile can't see titles it couldn't discover.
                    seerr.restrictions.allows(r.media) && r.isActive,
              )
              .toList()
        // Only what is still waiting or downloading: once something is in the library (even
        // partly) the library and the notifications take over.
        : seerr.myRequests.where((r) => r.isActive).toList();
    final theme = Theme.of(context);

    // Both lists say what they leave out.
    final note = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Text(
        widget.serverWide ? t.seerr.serverRequestsNote : t.seerr.myRequestsNote,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );

    if (requests.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              widget.serverWide ? t.seerr.noServerRequests : t.seerr.noRequestsYet,
              style: theme.textTheme.bodyLarge,
            ),
            note,
          ],
        ),
      );
    }

    if (widget.autofocusOnLoad && !_autoFocused) {
      _autoFocused = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && InputModeTracker.isKeyboardMode(context)) focusFirst();
      });
    }

    // BACKLOG-AA9 follow-up (2026-10-10, real device report): a hero was
    // tried here too, but the user explicitly asked for it to be removed —
    // My Requests isn't a "browse a catalog" screen the way Movies/TV/
    // Library are, and should instead read like a plain Library Browse
    // grid (which is exactly what this already was before AA9 touched it).
    // Feature 40 (2026-10-13): the shared library poster grid + MediaCard,
    // so posters are exactly Library browse's size. Status shows as the
    // poster's corner badge; requester and full status live on
    // RequestDetailScreen, which a tap opens (isDiscoverItem routing).
    // Long-press gives MediaContextMenu's Discovery set: Mark as Watched and
    // Rate (scrob, else the Jellyfin copy), plus Cancel Request here.
    // UI-15: one line under each poster says where the request has got to
    // (or, on Server Requests, whose it is); the corner badge stays.
    final items = [
      for (final r in requests)
        r.media
            .copyWith(requestStatus: r.status)
            .toMediaItem()
            .withRequestCaption(requestCaption(r, showRequester: widget.serverWide)),
    ];
    final grid = MediaPosterGrid(
      totalItems: items.length,
      itemAt: (index) => items[index],
      focusNodeAt: _nodeFor,
      onNavigateUpFromFirstRow: widget.onNavigateUpFromContent,
      onNavigateLeftFromFirstColumn: widget.onNavigateToSidebar,
    );
    // Cancel Request joins the long-press menu on My Requests only; Refresh request on both lists
    // (Server Requests only for an administrator).
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: note),
        RequestMenuScope(serverWide: widget.serverWide, child: grid),
      ],
    );
  }
}

/// The line under a request's poster (UI-15). Server Requests name who asked;
/// otherwise it's where the request has got to.
@visibleForTesting
String requestCaption(SeerrRequest request, {required bool showRequester}) {
  final name = request.requestedByName?.trim();
  if (showRequester && name != null && name.isNotEmpty) return t.seerr.captionRequestedBy(name: name);
  if (request.approvalStatus == RequestApprovalStatus.pending) return t.seerr.captionWaitingForApproval;
  return switch (request.status) {
    RequestStatus.processing =>
      request.progress == null
          ? t.seerr.captionDownloading
          : t.seerr.captionDownloadingPercent(percent: (request.progress! * 100).round()),
    RequestStatus.partiallyAvailable => t.seerr.captionPartlyInLibrary,
    RequestStatus.available => t.seerr.captionInLibrary,
    RequestStatus.pending => t.seerr.captionWaitingForApproval,
    RequestStatus.approved || RequestStatus.notRequested || RequestStatus.unknown => t.seerr.captionApproved,
  };
}
