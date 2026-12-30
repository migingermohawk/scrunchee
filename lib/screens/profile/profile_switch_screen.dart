import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../navigation/profile_navigation_scope.dart';
import '../../connection/connection_registry.dart';
import '../../focus/focusable_wrapper.dart';
import '../../focus/focus_theme.dart';
import '../../i18n/strings.g.dart';
import '../../media/media_backend.dart';
import '../../mixins/mounted_set_state_mixin.dart';
import '../../profiles/active_profile_provider.dart';
import '../../profiles/jellyfin_public_users_service.dart';
import '../../profiles/plex_home_service.dart';
import '../../profiles/profile.dart';
import '../../profiles/profile_activation.dart';
import '../../profiles/profile_avatar.dart';
import '../../profiles/profile_connection.dart';
import '../../profiles/profile_connection_registry.dart';
import '../../profiles/profile_registry.dart';
import '../../profiles/profile_management.dart';
import '../../profiles/profiles_view.dart';
import '../../services/app_exit_service.dart';
import '../../services/storage_service.dart';
import '../../utils/platform_detector.dart';
import '../../utils/scroll_utils.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_menu.dart';
import '../../widgets/overlay_sheet.dart';
import '../../widgets/backend_badge.dart';
import '../../widgets/focusable_popup_menu_button.dart';
import '../../widgets/focused_scroll_scaffold.dart';
import '../../widgets/horizontal_scroll_with_arrows.dart';
import '../../widgets/profile_switching_overlay.dart';
import '../libraries/state_messages.dart';
import 'add_local_profile_screen.dart';
import 'profile_teardown.dart';
import 'profile_detail_screen.dart';

/// Flat picker showing every [Profile] in the system — Plex Home users
/// auto-surfaced from connected accounts, plus user-created locals.
///
/// Each tile shows avatar, name, an Active badge for the current profile,
/// and one backend chip per connection bound to the profile (parent Plex
/// account + any borrowed connections for Plex Home users).
class ProfileSwitchScreen extends StatefulWidget {
  final bool requireSelection;

  /// False when embedded as bottom-sheet content (2026-09-04 follow-up to
  /// BACKLOG-C13, mobile-only "switch profile while already logged in"
  /// flow) — skips the app bar/[PopScope]/full-screen [Scaffold] and just
  /// renders the profile picker content, since [OverlaySheetController]
  /// already provides the sheet's own chrome/dismissal. The mandatory
  /// [requireSelection] flow always keeps chrome — a dismissible sheet
  /// doesn't fit a pick you can't skip.
  final bool showChrome;

  /// BACKLOG-AA88: the list from the profile-picture menu is for switching
  /// only: no three-dot menus and no Add profile. Managing happens on "My
  /// profile" and in Settings → Server Connection & Profiles, where what you
  /// may manage depends on the plugin's setting.
  final bool switchOnly;

  const ProfileSwitchScreen({
    super.key,
    this.requireSelection = false,
    this.showChrome = true,
    this.switchOnly = false,
  });

  @override
  State<ProfileSwitchScreen> createState() => _ProfileSwitchScreenState();
}

class _ProfileSwitchScreenState extends State<ProfileSwitchScreen> with MountedSetStateMixin {
  bool _allowPop = false;
  final Map<String, FocusNode> _profileFocusNodes = {};
  final Map<String, FocusNode> _profileMenuFocusNodes = {};
  final Map<String, GlobalKey<AppMenuButtonState<_TileAction>>> _profileMenuKeys = {};
  // TV/desktop's row (_profileRow) is horizontal - FocusableWrapper's own
  // autoScroll deliberately only follows a VERTICAL ancestor scrollable
  // (same reasoning discovery_hub_section.dart's own doc gives), so it never
  // moved this row on its own. With 5+ profiles the 5th+ tile could gain
  // focus (border/glow visible) while sitting off-screen, unreachable-
  // looking (2026-09-12 bug report). Driven manually via each tile's
  // onFocusChange instead, same pattern discovery_hub_section.dart uses.
  final ScrollController _profileRowScrollController = ScrollController();

