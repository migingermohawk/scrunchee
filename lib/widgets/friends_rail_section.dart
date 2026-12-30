import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n/strings.g.dart';
import '../models/friends/friend_entry.dart';
import '../models/scrob/scrob_rating.dart';
import '../models/scrob/scrob_watcher.dart';
import '../models/trakt/trakt_ids.dart';
import '../providers/scrob_ratings_provider.dart';
import '../providers/trakt_friends_activity_provider.dart';
import '../screens/profile/profile_screen.dart';
import '../utils/formatters.dart';
import '../utils/platform_detector.dart';
import 'app_icon.dart';
import 'avatar_image.dart';
import 'generic_hub_row.dart';
import 'overlay_sheet.dart';
import 'scrob_rating_composer_sheet.dart';
import '../providers/scrob_pictures_provider.dart';

/// The detail pages' one "Friends" rail (Feature 55 / BACKLOG-AA32): your own
/// rate/edit tile first, then one card per friend across every tracker we
/// track, each card merging what they did — watched (date), rating, review.
/// It replaces the separate scrob Ratings rail and Trakt Friends rail.
/// Selecting a scrob friend's card opens their profile page.
///
/// Open comments (Trakt, TMDB, scrob) are not part of it: they stay in
/// `TraktCommentsSection`. Which friends appear still follows each source's
/// own toggle (scrob friends' ratings, Trakt friends' activity).
///
/// Renders nothing while loading, and nothing when there is no friend and no
/// rate tile to offer (scrob not set up).
class FriendsRailSection extends StatefulWidget {
  final TraktIds ids;
  final bool isShow;
  final int? seasonNumber;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;
  final TextStyle? titleStyle;
  final bool applyHorizontalPadding;

  /// Fires after your own rating is saved here, so the detail page can
  /// refresh its separate scrob rating chip.
  final VoidCallback? onRatingChanged;

  /// Scales the shared rail's TV card size (see [GenericHubRow.tvCardScale]);
  /// the card size itself comes from the shared rail, never from the caller.
  final double tvCardScale;
  final double? topPadding;

  const FriendsRailSection({
    super.key,
    required this.ids,
    required this.isShow,
    this.seasonNumber,
    this.onNavigateUp,
    this.onNavigateDown,
    this.titleStyle,
    this.applyHorizontalPadding = true,
    this.onRatingChanged,
    this.tvCardScale = 1.0,
    this.topPadding,
  });

  @override
  State<FriendsRailSection> createState() => FriendsRailSectionState();
}

class FriendsRailSectionState extends State<FriendsRailSection> {
  final _rowKey = GlobalKey<GenericHubRowState<Object>>();
  bool _loaded = false;
  bool _scrobAvailable = false;
  ScrobRating? _own;
  List<FriendEntry> _friends = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final scrob = Provider.of<ScrobRatingsProvider?>(context, listen: false);
    final trakt = Provider.of<TraktFriendsActivityProvider?>(context, listen: false);
    final tmdbId = widget.ids.tmdb;
    // Your own rate tile needs only a Scrob connection; friends' ratings and watches also need
    // "Show friends' Scrob ratings".
    final canRate = scrob != null && scrob.isConnected && tmdbId != null;
    final friendsShown = canRate && scrob.isAvailable;

    final results = await Future.wait<Object?>([
      friendsShown
          ? scrob.ratingsFor(tmdbId: tmdbId, isShow: widget.isShow, seasonNumber: widget.seasonNumber)
          : canRate
          ? scrob.ownRatingFor(tmdbId: tmdbId, isShow: widget.isShow, seasonNumber: widget.seasonNumber)
          : Future<Object?>.value(null),
      friendsShown ? scrob.watchersFor(tmdbId: tmdbId, isShow: widget.isShow) : Future<Object?>.value(null),
      trakt != null && trakt.isAvailable
          ? trakt.activityFor(ids: widget.ids, isShow: widget.isShow)
          : Future<Object?>.value(null),
    ]);
    if (!mounted) return;

    final ratings = switch (results[0]) {
      final ScrobRatingsForTitle r => r,
      final ScrobRating own => ScrobRatingsForTitle(own: own),
      _ => null,
    };
    final watchers = (results[1] as List<ScrobWatcher>?) ?? const <ScrobWatcher>[];
    final traktActivity = (results[2] as List<TraktFriendActivity>?) ?? const [];

