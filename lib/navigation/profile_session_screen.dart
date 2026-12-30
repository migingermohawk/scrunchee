import 'dart:async';

import '../services/trackers/tracker_settings.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../connection/connection_registry.dart';
import '../connection/request_service_registry.dart';
import '../focus/key_event_utils.dart';
import '../media/ids.dart';
import '../media/media_server_client.dart';
import '../profiles/active_profile_provider.dart';
import '../profiles/plex_home_service.dart';
import '../profiles/profile_connection_registry.dart';
import '../profiles/profile_request_service_registry.dart';
import '../providers/companion_remote_provider.dart';
import '../providers/discover_provider.dart';
import '../providers/discover_watched_cache.dart';
import '../providers/fix_version_tracker.dart';
import '../providers/hidden_libraries_provider.dart';
import '../providers/libraries_provider.dart';
import '../media/discover_media_item.dart';
import '../providers/multi_server_provider.dart';
import '../services/library_lookup.dart';
import '../providers/playback_state_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/seerr_provider.dart';
import '../providers/trakt_account_provider.dart';
import '../providers/comments_provider.dart';
import '../providers/scrob_pictures_provider.dart';
import '../providers/scrob_profile_provider.dart';
import '../providers/scrob_ratings_provider.dart';
import '../providers/scrob_recommendations_provider.dart';
import '../providers/trakt_comments_provider.dart';
import '../providers/trakt_friends_activity_provider.dart';
import '../providers/trakt_recommendations_provider.dart';
import '../providers/trackers_provider.dart';
import '../providers/watch_state_store.dart';
import '../screens/main_screen.dart';
import '../services/api_cache.dart';
import '../services/seasonal/seasonal_content_provider.dart';
import '../services/storage_service.dart';
import '../utils/app_logger.dart';
import 'profile_navigation_scope.dart';

/// Root route for an active profile session.
///
/// The root app navigator owns setup/auth/profile-picking. This route owns the
/// profile-scoped provider tree and a nested navigator for all content routes.
/// Changing the active profile changes the keyed boundary below, disposing the
/// old nested navigator, MainScreen, tab state, and profile-scoped providers.
///
/// Keep profile-owned routes, dialogs, sheets, and virtual keyboards on the
/// nearest navigator from this subtree. Keep setup/auth/PIN/profile-picker flows
/// on the root navigator so they survive this subtree being replaced.
class ProfileSessionScreen extends StatefulWidget {
  const ProfileSessionScreen({super.key, this.isOfflineMode = false, this.initialPromptHandled = false})
    : profileShellBuilder = null;

  @visibleForTesting
  const ProfileSessionScreen.forTesting({
    super.key,
    this.isOfflineMode = false,
    this.initialPromptHandled = false,
    required this.profileShellBuilder,
  });

  final bool isOfflineMode;
  final bool initialPromptHandled;
  final WidgetBuilder? profileShellBuilder;

  @override
  State<ProfileSessionScreen> createState() => _ProfileSessionScreenState();
}

class _ProfileSessionScreenState extends State<ProfileSessionScreen> {
  // Profile changes remount the inner session, but the root route survives.
  // Treat the initial launch/profile prompt as handled after the first session
  // frame so switching profiles from the root picker does not immediately open
  // another required-selection picker underneath it. Flipped via a post-frame
  // callback rather than during build to avoid mutating state mid-build.
  bool _hasBuiltSession = false;