  /// The profile the remote was put on when the screen opened (the first tile). The list can be
  /// re-sorted by recent use after it first loads; while focus is still on this profile, it follows
  /// the new first tile instead of staying on a tile that has moved along the row.
  String? _autoFocusedProfileId;
  bool _switching = false;
  Stream<ProfilesView>? _viewStream;
  StorageService? _viewStreamStorage;
  StorageService? _storage;
  Future<StorageService>? _storageFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureViewStream();
    if (_storage == null) {
      unawaited(
        (_storageFuture ??= StorageService.getInstance()).then((s) {
          setStateIfMounted(() => _storage = s);
        }),
      );
    }
  }

  void _ensureViewStream() {
    if (_viewStream != null && identical(_viewStreamStorage, _storage)) return;
    _viewStreamStorage = _storage;
    _viewStream = watchProfilesView(
      profiles: context.read<ProfileRegistry>(),
      profileConnections: context.read<ProfileConnectionRegistry>(),
      connections: context.read<ConnectionRegistry>(),
      plexHome: context.read<PlexHomeService>(),
      jellyfinPublicUsers: context.read<JellyfinPublicUsersService>(),
      storage: _storage,
    );
  }

  @override
  void dispose() {
    for (final node in _profileFocusNodes.values) {
      node.dispose();
    }
    for (final node in _profileMenuFocusNodes.values) {
      node.dispose();
    }
    _profileRowScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _ensureViewStream();
    final streamBuilder = StreamBuilder<ProfilesView>(
      stream: _viewStream,
      builder: (context, snapshot) {
        // No initialData: rendering ProfilesView.empty while the first
        // combine is in flight flashes the "No profiles available" error
        // state on every open.
        final loading = snapshot.data == null;
        final view = snapshot.data ?? ProfilesView.empty;
        _pruneProfileFocusResources(view.profiles.map((p) => p.id).toSet());
        // `context.select` only rebuilds when `activeId` actually
        // changes. `context.watch` would rebuild on every provider
        // notification — combined with the stream, that doubles the
        // build cost on each profile-switch.
        final activeId = context.select<ActiveProfileProvider, String?>((p) => p.activeId);
        final isMobile = PlatformDetector.isMobile(context);

        if (!widget.showChrome) {
          // Sheet content (2026-09-04 follow-up to BACKLOG-C13) — always
          // the mobile column treatment, since this mode is only ever used
          // on phones (see [showChrome]'s doc). No slivers/Scaffold here —
          // OverlaySheetController already provides the sheet's own
          // scrolling container and chrome.
          return Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: view.profiles.isEmpty
                    ? SizedBox(
                        height: 160,
                        child: loading
                            ? const Center(child: CircularProgressIndicator())
                            : EmptyStateWidget(
                                message: t.messages.noProfilesAvailable,
                                subtitle: t.messages.contactAdminForProfiles,
                                icon: Symbols.person_off_rounded,
                              ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: .min,
                          children: [_profileColumn(view, activeId), const SizedBox(height: 24), _addProfileButton()],
                        ),
                      ),
              ),
              if (_switching) const ProfileSwitchingOverlay(),
            ],
          );
        }

        return Stack(
          children: [
            FocusedScrollScaffold(
              title: Text(t.screens.switchProfile),
              automaticallyImplyLeading: !widget.requireSelection,
              onBackPressed: widget.requireSelection ? () => unawaited(AppExitService.requestExit()) : null,
              slivers: [
                if (view.profiles.isEmpty)
                  SliverFillRemaining(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : EmptyStateWidget(
                            message: t.messages.noProfilesAvailable,
                            subtitle: t.messages.contactAdminForProfiles,
                            icon: Symbols.person_off_rounded,
                          ),
                  )
                else if (isMobile)
                  // Vertical on phones (#29 follow-up, 2026-09-04) — the
                  // horizontal row BACKLOG-C13 unified onto every platform
                  // reads better on TV/desktop's wide screens, but cramped
                  // on a phone's narrow-and-tall one; a natural-height
                  // column lets the screen's own scaffold handle overflow
                  // instead of forcing a fixed-height horizontal scroller.
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        mainAxisSize: .min,
                        children: [_profileColumn(view, activeId), const SizedBox(height: 32), _addProfileButton()],
                      ),
                    ),
                  )
                else
                  // Centered as a block just above screen middle, matching
                  // Plex/Netflix-style profile pickers — the previous
                  // desktop/mobile-only scrollable vertical list read as
                  // stuck in the top-left corner (originally a TV-only
                  // layout, #29 follow-up; unified for every platform,
                  // BACKLOG-C13) and dropped connection-status info that
                  // the old list rows showed — restored as a subtitle
                  // under each tile's name, see [_ProfileTile.chips].
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Align(
                      alignment: const Alignment(0, -0.15),
                      child: Column(
                        mainAxisSize: .min,
                        children: [
                          _profileRow(view, activeId),
                          SizedBox(height: 32 * _tileScale),
                          _addProfileButton(scale: _tileScale),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (_switching) const ProfileSwitchingOverlay(),
          ],
        );
      },
    );

    if (!widget.showChrome) return streamBuilder;

    return PopScope(
      canPop: !widget.requireSelection || _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.requireSelection) {
          unawaited(AppExitService.requestExit());
        }
      },
      child: streamBuilder,
    );
  }

  FocusNode _profileFocusNode(Profile profile) {
    return _profileFocusNodes.putIfAbsent(profile.id, () => FocusNode(debugLabel: 'ProfileTile:${profile.id}'));
  }

  FocusNode _profileMenuFocusNode(Profile profile) {
    return _profileMenuFocusNodes.putIfAbsent(profile.id, () => FocusNode(debugLabel: 'ProfileActions:${profile.id}'));
  }

  GlobalKey<AppMenuButtonState<_TileAction>> _profileMenuKey(Profile profile) {
    return _profileMenuKeys.putIfAbsent(profile.id, () => GlobalKey<AppMenuButtonState<_TileAction>>());
  }

  void _pruneProfileFocusResources(Set<String> activeIds) {
    // Runs during build (from the StreamBuilder). Detach the map entries
    // synchronously so tiles never receive a stale node, but defer the
    // actual dispose to after the frame: on TV the pruned tile's node is
    // often the one holding primary focus (the profile just signed out /
    // deleted), and disposing the focused node mid-build wedges the focus
    // system on DPAD-only devices.
    final removed = <FocusNode>[];
    for (final id in _profileFocusNodes.keys.toList()) {
      if (!activeIds.contains(id)) {
        final node = _profileFocusNodes.remove(id);
        if (node != null) removed.add(node);
      }
    }
    for (final id in _profileMenuFocusNodes.keys.toList()) {
      if (!activeIds.contains(id)) {
        final node = _profileMenuFocusNodes.remove(id);
        if (node != null) removed.add(node);
      }
    }
    for (final id in _profileMenuKeys.keys.toList()) {
      if (!activeIds.contains(id)) {
        _profileMenuKeys.remove(id);
      }
    }
    if (removed.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final node in removed) {
          node.dispose();
        }
      });
    }
  }

  void _openProfileMenu(Profile profile) {
    _profileMenuKeys[profile.id]?.currentState?.showButtonMenu();
  }

  /// [scale] grows the button with the tiles on the wide layout (UI-30).
  Widget _addProfileButton({double scale = 1}) {
    // Adding a profile is managing the server's profiles: only with "all"
    // (and always on the mandatory first-launch pick).
    final management = ProfileManagement.of(context.read<ActiveProfileProvider>().activeId);
    final mayAdd = widget.requireSelection || (!widget.switchOnly && management == ProfileManagement.all);
    if (!mayAdd) return const SizedBox.shrink();
    return FocusableWrapper(
      disableScale: true,
      borderRadius: 100,
      useBackgroundFocus: true,
      descendantsAreFocusable: false,
      onSelect: _switching ? null : _addLocalProfile,
      child: OutlinedButton.icon(
        style: scale == 1 ? null : _scaledButtonStyle(scale),
        onPressed: _switching ? null : _addLocalProfile,
        icon: const AppIcon(Symbols.person_add_rounded, fill: 1),
        label: Text(t.profiles.addScruncheeProfile),
      ),
    );
  }

  ButtonStyle _scaledButtonStyle(double scale) {
    final label = Theme.of(context).textTheme.labelLarge;
    return OutlinedButton.styleFrom(
      textStyle: label?.copyWith(fontSize: (label.fontSize ?? 14) * scale),
      iconSize: 18 * scale,
      padding: EdgeInsets.symmetric(horizontal: 24 * scale, vertical: 10 * scale),
    );
  }

  // Plex Home's own switcher is a horizontal row of avatar tiles on TV; this
  // Plex Home's own switcher is a horizontal row of avatar tiles; matches
  // that everywhere now (BACKLOG-C13) rather than only on TV — the previous
  // desktop/mobile-only vertical Card list read as stuck in the top-left
  // corner of the screen (#29 follow-up, TV-only at the time). Returns the
  // bare row content (not sliver-wrapped) so build() can center it as a
  // block on screen instead of anchoring it to the top-left like the old
  // scrollable list did.
  static const double _baseTileAvatarSize = 162.0;

  /// UI-30: the tiles grow with the screen (a 1080-high screen is 1×, a
  /// 2160-high one 2×), so at 2K/4K the picker isn't a small strip in the
  /// middle. Never smaller than before.
  double get _tileScale => (MediaQuery.sizeOf(context).height / 1080).clamp(1.0, 2.0).toDouble();

  double get _tileAvatarSize => _baseTileAvatarSize * _tileScale;

  Widget _profileRow(ProfilesView view, String? activeId) {
    final profiles = view.profiles;

    return SizedBox(
      width: double.infinity,
      // +40 over the original TV-only budget to fit the restored chips
      // subtitle row below the name (BACKLOG-C13) without clipping.
      height: _tileAvatarSize + (24 + 64 + 40) * _tileScale,
      // Center, not ListView.builder: a ListView always claims the full
      // available width and left-aligns its (scrollable) content within
      // that, so with only a handful of profiles the tiles clustered at
      // the left edge instead of reading as a centered row (#29 follow-
      // up). SingleChildScrollView sizes itself to its Row child (via
      // mainAxisSize.min) instead of the viewport, so Center actually has
      // something narrower than the screen to center when the tiles don't
      // fill it — and it still scrolls normally once there are enough
      // profiles to overflow the available width.
      child: Center(
        child: HorizontalScrollWithArrows(
          controller: _profileRowScrollController,
          builder: (scrollController) => SingleChildScrollView(
            controller: scrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              mainAxisSize: .min,
              // UI-30: every tile starts at the top, so one with "No connections" lines up.
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = 0; index < profiles.length; index++)
                  Padding(
                    // Keyed by profile: the list can arrive in a new order after the first load, and
                    // an unkeyed row would keep each tile's focus state with its position.
                    key: ValueKey(profiles[index].id),
                    padding: EdgeInsets.symmetric(horizontal: 12 * _tileScale),
                    child: SizedBox(
                      width: _tileAvatarSize + 32 * _tileScale,
                      child: _buildProfileTile(profiles, view, activeId, index),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Compact list counterpart to [_profileRow] for phones, redesigned
  /// 2026-09-04 after real-device feedback — the first version just
  /// stacked the same big TV-style circles vertically, which read as out
  /// of place next to the rest of the app's compact mobile UI (including
  /// the small-avatar-row account-switcher popup the user compared it
  /// against directly). This uses [_MobileProfileTile] instead — a proper
  /// small-avatar list row, easily tappable, many fit on screen without
  /// each one costing a huge slice of vertical space. Natural height, no
  /// fixed-size wrapper — the caller's own scaffold/sheet handles overflow.
  Widget _profileColumn(ProfilesView view, String? activeId) {
    final profiles = view.profiles;
    return Column(
      mainAxisSize: .min,
      children: [
        for (var index = 0; index < profiles.length; index++)
          KeyedSubtree(
            key: ValueKey(profiles[index].id),
            child: _buildProfileTile(profiles, view, activeId, index, compact: true),
          ),
      ],
    );
  }

  Widget _buildProfileTile(
    List<Profile> profiles,
    ProfilesView view,
    String? activeId,
    int index, {
    bool compact = false,
  }) {
    final profile = profiles[index];
    final isActive = profile.id == activeId;
    // BACKLOG-AA5 (2026-10-09, real Android TV report): this used to be
    // purely positional (`index == 0`), completely independent of which
    // tile's `isActive` border actually renders — on the in-session
    // profile-switch screen (not the launch/requireSelection flow, where
    // the border is suppressed entirely, see `effectiveIsActive` below),
    // that meant real D-pad focus and the "this is your current profile"
    // highlight could land on two different tiles whenever the active
    // profile wasn't first in the list. The user's own definition of
    // "focus" for this session: the visual highlight and the real
    // click/select target must always be the same element at the same
    // time. Autofocus now follows the active profile when one exists in
    // this list; falls back to the first tile otherwise (fresh install,
    // no active profile yet, or on the launch screen where there's
    // nothing "current" to land on anyway).
    //
    // Feature 75 round 4 (user, 2026-11-05): the remote now always starts on the first tile, at
    // launch and on Switch profile, and the row shows it, the same as every other row in the app.
    // This replaces AA5's "start on the current profile"; the current profile keeps its own
    // highlight, which is a different look from the focus ring.
    final isFirstSelectable = index == 0;
    final profileFocusNode = _profileFocusNode(profile);
    final menuFocusNode = _profileMenuFocusNode(profile);
    final menuKey = _profileMenuKey(profile);
    final management = ProfileManagement.of(activeId);
    final actionsEnabled =
        !widget.requireSelection && !_switching && !widget.switchOnly && management.mayManage(profile, activeId);
    final onManage = actionsEnabled ? () => _manageProfile(profile) : null;
    final onDelete = profile.isLocal && actionsEnabled ? () => _deleteProfile(profile) : null;
    final onSignOut = profile.isPlexHome && profile.parentConnectionId != null && actionsEnabled
        ? () => _signOutPlexAccount(profile)
        : null;
    final hasMenu = onManage != null || onDelete != null || onSignOut != null;

    // First build: focus the first tile. Later builds: if the first tile changed (re-sorted) and the
    // remote hasn't been moved to another tile yet, follow the new first tile.
    final autoFocusedNode = _autoFocusedProfileId == null ? null : _profileFocusNodes[_autoFocusedProfileId];
    final userMoved = [
      ..._profileFocusNodes.values,
      ..._profileMenuFocusNodes.values,
    ].any((node) => node != autoFocusedNode && node.hasPrimaryFocus);
    if (isFirstSelectable && _autoFocusedProfileId != profile.id && !userMoved) {
      _autoFocusedProfileId = profile.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        profileFocusNode.requestFocus();
        if (_profileRowScrollController.hasClients) _profileRowScrollController.jumpTo(0);
      });
    }

    final effectiveIsActive = isActive && !widget.requireSelection;
    final effectiveOnSelect = _switching || effectiveIsActive ? null : () => _switchTo(profile);
    // Restores the connection-status info the old list-row layout showed
    // (e.g. "No connections", server name) that the big-circle tile
    // previously had no slot for — BACKLOG-C13's real blocker before
    // desktop/mobile could switch to it without losing information.
    final chips = _chipsFor(profile, view);
    final onOpenMenu = hasMenu ? () => _openProfileMenu(profile) : null;
    void onMenuNavigateBack() => profileFocusNode.requestFocus();
    final onNavigateToPreviousProfile = index > 0 ? () => _profileFocusNode(profiles[index - 1]).requestFocus() : null;
    final onNavigateToNextProfile = index < profiles.length - 1
        ? () => _profileFocusNode(profiles[index + 1]).requestFocus()
        : null;

    if (compact) {
      return _MobileProfileTile(
        profile: profile,
        isActive: effectiveIsActive,
        chips: chips,
        focusNode: profileFocusNode,
        autofocus: isFirstSelectable,
        onSelect: effectiveOnSelect,
        hasMenu: hasMenu,
        menuFocusNode: menuFocusNode,
        menuKey: menuKey,
        onManage: onManage,
        onDelete: onDelete,
        onSignOut: onSignOut,
        onOpenMenu: onOpenMenu,
        onMenuNavigateLeft: onMenuNavigateBack,
        // Up/Down between rows, matching the vertical arrangement — unlike
        // the horizontal row's Left/Right (#29 follow-up).
        onNavigateUp: onNavigateToPreviousProfile,
        onNavigateDown: onNavigateToNextProfile,
      );
    }

    return _ProfileTile(
      profile: profile,
      isActive: effectiveIsActive,
      avatarSize: _tileAvatarSize,
      scale: _tileScale,
      chips: chips,
      focusNode: profileFocusNode,
      autofocus: isFirstSelectable,
      onSelect: effectiveOnSelect,
      hasMenu: hasMenu,
      menuFocusNode: menuFocusNode,
      menuKey: menuKey,
      onManage: onManage,
      onDelete: onDelete,
      onSignOut: onSignOut,
      onOpenMenu: onOpenMenu,
      onMenuNavigateLeft: onMenuNavigateBack,
      // RIGHT previously reached this tile's own menu button first —
      // reaching the NEXT profile needed a second press, since the
      // menu button itself had no further RIGHT wired either. Menu
      // access already works via long-press, so RIGHT/LEFT now move
      // straight between avatars like every other horizontal row in
      // the app; DOWN still reaches the menu for keyboard-only input
      // (#29 follow-up).
      onNavigateToPreviousProfile: onNavigateToPreviousProfile,
      onNavigateToNextProfile: onNavigateToNextProfile,
      onFocusChange: (hasFocus) {
        if (hasFocus) {
          scrollListToIndex(
            _profileRowScrollController,
            index,
            itemExtent: _tileAvatarSize + (32 + 24) * _tileScale,
            leadingPadding: 24,
          );
        }
      },
    );
  }

  Future<void> _manageProfile(Profile profile) async {
    // Reached from the profile picture's bottom sheet on a phone, the detail
    // screen opened behind the sheet and Manage looked like it did nothing
    // (user, 2026-10-24): close the sheet first, then push on the root navigator.
    final navigator = Navigator.of(context, rootNavigator: true);
    // Inside the session, push over the tabs on its own navigator, so the page can
    // reach Scrob for its Social link. A picker over the session stays on the root.
    final overSession = widget.showChrome && identical(Navigator.of(context), navigator);
    final target = overSession ? navigator : profileNavigationRegistry.navigator ?? navigator;
    if (!widget.showChrome) {
      final sheet = OverlaySheetController.maybeOf(context);
      if (sheet != null) {
        sheet.close();
      } else {
        navigator.pop();
      }
    }
    await target.push(MaterialPageRoute(builder: (_) => ProfileDetailScreen(profile: profile)));
  }

  /// Drop the parent Plex account [profile] hangs off — same effect as
  /// "Forget account" elsewhere in Plex apps. The shared teardown flow
  /// removes the account, its virtual Plex Home profiles, and their
  /// borrowed connections, then routes to auth when nothing selectable
  /// remains (#1423).
  Future<void> _signOutPlexAccount(Profile profile) async {
    final parentId = profile.parentConnectionId;
    if (parentId == null) return;
    await confirmAndSignOutPlexAccount(context, accountConnectionId: parentId);
  }

  Future<void> _deleteProfile(Profile profile) async {
    await confirmAndDeleteProfile(
      context,
      profile: profile,
      title: t.profiles.deleteThisProfileTitle,
      message: t.profiles.deleteThisProfileMessage(displayName: profile.displayName),
      confirmText: t.profiles.signOut,
    );
  }

  List<_ChipData> _chipsFor(Profile profile, ProfilesView view) {
    final chips = <_ChipData>[];
    // Plex Home profiles implicitly own their parent Plex connection (no
    // join-table row), so prepend it before any borrowed connections.
    if (profile.isPlexHome) {
      final parentId = profile.parentConnectionId;
      if (parentId != null) {
        final conn = view.connectionsById[parentId];
        if (conn != null) chips.add(_ChipData(backend: conn.backend, label: conn.displayLabel));
      }
    }
    final pcs = visibleProfileConnections(
      profile,
      view.connectionsByProfile[profile.id] ?? const <ProfileConnection>[],
    );
    for (final pc in pcs) {
      final conn = view.connectionsById[pc.connectionId];
      if (conn != null) chips.add(_ChipData(backend: conn.backend, label: conn.displayLabel));
    }
    return chips;
  }

  Future<void> _addLocalProfile() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const AddLocalProfileScreen()));
  }

  Future<void> _switchTo(Profile profile) async {
    if (_switching) return;
    setState(() => _switching = true);
    try {
      final route = ModalRoute.of(context);
      final navigator = Navigator.of(context, rootNavigator: true);
      final switched = await switchProfileFromUi(context, profile);
      if (!mounted || !switched) return;
      if (widget.requireSelection) {
        setState(() => _allowPop = true);
      }
      // Pop only when this screen is still the top route. A blind
      // `navigator.pop(true)` after the unbounded switch-await pops
      // whatever is topmost — it can dismiss a confirmation dialog WITH
      // `true` (auto-confirming a delete) or close the wrong screen.
      if (route != null && route.isCurrent) {
        navigator.pop(true);
      }
    } finally {
      setStateIfMounted(() => _switching = false);
    }
  }
}