    final entries = <FriendEntry>[
      ...mergeScrobFriends(ratings: ratings?.friends ?? const [], watchers: watchers),
      ...traktActivity.map(FriendEntry.fromTrakt),
    ];
    setState(() {
      _scrobAvailable = canRate;
      _own = ratings?.own;
      _friends = sortFriendEntries(entries);
      _loaded = true;
    });
  }

  void focusFirst() => _rowKey.currentState?.requestFocusAtStart();

  Future<void> _openComposer() async {
    final tmdbId = widget.ids.tmdb;
    if (tmdbId == null) return;
    final saved = await OverlaySheetController.showAdaptive(
      context,
      builder: (context) =>
          ScrobRatingComposerSheet(tmdbId: tmdbId, isShow: widget.isShow, seasonNumber: widget.seasonNumber),
      anchorToPointer: false,
    );
    if (saved == null || !mounted) return;
    unawaited(_load());
    widget.onRatingChanged?.call();
  }

  void _openFriend(FriendEntry entry) {
    final scrobId = entry.scrobUserId;
    if (scrobId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ProfileScreen(userId: scrobId, initialDisplayName: entry.displayName, initialAvatarUrl: entry.avatarUrl),
        ),
      );
      return;
    }
    // Trakt has no profile page in the app; open theirs on trakt.tv (not on
    // TV, where there is no browser to open it in).
    final slug = entry.traktSlug;
    if (slug != null && !PlatformDetector.isTV()) {
      unawaited(launchUrl(Uri.parse('https://trakt.tv/users/$slug'), mode: LaunchMode.externalApplication));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    // The rate tile is a real action on its own; without it (scrob not set
    // up) the rail only exists when a friend has touched this title.
    if (!_scrobAvailable && _friends.isEmpty) return const SizedBox.shrink();

    // The shared row engine draws the row (title, scroll arrows, focus,
    // scale, border); the items are your rate tile (null) and the friends.
    final items = <Object>[if (_scrobAvailable) _rateTile, ..._friends];
    return Padding(
      padding: EdgeInsets.only(top: widget.topPadding ?? 8),
      child: GenericHubRow<Object>(
        // On a title page Back leaves the page from these rows too.
        onBack: () => Navigator.maybePop(context),
        key: _rowKey,
        items: items,
        rowKey: 'friends_rail',
        title: t.trakt.friendsActivitySectionTitle,
        icon: Symbols.group_rounded,
        limitItems: false,
        showsCaption: false,
        inset: !widget.applyHorizontalPadding,
        // The same wide (16:9) card size as the Genres and Studio rows.
        forceWideAspectRatio: true,
        tvCardScale: widget.tvCardScale,
        // These cards draw no focus of their own, so the row draws the ring and glow (it was
        // invisible on TV: you could not see which friend the remote was on).
        useFocusGlow: true,
        delegateFocusBorder: false,
        cardBuilder: (context, item, {required index, required width, required height, required isMixedHub}) =>
            item is FriendEntry
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openFriend(item),
                child: _FriendCard(entry: item, width: width, height: height),
              )
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_openComposer()),
                child: _RateTile(own: _own, width: width, height: height),
              ),
        onActivate: (item) => item is FriendEntry ? _openFriend(item) : unawaited(_openComposer()),
        onVerticalNavigation: (isUp) {
          final target = isUp ? widget.onNavigateUp : widget.onNavigateDown;
          if (target == null) return false;
          target();
          return true;
        },
      ),
    );
  }
}

/// Marks the leading rate tile among the row's items.
const Object _rateTile = _RateTileMarker();

class _RateTileMarker {
  const _RateTileMarker();
}

class _RateTile extends StatelessWidget {
  final ScrobRating? own;
  final double width;
  final double height;

  const _RateTile({required this.own, required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rated = own;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
      child: Center(
        child: Column(
          mainAxisSize: .min,
          children: [
            AppIcon(
              rated == null ? Symbols.star_rounded : Symbols.edit_rounded,
              fill: 1,
              size: 24,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 6),
            Text(
              rated == null ? t.trakt.scrobRateAction : t.trakt.scrobYourRating(rating: formatRating(rated.rating)),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// One friend: avatar and name, then stars, when they watched, and their
/// review as a short excerpt when there is room.
class _FriendCard extends StatelessWidget {
  final FriendEntry entry;
  final double width;
  final double height;

  const _FriendCard({required this.entry, required this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final avatarUrl = scrobAvatarUrl(context, entry.scrobUserId, entry.avatarUrl);
    final rating = entry.rating;
    final watchedAt = entry.watchedAt;
    final showReview = entry.hasReview && height >= 112;

    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(12),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
      child: Column(
        crossAxisAlignment: .start,
        mainAxisSize: .min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                backgroundImage: avatarUrl != null ? avatarImageProvider(context, avatarUrl, diameter: 28) : null,
                child: avatarUrl == null ? const AppIcon(Symbols.person_rounded, size: 16) : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.displayName,
                  style: theme.textTheme.labelLarge?.copyWith(fontWeight: .w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (rating != null)
            Row(
              mainAxisSize: .min,
              children: [
                Icon(Symbols.star_rounded, fill: 1, size: 14, color: Colors.amber.shade700),
                const SizedBox(width: 2),
                Text(formatRating(rating), style: theme.textTheme.labelMedium),
              ],
            )
          else
            Text(t.trakt.friendWatched, style: theme.textTheme.labelMedium?.copyWith(color: muted)),
          if (watchedAt != null)
            Text(
              formatAbbreviatedDate(watchedAt.toIso8601String()),
              style: theme.textTheme.labelSmall?.copyWith(color: muted),
            ),
          if (showReview) ...[
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                entry.review!.trim(),
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