  bool _seenFirstActiveId = false;
  String? _lastSessionActiveId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hasBuiltSession = true;
    });
  }

  /// The keyed remount below recreates every session-scoped provider on a
  /// profile switch, but [ApiCache] is app-global and its Plex rows are
  /// keyed by server only — one home user's cached responses would serve
  /// the next user's session. Clear the volatile rows at the seam itself;
  /// doing it from inside MainScreen can't work, the remount unmounts it
  /// before any settle-await completes.
  void _onSessionProfileChanged(String? activeId) {
    if (!_seenFirstActiveId) {
      _seenFirstActiveId = true;
      _lastSessionActiveId = activeId;
      return;
    }
    if (_lastSessionActiveId == activeId) return;
    _lastSessionActiveId = activeId;
    final cache = ApiCache.maybeInstance;
    if (cache != null) unawaited(cache.clearVolatile());
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ActiveProfileProvider>(
      builder: (context, activeProfile, _) {
        final activeId = activeProfile.activeId;
        // Trackers are singletons that read their per-profile toggles live.
        TrackerSettings.activeProfileId = activeId;
        _onSessionProfileChanged(activeId);
        final initialPromptHandled = widget.initialPromptHandled || _hasBuiltSession;
        return KeyedSubtree(
          key: ValueKey<String?>('profile-session:$activeId'),
          child: MultiProvider(
            providers: [
              ChangeNotifierProxyProvider<MultiServerProvider, WatchStateStore>(
                create: (_) => WatchStateStore(),
                update: (_, multiServer, previous) {
                  final provider = previous ?? WatchStateStore();
                  provider.setActiveProfileId(activeId);
                  provider.setActiveClientScopesByServer({
                    for (final serverId in multiServer.serverManager.serverIds)
                      serverId: multiServer.serverManager.getClient(ServerId(serverId))?.cacheServerId,
                  });
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) {
                  final provider = TraktAccountProvider();
                  unawaited(
                    provider.onActiveProfileChanged(activeId).catchError((Object e, StackTrace s) {
                      appLogger.w('Trakt profile hydrate failed', error: e, stackTrace: s);
                    }),
                  );
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) {
                  final provider = TrackersProvider();
                  unawaited(
                    provider.onActiveProfileChanged(activeId).catchError((Object e, StackTrace s) {
                      appLogger.w('Trackers profile hydrate failed', error: e, stackTrace: s);
                    }),
                  );
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) {
                  final provider = SeerrProvider(
                    registry: context.read<RequestServiceRegistry>(),
                    profileRegistry: context.read<ProfileRequestServiceRegistry>(),
                    connections: context.read<ConnectionRegistry>(),
                  );
                  final multiServer = context.read<MultiServerProvider>();
                  provider.libraryLookup = (item) =>
                      isInLibrary(multiServer, item.tmdbId, isShow: item.mediaType == DiscoverMediaKind.tv);
                  // UI-04: Discovery hides what the library already has (same index).
                  provider.libraryIndex = ({required isShow}) => libraryTmdbIds(multiServer, isShow: isShow);
                  unawaited(
                    provider.onActiveProfileChanged(activeId).catchError((Object e, StackTrace s) {
                      appLogger.w('Seerr profile hydrate failed', error: e, stackTrace: s);
                    }),
                  );
                  return provider;
                },
              ),
              // Feature 71: in-app notifications about the profile's own requests. After SeerrProvider.
              ChangeNotifierProxyProvider<SeerrProvider, NotificationsProvider>(
                create: (_) => NotificationsProvider(profileId: activeId),
                update: (_, seerr, previous) {
                  final provider = previous ?? NotificationsProvider(profileId: activeId);
                  provider.onDependenciesChanged(seerr);
                  return provider;
                },
              ),
              // BACKLOG-U1: depends on both siblings above, so must come
              // after them in this list — ChangeNotifierProxyProvider2
              // resolves its ancestor types via context.read at `create`
              // time, which requires them already registered higher up.
              ChangeNotifierProxyProvider2<TraktAccountProvider, SeerrProvider, TraktRecommendationsProvider>(
                create: (_) => TraktRecommendationsProvider(),
                update: (_, traktAccount, seerr, previous) {
                  final provider = previous ?? TraktRecommendationsProvider();
                  provider.onDependenciesChanged(traktAccount, seerr);
                  return provider;
                },
              ),
              // BACKLOG-U8: only depends on SeerrProvider — scrob's own
              // auth is a plain base URL/API key read from SettingsService,
              // no separate account-connection ChangeNotifier the way Trakt
              // has. Must still come after SeerrProvider in this list.
              ChangeNotifierProxyProvider<SeerrProvider, ScrobRecommendationsProvider>(
                create: (_) => ScrobRecommendationsProvider(profileId: activeId),
                update: (_, seerr, previous) {
                  final provider = previous ?? ScrobRecommendationsProvider(profileId: activeId);
                  provider.onDependenciesChanged(seerr);
                  return provider;
                },
              ),
              // Feature 48 / BACKLOG-AA31: Home's seasonal rows and Discover
              // Movies/TV's seasonal rails — Seerr for Discover titles, the
              // servers for library tags/collections. After SeerrProvider.
              ChangeNotifierProxyProvider2<SeerrProvider, MultiServerProvider, SeasonalContentProvider>(
                create: (_) => SeasonalContentProvider(profileId: activeId),
                update: (_, seerr, multiServer, previous) {
                  final provider = previous ?? SeasonalContentProvider(profileId: activeId);
                  provider.onDependenciesChanged(seerr, multiServer);
                  return provider;
                },
              ),
              // BACKLOG-U6: no dependency on any other provider at all —
              // scrob's auth is a plain SettingsService read, and unlike
              // ScrobRecommendationsProvider this doesn't need Seerr either:
              // it only ever renders a rating value + a name/avatar, no
              // poster/availability resolution required.
              ChangeNotifierProvider<ScrobRatingsProvider>(create: (_) => ScrobRatingsProvider(profileId: activeId)),
              // BACKLOG-X2: same no-other-provider-dependency shape as
              // ScrobRatingsProvider above, just cached per profile id
              // instead of per-title.
              ChangeNotifierProvider<ScrobProfileProvider>(create: (_) => ScrobProfileProvider(profileId: activeId)),
              // Jellyfin pictures in place of Scrob ones (plugin v1.66+): every Scrob person drawn
              // anywhere reads it, so it's here rather than lazily on Social.
              ChangeNotifierProvider<ScrobPicturesProvider>(
                create: (context) {
                  final scrobProfiles = context.read<ScrobProfileProvider>();
                  return ScrobPicturesProvider(
                    context.read<MultiServerProvider>(),
                    profileId: activeId,
                    ownScrobUserId: scrobProfiles.resolveOwnUserId,
                  );
                },
              ),
              // BACKLOG-U2: only depends on TraktAccountProvider (comments
              // attach to any detail screen, owned or not — no Seerr needed).
              ChangeNotifierProxyProvider<TraktAccountProvider, TraktCommentsProvider>(
                create: (_) => TraktCommentsProvider(),
                update: (_, traktAccount, previous) {
                  final provider = previous ?? TraktCommentsProvider();
                  provider.onDependenciesChanged(traktAccount);
                  return provider;
                },
              ),
              // BACKLOG-U5: merged Trakt/TMDB/scrob comments — depends on
              // TraktAccountProvider directly (for an anonymous vs.
              // connected Trakt read) and TraktCommentsProvider (reuses its
              // already-cached Trakt friend list rather than fetching it
              // again). Must come after both above in this list, same
              // ancestor-resolution reasoning as TraktRecommendationsProvider.
              ChangeNotifierProxyProvider2<TraktAccountProvider, TraktCommentsProvider, CommentsProvider>(
                create: (_) => CommentsProvider(profileId: activeId),
                update: (_, traktAccount, traktComments, previous) {
                  final provider = previous ?? CommentsProvider(profileId: activeId);
                  provider.onDependenciesChanged(traktAccount, traktComments);
                  return provider;
                },
              ),
              // BACKLOG-U3: only depends on TraktAccountProvider, same as
              // TraktCommentsProvider above.
              ChangeNotifierProxyProvider<TraktAccountProvider, TraktFriendsActivityProvider>(
                create: (_) => TraktFriendsActivityProvider(),
                update: (_, traktAccount, previous) {
                  final provider = previous ?? TraktFriendsActivityProvider();
                  provider.onDependenciesChanged(traktAccount);
                  return provider;
                },
              ),
              ChangeNotifierProvider(
                create: (context) =>
                    HiddenLibrariesProvider(storageService: context.read<StorageService>(), profileId: activeId),
                lazy: true,
              ),
              ChangeNotifierProvider(
                create: (context) {
                  final activeProfile = context.read<ActiveProfileProvider>();
                  return LibrariesProvider(
                    storageService: context.read<StorageService>(),
                    multiServer: context.read<MultiServerProvider>(),
                    isProfileBinding: () => activeProfile.isBinding,
                  );
                },
              ),
              ChangeNotifierProvider(
                create: (context) {
                  final activeProfile = context.read<ActiveProfileProvider>();
                  return DiscoverProvider(
                    context.read<MultiServerProvider>(),
                    context.read<HiddenLibrariesProvider>(),
                    context.read<LibrariesProvider>(),
                    isProfileBinding: () => activeProfile.isBinding,
                    profileId: activeId,
                    watchStateStore: context.read<WatchStateStore>(),
                  );
                },
              ),
              // BACKLOG-Y35 — shared across every Discovery row-building
              // screen so a title looked up by one row never needs
              // re-resolving by another.
              ChangeNotifierProvider(
                create: (context) {
                  final cache = DiscoverWatchedCache(context.read<MultiServerProvider>(), profileId: activeId);
                  // UI-16: a row is topped up counting what the rows hide.
                  context.read<SeerrProvider>().rowFilter = (items) => filterWatchedDiscoverItems(items, cache);
                  return cache;
                },
              ),
              // Feature 42 / BACKLOG-AA20: not lazy, so fixes from an earlier
              // session keep being checked.
              ChangeNotifierProvider(
                lazy: false,
                create: (context) => FixVersionTracker(context.read<MultiServerProvider>(), profileId: activeId),
              ),
              ChangeNotifierProvider(create: (context) => PlaybackStateProvider()),
              ChangeNotifierProvider(
                create: (context) {
                  final provider = CompanionRemoteProvider();
                  // Keep a running host's crypto identity live: a home user
                  // removed or a borrowed connection revoked mid-session must
                  // stop controlling the broadcast.
                  provider.bindProfileServices(
                    connections: context.read<ConnectionRegistry>(),
                    activeProfile: context.read<ActiveProfileProvider>(),
                    profileConnections: context.read<ProfileConnectionRegistry>(),
                    plexHome: context.read<PlexHomeService>(),
                  );
                  return provider;
                },
              ),
            ],
            child: _ProfileSessionNavigator(
              isOfflineMode: widget.isOfflineMode,
              initialPromptHandled: initialPromptHandled,
              profileShellBuilder: widget.profileShellBuilder,
            ),
          ),
        );
      },
    );
  }
}