class _ProfileTile extends StatelessWidget {
  final Profile profile;
  final bool isActive;
  final double avatarSize;

  /// How much bigger than a 1080-high screen's tile this one is (UI-30).
  final double scale;
  final List<_ChipData> chips;
  final FocusNode focusNode;
  final bool autofocus;
  final VoidCallback? onSelect;
  final bool hasMenu;
  final FocusNode menuFocusNode;
  final GlobalKey<AppMenuButtonState<_TileAction>> menuKey;
  final VoidCallback? onManage;
  final VoidCallback? onDelete;
  final VoidCallback? onSignOut;
  final VoidCallback? onOpenMenu;
  final VoidCallback onMenuNavigateLeft;
  final VoidCallback? onNavigateToPreviousProfile;
  final VoidCallback? onNavigateToNextProfile;
  final ValueChanged<bool>? onFocusChange;

  const _ProfileTile({
    required this.profile,
    required this.isActive,
    required this.avatarSize,
    this.scale = 1.0,
    required this.chips,
    required this.focusNode,
    required this.autofocus,
    required this.onSelect,
    required this.hasMenu,
    required this.menuFocusNode,
    required this.menuKey,
    this.onManage,
    this.onDelete,
    this.onSignOut,
    this.onOpenMenu,
    required this.onMenuNavigateLeft,
    this.onNavigateToPreviousProfile,
    this.onNavigateToNextProfile,
    this.onFocusChange,
  });

