import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../media/discover_media_item.dart';
import '../providers/discover_watched_cache.dart';
import '../theme/mono_tokens.dart';
import 'app_icon.dart';
import 'seerr_status_badge.dart';

// Feature 46: the old `DiscoveryMediaCard` poster card was deleted — every
// Discovery row now renders the library's own `MediaCard` (see
// `DiscoveryHubSection`). Only the two badges MediaCard draws on Discovery
// stand-ins live here.

/// Small round request-status icon pinned to a Discovery poster's top-right
/// corner. Public so `MediaCard` can draw the same badge on Discovery
/// stand-in items (`DiscoverMediaItem.toMediaItem`) — Feature 40, which
/// moved My/Server Requests onto the shared library poster grid.
///
/// UI-04: a status that says nothing ("not requested", or Seerr's "unknown")
/// shows no badge, unless a media server has the title: then it's the green
/// "available" badge, as for any title Seerr knows is in the library. That
/// answer comes from [DiscoverWatchedCache]'s library lookup, given
/// [tmdbId].
class DiscoveryStatusBadge extends StatelessWidget {
  final RequestStatus status;
  final int? tmdbId;
  final bool isShow;
  final double iconSize;
  final double padding;

  const DiscoveryStatusBadge({
    super.key,
    required this.status,
    this.tmdbId,
    this.isShow = false,
    this.iconSize = 16,
    this.padding = 4,
  });

  // Colors shared with seerr_status_badge.dart's seerrStatusPresentation
  // (RequestDetailScreen's status pill) — imported from there rather than
  // redefined here, so the two can't drift apart again (2026-09-01
  // follow-up).
  (IconData, Color) _iconAndColor(RequestStatus status) => switch (status) {
    RequestStatus.pending => (Symbols.hourglass_top_rounded, seerrStatusAmber),
    RequestStatus.approved => (Symbols.check_rounded, seerrStatusAmber),
    RequestStatus.processing => (Symbols.downloading_rounded, seerrStatusAmber),
    RequestStatus.partiallyAvailable => (Symbols.incomplete_circle_rounded, seerrStatusGreen),
    RequestStatus.available => (Symbols.check_circle_rounded, seerrStatusGreen),
    // Never drawn: build shows nothing, or "available", for these.
    RequestStatus.notRequested || RequestStatus.unknown => (Symbols.help_rounded, Colors.grey),
  };

  @override
  Widget build(BuildContext context) {
    var shown = status;
    if (status == RequestStatus.notRequested || status == RequestStatus.unknown) {
      final id = tmdbId;
      final inLibrary = id != null && context.watch<DiscoverWatchedCache?>()?.isInLibrary(id, isShow: isShow) == true;
      if (!inLibrary) return const SizedBox.shrink();
      shown = RequestStatus.available;
    }
    final (icon, color) = _iconAndColor(shown);
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), shape: BoxShape.circle),
      child: AppIcon(icon, fill: 1, size: iconSize, color: color),
    );
  }
}

/// Watched check pinned to a Discovery poster's top-left corner (Feature 41)
/// — the request-status badge already owns top-right. Discovery rows drop
/// marked-watched titles, but search, a cast member's "View All" and (with
/// "hide watched content" off) library-watched titles still show them, so
/// this is how those surfaces say "you've seen this". Same white check
/// circle as [WatchedIndicator]. Follows [DiscoverWatchedCache], so it
/// appears as soon as a mark lands or a library lookup resolves; draws
/// nothing without a cache (tests) or before an answer.
class DiscoveryWatchedBadge extends StatelessWidget {
  final int tmdbId;
  final bool isShow;
  final double iconSize;
  final double padding;

  const DiscoveryWatchedBadge({
    super.key,
    required this.tmdbId,
    required this.isShow,
    this.iconSize = 16,
    this.padding = 4,
  });

  @override
  Widget build(BuildContext context) {
    final cache = context.watch<DiscoverWatchedCache?>();
    if (cache?.isWatched(tmdbId, isShow: isShow) != true) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: tokens(context).text,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 4)],
      ),
      child: AppIcon(Symbols.check_rounded, fill: 1, color: tokens(context).bg, size: iconSize),
    );
  }
}