class _ProfileSessionNavigator extends StatefulWidget {
  const _ProfileSessionNavigator({
    required this.isOfflineMode,
    required this.initialPromptHandled,
    required this.profileShellBuilder,
  });

  final bool isOfflineMode;
  final bool initialPromptHandled;
  final WidgetBuilder? profileShellBuilder;

  @override
  State<_ProfileSessionNavigator> createState() => _ProfileSessionNavigatorState();
}

class _ProfileSessionNavigatorState extends State<_ProfileSessionNavigator> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _mainScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  final _routeObserver = RouteObserver<PageRoute<dynamic>>();

  @override
  void initState() {
    super.initState();
    profileNavigationRegistry.attachNavigator(_navigatorKey);
    profileNavigationRegistry.attachMainScaffoldMessenger(_mainScaffoldMessengerKey);
  }

  @override
  void dispose() {
    profileNavigationRegistry.detachNavigator(_navigatorKey);
    profileNavigationRegistry.detachMainScaffoldMessenger(_mainScaffoldMessengerKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProfileNavigationScope(
      navigatorKey: _navigatorKey,
      routeObserver: _routeObserver,
      mainScaffoldMessengerKey: _mainScaffoldMessengerKey,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          unawaited(_navigatorKey.currentState?.maybePop());
        },
        child: Navigator(
          key: _navigatorKey,
          observers: [_routeObserver, BackKeySuppressorObserver()],
          onGenerateRoute: _onGenerateRoute,
        ),
      ),
    );
  }

  Route<dynamic> _onGenerateRoute(RouteSettings settings) {
    // This navigator's initial route is the profile shell. Content routes are
    // pushed imperatively from inside the shell, so named routes belong to the
    // root navigator unless this method is expanded intentionally.
    final routeName = settings.name;
    if (routeName != null && routeName != Navigator.defaultRouteName) {
      throw FlutterError('ProfileSessionNavigator does not handle named route "$routeName".');
    }

    return MaterialPageRoute<void>(
      settings: settings,
      builder: (context) =>
          widget.profileShellBuilder?.call(context) ??
          MainScreen(isOfflineMode: widget.isOfflineMode, initialPromptHandled: widget.initialPromptHandled),
    );
  }
}