  void _handleAction(_TileAction action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (action) {
        case _TileAction.manage:
          onManage?.call();
          break;
        case _TileAction.delete:
          onDelete?.call();
          break;
        case _TileAction.signOut:
          onSignOut?.call();
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: .min,
      children: [
        SizedBox(
          width: avatarSize + 16 * scale,
          height: avatarSize + 16 * scale,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Center(
                child: _MouseHoverGlow(
                  borderRadius: 999,
                  child: FocusableWrapper(
                    focusNode: focusNode,
                    autofocus: autofocus,
                    borderRadius: 999,
                    // Was disableScale + an inside-aligned border sitting flush
                    // against the avatar photo's own edge — easy to lose against
                    // a busy/colourful avatar. The scale pop plus an outer glow
                    // (rendered outside the circle, not competing with the
                    // photo) makes the focused tile unambiguous (#29 follow-up).
                    useFocusGlow: true,
                    isCard: true,
                    enableLongPress: hasMenu,
                    onLongPress: onOpenMenu,
                    onSelect: onSelect,
                    onNavigateLeft: onNavigateToPreviousProfile,
                    onNavigateRight: onNavigateToNextProfile,
                    onNavigateDown: hasMenu ? () => menuFocusNode.requestFocus() : null,
                    onFocusChange: onFocusChange,
                    child: InkWell(
                      onTap: onSelect,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: avatarSize,
                        height: avatarSize,
                        padding: isActive ? const EdgeInsets.all(4) : EdgeInsets.zero,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: isActive ? Border.all(color: theme.colorScheme.primary, width: 3) : null,
                        ),
                        child: ProfileAvatar(profile: profile, size: isActive ? avatarSize - 8 : avatarSize),
                      ),
                    ),
                  ),
                ),
              ),
              if (hasMenu)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _ProfileActionsButton(
                    menuKey: menuKey,
                    focusNode: menuFocusNode,
                    onNavigateLeft: onMenuNavigateLeft,
                    onSelected: _handleAction,
                    actions: [
                      if (onManage != null) _TileAction.manage,
                      if (onDelete != null) _TileAction.delete,
                      if (onSignOut != null) _TileAction.signOut,
                    ],
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: 10 * scale),
        Text(
          profile.displayName,
          // 1.5x, matching the avatar size bump above (#29 follow-up), and the screen's scale (UI-30).
          style: theme.textTheme.titleSmall?.copyWith(
            fontSize: (theme.textTheme.titleSmall?.fontSize ?? 14) * 1.5 * scale,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
          ),
          overflow: .ellipsis,
          maxLines: 1,
          textAlign: .center,
        ),
        SizedBox(height: 4 * scale),
        // Restored from the old list-row tile (BACKLOG-C13) — this row's
        // own SizedBox height in _profileRow already budgets extra space
        // for it.
        _ConnectionChips(chips: chips, scale: scale),
      ],
    );
  }
}

