part of '../../discover_screen.dart';

/// The top bar: the profile menu, notifications, settings and the remote.
extension _DiscoverTopBar on _DiscoverScreenState {
  void _handleSwitchProfile(BuildContext context) {
    // Bottom sheet on phones (2026-09-04 follow-up to BACKLOG-C13, user
    // feedback against a real device) — a full-screen push read as
    // heavier than this optional, already-logged-in switch needs; desktop/
    // TV keep the full-screen picker, which suits those platforms better.
    if (PlatformDetector.isMobile(context)) {
      unawaited(
        OverlaySheetController.showAdaptive<void>(
          context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => const ProfileSwitchScreen(showChrome: false, switchOnly: true),
        ),
      );
      return;
    }
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(builder: (context) => const ProfileSwitchScreen(switchOnly: true)));
  }

  void _handleOpenSettings(BuildContext context) {
    final mainScope = MainScreenFocusScope.of(context, listen: false);
    if (mainScope != null) {
      mainScope.openSettings?.call();
      return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
  }

  void _openCompanionRemote(BuildContext context, {required bool isDesktop}) {
    if (isDesktop) {
      RemoteSessionDialog.show(context);
    } else {
      unawaited(pushFullScreen(context, MaterialPageRoute(builder: (context) => const MobileRemoteScreen())));
    }
  }

  /// Build the [FocusableAction] wrapping the user menu.
  /// Pulls live state from [ActiveProfileProvider]; the menu reuses
  /// [_userMenuItems] for the menu contents so d-pad and tap paths
  /// stay in sync.
  FocusableAction _buildUserMenuAction(BuildContext context) {
    final activeProvider = context.watch<ActiveProfileProvider>();
    final active = activeProvider.active;
    final profiles = activeProvider.profiles;

    return FocusableAction(
      onPressed: _switchingProfile ? null : () => _userMenuKey.currentState?.showButtonMenu(focusFirstItem: true),
      // The same accent circle as the bell and the other top-bar buttons, behind the full-size
      // picture (TV feedback, 2026-11-07: one shape and fill for the whole row).
      child: AppMenuButton<String>(
        key: _userMenuKey,
        enabled: !_switchingProfile,
        icon: active != null
            ? ProfileAvatar(profile: active, size: 32)
            : const AppIcon(Symbols.account_circle_rounded, fill: 1, size: 32, color: Colors.white),
        tooltip: t.profiles.sectionTitle,
        // Bottom sheet on mobile rather than a small anchored popup — this
        // menu mixes quick-switch profile avatars with the usual settings
        // actions, so it reads better full-width.
        onSelected: (value) => unawaited(_handleUserMenuAction(context, value)),
        entriesBuilder: (context) => _userMenuItems(context, activeProfile: active, profiles: profiles),
      ),
    );
  }

  /// Feature 71: a bell with the number of unread request notifications.
  FocusableAction _buildNotificationBell(BuildContext context, Color foregroundColor) {
    final unread = context.select<NotificationsProvider?, int>((p) => p?.unreadCount ?? 0);
    void open() => _handleOpenNotifications(context);
    return FocusableAction(
      onPressed: open,
      focusBorderRadius: 999,
      child: Stack(
        children: [
          IconButton(
            icon: AppIcon(Symbols.notifications_rounded, fill: unread > 0 ? 1 : 0, color: foregroundColor),
            onPressed: open,
            tooltip: t.seerr.notificationsTitle,
          ),
          if (unread > 0)
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.error, borderRadius: .circular(10)),
                child: Text(
                  unread > 9 ? '9+' : '$unread',
                  style: TextStyle(color: Theme.of(context).colorScheme.onError, fontSize: 11, fontWeight: .bold),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _handleOpenNotifications(BuildContext context) {
    // Not the root navigator: the screen needs the providers of the signed-in session, which sit
    // below it (pushed there it was a blank page).
    unawaited(Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())));
  }

  List<AppMenuEntry<String>> _userMenuItems(
    BuildContext context, {
    required Profile? activeProfile,
    required List<Profile> profiles,
  }) {
    // BACKLOG-AA88: Switch profile (everyone) lists the profiles to switch to;
    // My profile is the signed-in profile's own page (picture, PIN, servers,
    // sign out), unless the plugin says managing is not allowed.
    final canSwitch = profiles.where((p) => p.id != activeProfile?.id).isNotEmpty;
    final canManageOwn = activeProfile != null && ProfileManagement.of(activeProfile.id).mayManageOwn;
    final notificationsOn = context.read<NotificationsProvider?>()?.enabled ?? false;
    // The same sign out as My profile: only for a local profile the person may manage.
    final canSignOut = canManageOwn && activeProfile.isLocal;
    return [
      if (canSwitch)
        AppMenuItem<String>(value: 'switch_profile', icon: Symbols.swap_horiz_rounded, label: t.profiles.switchProfile),
      if (canManageOwn)
        AppMenuItem<String>(value: 'my_profile', icon: Symbols.person_rounded, label: t.profiles.myProfile),
      if (notificationsOn)
        AppMenuItem<String>(
          value: 'notifications',
          icon: Symbols.notifications_rounded,
          label: t.seerr.notificationsTitle,
        ),
      AppMenuItem<String>(value: 'settings', icon: Symbols.settings_rounded, label: t.common.settings),
      if (canSignOut)
        AppMenuItem<String>(value: 'sign_out', icon: Symbols.logout_rounded, label: t.profiles.deleteProfileButton),
    ];
  }

  Future<void> _handleUserMenuAction(BuildContext context, String value) async {
    if (_switchingProfile) return;
    if (value == 'switch_profile') {
      _handleSwitchProfile(context);
      return;
    }
    if (value == 'my_profile') {
      final active = context.read<ActiveProfileProvider>().active;
      if (active == null) return;
      unawaited(
        // The session's own navigator (over the tabs), so the page can reach Scrob for its Social link.
        (profileNavigationRegistry.navigator ?? Navigator.of(context, rootNavigator: true)).push(
          MaterialPageRoute(builder: (_) => ProfileDetailScreen(profile: active)),
        ),
      );
      return;
    }
    if (value == 'sign_out') {
      final active = context.read<ActiveProfileProvider>().active;
      if (active == null) return;
      await confirmAndDeleteProfile(
        context,
        profile: active,
        title: t.profiles.deleteProfileTitle,
        message: t.profiles.deleteProfileMessage(displayName: active.displayName),
        confirmText: t.profiles.signOut,
      );
      return;
    }
    if (value == 'notifications') {
      _handleOpenNotifications(context);
      return;
    }
    if (value == 'settings') {
      _handleOpenSettings(context);
      return;
    }
  }

  Widget _buildOverlaidAppBar() {
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final colorScheme = Theme.of(context).colorScheme;
    final overlayColor = colorScheme.brightness == Brightness.dark ? Colors.black : colorScheme.surface;
    final foregroundColor = colorScheme.onSurface;
    return RasterizedGradient(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          overlayColor.withValues(alpha: 0.7),
          overlayColor.withValues(alpha: 0.5),
          overlayColor.withValues(alpha: 0.3),
          Colors.transparent,
        ],
        stops: const [0.0, 0.3, 0.6, 1.0],
      ),
      child: Padding(
        // On TV the clock is the bar's last item (TvClock below) and brings its own space to the edge.
        padding: .only(top: statusBarHeight, left: 16, right: PlatformDetector.isTV() ? 0 : 16, bottom: 8),
        child: Padding(
          // 4 above a 48px button centres the buttons on a standard top bar's line (28), where the
          // library pills and the TV clock sit (Feature 75 round 4).
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              if (!PlatformDetector.isTV())
                Text(
                  t.common.home,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: foregroundColor, fontWeight: .bold),
                ),
              const Spacer(),
              Consumer<CompanionRemoteProvider>(
                builder: (context, companionRemote, _) {
                  final isDesktop = PlatformDetector.shouldActAsRemoteHost(context);
                  final notificationsOn = context.select<NotificationsProvider?, bool>((p) => p?.enabled ?? false);
                  final showCompanionRemote = SettingsService.instance.read(
                    CompanionRemoteVisibility.prefFor(_activeProfileId),
                  );

                  return FocusableActionBar(
                    key: _actionBarKey,
                    onNavigateLeft: _navigateToSidebar,
                    onNavigateDown: _focusContentFromAppBar,
                    actions: [
                      FocusableAction(
                        icon: Symbols.refresh_rounded,
                        iconColor: foregroundColor,
                        onPressed: _reloadHome,
                      ),
                      // Feature 71: the bell for request notifications (hidden when they are off).
                      if (notificationsOn) _buildNotificationBell(context, foregroundColor),
                      // Companion Remote (BACKLOG-AA61: hidden unless turned on)
                      if (showCompanionRemote)
                        FocusableAction(
                          onPressed: () => _openCompanionRemote(context, isDesktop: isDesktop),
                          // Focused, the icon is white on the accent fill like refresh and the bell;
                          // connected, it was accent on accent and vanished (TV feedback, 2026-11-07).
                          builder: (context, state) => AnimatedContainer(
                            duration: state.animationDuration,
                            decoration: BoxDecoration(
                              color: state.showFocus ? colorScheme.primary : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Stack(
                              children: [
                                IconButton(
                                  icon: AppIcon(
                                    Symbols.cast_rounded,
                                    fill: companionRemote.isConnected ? 1 : 0,
                                    color: state.showFocus
                                        ? colorScheme.onPrimary
                                        : companionRemote.isConnected
                                        ? colorScheme.primary
                                        : foregroundColor,
                                  ),
                                  onPressed: () => _openCompanionRemote(context, isDesktop: isDesktop),
                                  tooltip: t.companionRemote.title,
                                ),
                                if (companionRemote.isConnected)
                                  Positioned(
                                    top: 6,
                                    right: 6,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: Colors.green,
                                        shape: BoxShape.circle,
                                        border: Border.fromBorderSide(BorderSide(color: foregroundColor, width: 1)),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      // Server Tasks — Plex-only (`/activities` API has no
                      // Jellyfin equivalent), hide the button entirely on
                      // Jellyfin-only profiles so the chrome doesn't show
                      // a permanently empty popover.
                      if (PlatformDetector.isDesktop(context) &&
                          context.select<MultiServerProvider, bool>((p) => p.hasOnlinePlexServers))
                        FocusableAction(
                          onPressed: () => _serverActivitiesButtonKey.currentState?.togglePanel(),
                          child: ServerActivitiesButton(key: _serverActivitiesButtonKey),
                        ),
                      // User menu — profiles + sign out
                      _buildUserMenuAction(context),
                    ],
                  );
                },
              ),
              // TV: the clock is part of this row, so it moves with the buttons (Feature 75).
              const TvClock(),
            ],
          ),
        ),
      ),
    );
  }
}
