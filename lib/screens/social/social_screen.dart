import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import '../../focus/focusable_action_bar.dart';

import '../../i18n/strings.g.dart';
import '../../media/discover_media_item.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../mixins/refreshable.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/profile_avatar.dart';
import '../../providers/multi_server_provider.dart';
import '../../providers/scrob_profile_provider.dart';
import '../../services/social/social_feed.dart';
import '../../utils/formatters.dart';
import '../../utils/library_copies.dart';
import '../../widgets/comment_card.dart';
import '../../widgets/friend_comment_sheet.dart';
import '../../utils/media_navigation_helper.dart';
import '../../utils/platform_detector.dart';
import '../../widgets/page_header.dart';
import '../../widgets/pull_to_refresh.dart';
import '../../widgets/screen_refresh_action.dart';
import '../../media/media_hub.dart';
import '../../media/media_backend.dart';
import '../../widgets/generic_hub_row.dart';
import '../../widgets/hub_row_list.dart';
import '../../widgets/loading_indicator_box.dart';
import '../discovery/request_detail_screen.dart';
import '../main_screen.dart';
import '../profile/profile_screen.dart';
import '../../providers/scrob_pictures_provider.dart';

/// The Social tab (Feature 55 / BACKLOG-AA12): one place for what your
/// friends are up to, from scrob — the people you follow, what they watched
/// recently (and which of it is in your library) and what they commented on.
/// Shown only when scrob is set up. A window chip row (24 hours / 7 days /
/// 30 days) sets how far back it looks.
class SocialScreen extends StatefulWidget {
  const SocialScreen({super.key});

  @override
  State<SocialScreen> createState() => SocialScreenState();
}

/// A person on the "People you follow" row, or yourself ([own]) for the
/// header's "Your profile".
class _Person {
  final int id;
  final String name;
  final String? avatarUrl;
  final bool own;

  const _Person({required this.id, required this.name, this.avatarUrl, this.own = false});
}

class SocialScreenState extends State<SocialScreen> with FocusableTab, Refreshable, FullRefreshable {
  /// How far back the page looks (the user, 2026-10-21: no range choice,
  /// just 30 days).
  static const _window = Duration(days: 30);

  final _refreshActionKey = GlobalKey<ScreenRefreshActionState>();
  final _hubListKey = GlobalKey<HubRowListState>(debugLabel: 'social_rows');
  final _commentsKey = GlobalKey<GenericHubRowState<SocialComment>>(debugLabel: 'social_comments');

  bool _loading = true;
  SocialSnapshot _snapshot = const SocialSnapshot();
  SocialFeed _feed = const SocialFeed();

  /// Which watched and commented titles a server has, found when the feed
  /// loads so every card already points at its library page or Discovery's.
  LibraryCopyIndex _libraryCopies = const {};
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  void refresh() => unawaited(_load());

  @override
  void fullRefresh() => unawaited(_load(force: true));