/// Compact list-row tile for phones (#29 follow-up, 2026-09-04) — small
/// avatar + name + chips in a single tappable row, matching the app's own
/// account-switcher popup's visual language (small avatar rows) instead of
/// [_ProfileTile]'s large centered TV-style circle. See [_profileColumn].
class _MobileProfileTile extends StatelessWidget {
  final Profile profile;
  final bool isActive;
  final List<_ChipData> chips;
  final FocusNode focusNode;
  final bool autofocus;
  final VoidCallback? onSelect;
  final bool hasMenu;
  final FocusNode menuFocusNode;
  final GlobalKey<AppMenuButtonState<_TileAction>> menuKey;
  final VoidCallback? onManage;
  final VoidCallback? onDelete;
  final VoidCallback? onSignOut;
  final VoidCallback? onOpenMenu;
  final VoidCallback onMenuNavigateLeft;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;

  static const double _avatarSize = 48.0;

  const _MobileProfileTile({
    required this.profile,
    required this.isActive,
    required this.chips,
    required this.focusNode,
    required this.autofocus,
    required this.onSelect,
    required this.hasMenu,
    required this.menuFocusNode,
    required this.menuKey,
    this.onManage,
    this.onDelete,
    this.onSignOut,
    this.onOpenMenu,
    required this.onMenuNavigateLeft,
    this.onNavigateUp,
    this.onNavigateDown,
  });

  void _handleAction(_TileAction action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (action) {
        case _TileAction.manage:
          onManage?.call();
          break;
        case _TileAction.delete:
          onDelete?.call();
          break;
        case _TileAction.signOut:
          onSignOut?.call();
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _MouseHoverGlow(
      borderRadius: 14,
      child: FocusableWrapper(
        focusNode: focusNode,
        autofocus: autofocus,
        disableScale: true,
        borderRadius: 14,
        useFocusGlow: true,
        enableLongPress: hasMenu,
        onLongPress: onOpenMenu,
        onSelect: onSelect,
        onNavigateUp: onNavigateUp,
        onNavigateDown: onNavigateDown,
        child: InkWell(
          onTap: onSelect,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: _avatarSize,
                  height: _avatarSize,
                  padding: isActive ? const EdgeInsets.all(2) : EdgeInsets.zero,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: isActive ? Border.all(color: theme.colorScheme.primary, width: 2) : null,
                  ),
                  child: ProfileAvatar(profile: profile, size: isActive ? _avatarSize - 4 : _avatarSize),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    mainAxisSize: .min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(profile.displayName, style: theme.textTheme.titleMedium, overflow: .ellipsis),
                          ),
                          if (isActive) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                t.profiles.active,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      _ConnectionChips(chips: chips),
                    ],
                  ),
                ),
                if (hasMenu)
                  _ProfileActionsButton(
                    menuKey: menuKey,
                    focusNode: menuFocusNode,
                    onNavigateLeft: onMenuNavigateLeft,
                    onSelected: _handleAction,
                    actions: [
                      if (onManage != null) _TileAction.manage,
                      if (onDelete != null) _TileAction.delete,
                      if (onSignOut != null) _TileAction.signOut,
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileActionsButton extends StatelessWidget {
  final GlobalKey<AppMenuButtonState<_TileAction>> menuKey;
  final FocusNode focusNode;
  final VoidCallback onNavigateLeft;
  final ValueChanged<_TileAction> onSelected;
  final List<_TileAction> actions;

  const _ProfileActionsButton({
    required this.menuKey,
    required this.focusNode,
    required this.onNavigateLeft,
    required this.onSelected,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return FocusablePopupMenuButton<_TileAction>(
      menuKey: menuKey,
      focusNode: focusNode,
      semanticLabel: t.profiles.manage,
      onNavigateLeft: onNavigateLeft,
      icon: const AppIcon(Symbols.more_vert_rounded, fill: 1),
      tooltip: t.profiles.manage,
      onSelected: onSelected,
      itemBuilder: (_) => [for (final action in actions) AppMenuItem(value: action, label: action.label)],
    );
  }
}

extension _TileActionLabel on _TileAction {
  String get label {
    return switch (this) {
      _TileAction.manage => t.profiles.manage,
      _TileAction.delete => t.profiles.delete,
      _TileAction.signOut => t.profiles.signOut,
    };
  }
}

enum _TileAction { manage, delete, signOut }

class _ConnectionChips extends StatelessWidget {
  final List<_ChipData> chips;
  final double scale;

  const _ConnectionChips({required this.chips, this.scale = 1.0});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall;
    final labelSize = (labelStyle?.fontSize ?? 11) * scale;
    Widget chip({required Widget leading, required String label, Color? color}) => Container(
      padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 3 * scale),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6 * scale),
      ),
      child: Row(
        mainAxisSize: .min,
        children: [
          leading,
          SizedBox(width: 4 * scale),
          Text(
            label,
            style: labelStyle?.copyWith(fontSize: labelSize, color: color),
          ),
        ],
      ),
    );
    if (chips.isEmpty) {
      // UI-30: was small dark-red text, hard to read from the sofa, and a few pixels shorter than a
      // chip, so these tiles sat lower. Now a chip like the others, in the muted text colour, with
      // an icon.
      final muted = theme.colorScheme.onSurfaceVariant;
      return chip(
        leading: AppIcon(Symbols.link_off_rounded, size: 12 * scale, color: muted),
        label: t.profiles.noConnections,
        color: muted,
      );
    }
    return Wrap(
      spacing: 6 * scale,
      runSpacing: 4 * scale,
      children: [
        for (final c in chips)
          chip(
            leading: BackendBadge(backend: c.backend, size: 12 * scale),
            label: c.label,
          ),
      ],
    );
  }
}