  Future<void> _load({bool force = false}) async {
    final generation = ++_loadGeneration;
    final profiles = context.read<ScrobProfileProvider>();
    final multiServer = context.read<MultiServerProvider?>();
    if (_snapshot.own == null) setState(() => _loading = true);

    final snapshot = await profiles.socialSnapshot(force: force);
    final feed = buildSocialFeed(
      friends: snapshot.friends,
      profiles: snapshot.profiles,
      window: _window,
      now: DateTime.now(),
    );
    final libraryCopies = await indexLibraryCopies(multiServer, [
      for (final w in feed.watches) _discoverItem(w),
      for (final c in feed.comments) _commentItem(c),
    ]);

    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _snapshot = snapshot;
      _feed = feed;
      _libraryCopies = libraryCopies;
      _loading = false;
    });
  }

  DiscoverMediaItem _discoverItem(SocialWatch watch) => DiscoverMediaItem(
    tmdbId: watch.tmdbId,
    title: watch.title,
    posterPath: watch.posterPath,
    mediaType: watch.isShow ? DiscoverMediaKind.tv : DiscoverMediaKind.movie,
    source: DiscoverSource.scrobProfile,
  );

  void _focusSidebar() => MainScreenFocusScope.of(context, listen: false)?.focusSidebar();

  void _focusRows() => _hubListKey.currentState?.requestFocus();

  @override
  void focusActiveTabIfReady() {
    if (_hasRows) {
      _focusRows();
    } else {
      _refreshActionKey.currentState?.requestFocus();
    }
  }

  @override
  bool get resetsFocusOnReturn => PlatformDetector.isTV();

  bool get _hasRows => _people.isNotEmpty || !_feed.isEmpty;

  String? _picture(int id, String? url) => scrobAvatarUrl(context, id, url, listen: false);

  /// The people you follow. You aren't one of them: your own profile is the
  /// header's "Your profile" (UI-26).
  ///
  /// Pictures go through [scrobAvatarUrl] without listening: also read outside a build (the row's
  /// activation), and [build] watches the provider itself.
  List<_Person> get _people => [
    for (final f in _snapshot.friends) _Person(id: f.id, name: f.displayName, avatarUrl: _picture(f.id, f.avatarUrl)),
  ];

  void _openOwnProfile() {
    final own = _snapshot.own;
    if (own == null) return;
    _openProfile(_Person(id: own.id, name: own.displayName, avatarUrl: _picture(own.id, own.avatarUrl), own: true));
  }

  /// A person's profile. It opens in this tab (Feature 76, Keep navigation on content pages) so the
  /// sidebar or bottom bar stays, or over it while that is off; Back returns to Social either way.
  void _openProfile(_Person person) => unawaited(
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          userId: person.id,
          initialDisplayName: person.own ? null : person.name,
          initialAvatarUrl: person.avatarUrl,
          showMyProfileLink: person.own,
        ),
      ),
    ),
  );

  DiscoverMediaItem _commentItem(SocialComment c) => DiscoverMediaItem(
    tmdbId: c.comment.tmdbId,
    title: c.comment.title ?? '',
    posterPath: c.comment.posterPath,
    mediaType: c.isShow ? DiscoverMediaKind.tv : DiscoverMediaKind.movie,
    source: DiscoverSource.scrobProfile,
  );

  /// A comment opens in full (a sheet on phones, a popup on TV and desktop);
  /// "Open title" from there goes to the library page or Discovery's.
  void _openComment(SocialComment c) {
    final item = _commentItem(c);
    final copy = _libraryCopies.copyOf(item);
    unawaited(
      showFriendCommentSheet(
        context,
        author: c.friend.displayName,
        avatarUrl: scrobAvatarUrl(context, c.friend.id, c.friend.avatarUrl, listen: false),
        title: c.comment.title ?? '',
        content: c.comment.content,
        createdAt: c.comment.createdAt,
        rating: c.comment.userRating,
        onOpenTitle: () {
          if (copy != null) {
            unawaited(navigateToMediaItemDetails(context, copy));
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(item: item)));
          }
        },
      ),
    );
  }

  String _ago(DateTime at) {
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return t.social.agoNow;
    if (diff.inHours < 1) return t.social.agoMinutes(count: diff.inMinutes);
    if (diff.inDays < 1) return t.social.agoHours(count: diff.inHours);
    return t.social.agoDays(count: diff.inDays);
  }

  String _names(List<SocialFriendRef> friends) => friends.length == 1
      ? friends.first.displayName
      : t.social.andOthers(first: friends.first.displayName, count: friends.length - 1);

  /// The header's actions (UI-26): "Your profile" on every device, then the
  /// refresh icon on desktop and TV (phones pull to refresh).
  Widget _headerActions() => ScreenRefreshAction(
    key: _refreshActionKey,
    onRefresh: () => unawaited(_load(force: true)),
    onNavigateLeft: _focusSidebar,
    onNavigateDown: _focusRows,
    onBack: _focusSidebar,
    leadingActions: [
      if (_snapshot.own != null)
        FocusableAction(
          icon: Symbols.account_circle_rounded,
          tooltip: t.social.yourProfile,
          onPressed: _openOwnProfile,
          child: _ownPicture(),
        ),
    ],
  );

  /// "Your profile" shows the picture of the profile you are signed in as; null
  /// (the plain icon) when it has none.
  Widget? _ownPicture() {
    final active = context.watch<ActiveProfileProvider?>()?.active;
    if (active?.avatarThumbUrl?.isNotEmpty != true) return null;
    return IconButton(
      icon: ProfileAvatar(profile: active, size: 32, showLockBadge: false),
      tooltip: t.social.yourProfile,
      onPressed: _openOwnProfile,
    );
  }

  static const _personIdPrefix = 'social-person:';

  /// A friend as a card on the shared person row: avatar and name, the way
  /// the cast row draws people. The id carries the scrob user id so the row's
  /// activation hook can open their profile.
  MediaItem _personItem(_Person p) => MediaItem(
    id: '$_personIdPrefix${p.id}',
    backend: MediaBackend.plex,
    kind: MediaKind.unknown,
    title: p.name,
    thumbPath: p.avatarUrl,
  );

  /// A watch on the shared poster rows: the title's own card, with who
  /// watched it and when as its second line.
  String _watchCaption(SocialWatch w) => '${_names(w.friends)} · ${_ago(w.watchedAt)}';

  List<SocialWatch> get _movieWatches => [
    for (final w in _feed.watches)
      if (!w.isShow) w,
  ];
  List<SocialWatch> get _showWatches => [
    for (final w in _feed.watches)
      if (w.isShow) w,
  ];

  /// One poster row of friends' watches. A title a server has opens its
  /// library page, one it doesn't the Discovery page — decided here, when the
  /// row is built.
  MediaHub _watchHub(String id, String title, List<SocialWatch> watches) => MediaHub(
    id: id,
    title: title,
    type: 'mixed',
    items: [
      for (final w in watches)
        (_libraryCopies.copyOf(_discoverItem(w)) ?? _discoverItem(w).toMediaItem()).copyWith(
          parentTitle: _watchCaption(w),
        ),
    ],
    size: watches.length,
  );

  List<MediaHub> _hubs() => [
    if (_people.isNotEmpty)
      MediaHub(
        id: 'social-people',
        title: t.social.following,
        type: 'person',
        items: [for (final p in _people) _personItem(p)],
        size: _people.length,
      ),
    if (_movieWatches.isNotEmpty) _watchHub('social-movies', t.social.watchedMovies, _movieWatches),
    if (_showWatches.isNotEmpty) _watchHub('social-shows', t.social.watchedShows, _showWatches),
    if (_feed.comments.isNotEmpty)
      MediaHub(id: 'social-comments', title: t.social.comments, type: 'comments', items: const [], size: 0),
  ];

  IconData _hubIcon(MediaHub hub) => switch (hub.id) {
    'social-people' => Symbols.group_rounded,
    'social-movies' => Symbols.movie_rounded,
    'social-shows' => Symbols.tv_rounded,
    _ => Symbols.comment_rounded,
  };

  /// A person card opens that friend's profile; every title card falls
  /// through to the rail's own routing (Discovery page, or the library page).
  Future<bool> _activate(MediaHub hub, MediaItem item) async {
    if (item.id.startsWith(_personIdPrefix)) {
      final id = int.tryParse(item.id.substring(_personIdPrefix.length));
      final person = _people.where((p) => p.id == id).firstOrNull;
      if (person != null) _openProfile(person);
      return true;
    }
    // Title cards open through the row's own routing: library copies to
    // their library page, the rest to Discovery's.
    return false;
  }

  /// The comments row sits in the shared list as an embedded section, the
  /// same way a detail page embeds its Comments row.
  Widget Function(BuildContext, VoidCallback, VoidCallback)? _embeddedFor(MediaHub hub) {
    if (hub.id != 'social-comments') return null;
    return (context, onNavigateUp, onNavigateDown) => GenericHubRow<SocialComment>(
      key: _commentsKey,
      items: _feed.comments,
      rowKey: 'social-comments',
      title: t.social.comments,
      icon: Symbols.comment_rounded,
      limitItems: false,
      showsCaption: false,
      inset: true,
      cardWidthOverride: 300,
      cardHeightOverride: 140,
      // The cards draw no focus of their own; the row draws the ring and glow.
      useFocusGlow: true,
      delegateFocusBorder: false,
      cardBuilder: (context, c, {required index, required width, required height, required isMixedHub}) =>
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openComment(c),
            child: CommentCard.rail(
              CommentView(
                heading: c.friend.displayName,
                avatarUrl: scrobAvatarUrl(context, c.friend.id, c.friend.avatarUrl),
                aboutTitle: c.comment.title,
                ratingLabel: c.comment.userRating == null ? null : formatRating(c.comment.userRating!),
                content: c.comment.content,
                agoLabel: _ago(c.comment.createdAt),
              ),
              width: width,
              height: height,
            ),
          ),
      onActivate: _openComment,
      onVerticalNavigation: (isUp) {
        (isUp ? onNavigateUp : onNavigateDown)();
        return true;
      },
      onBack: _focusSidebar,
      onNavigateToSidebar: _focusSidebar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ScrobProfileProvider>();
    // The people row's pictures follow "Use Jellyfin profile pictures" (see [_people]).
    context.watch<ScrobPicturesProvider?>();
    Widget body;
    if (!profiles.isAvailable) {
      body = Center(child: Text(t.social.notConnected));
    } else if (_loading) {
      body = const Center(child: LoadingIndicatorBox());
    } else if (_people.isEmpty && _feed.isEmpty) {
      body = Center(child: Text(t.scrobProfile.friendsEmpty));
    } else {
      body = PullToRefresh(
        onRefresh: () => _load(force: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              HubRowList(
                key: _hubListKey,
                hubs: _hubs(),
                rowGap: 0,
                // TV: the same card size as Home's rows (full-page grid size read as huge here).
                tvCardScale: 0.625,
                iconForHub: (hub, _) => _hubIcon(hub),
                onActivateItem: _activate,
                embeddedSectionBuilderForHub: _embeddedFor,
                embeddedFocusFirstForHub: (hub) =>
                    hub.id == 'social-comments' ? () => _commentsKey.currentState?.requestFocusAtStart() : null,
                onNavigateUp: () => _refreshActionKey.currentState?.requestFocus(),
                onNavigateToSidebar: _focusSidebar,
              ),
              if (_feed.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text(t.social.empty)),
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: .start,
          children: [
            PageHeader(title: t.social.title, actions: profiles.isAvailable ? _headerActions() : null),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