class _ChipData {
  final MediaBackend backend;
  final String label;
  const _ChipData({required this.backend, required this.label});
}

/// Mouse-only hover highlight for a profile tile (2026-09-05 follow-up:
/// "when selecting profile for the first time or switching, need to
/// support mouse hover highlight"). [FocusableWrapper]'s own glow only
/// renders in keyboard/D-pad mode (a deliberate perf tradeoff documented
/// there, since re-rasterizing a hover-reactive border for every card in a
/// media grid isn't free) — but a profile screen only ever shows a
/// handful of tiles, so that tradeoff doesn't apply here. Reuses
/// [FocusTheme]'s exact focus-border decoration for the same visual
/// language, just triggered by hover instead of focus.
class _MouseHoverGlow extends StatefulWidget {
  final double borderRadius;
  final Widget child;

  const _MouseHoverGlow({required this.borderRadius, required this.child});

  @override
  State<_MouseHoverGlow> createState() => _MouseHoverGlowState();
}

class _MouseHoverGlowState extends State<_MouseHoverGlow> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    if (!PlatformDetector.isDesktopOS()) return widget.child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
        decoration: FocusTheme.focusDecoration(context, isFocused: _isHovering, borderRadius: widget.borderRadius),
        child: widget.child,
      ),
    );
  }
}
