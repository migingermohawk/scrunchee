import 'dart:async';
import 'dart:convert';

import '../connection/connection.dart';
import '../connection/connection_registry.dart';
import '../models/jellyfin/jellyfin_public_user.dart';
import '../services/jellyfin_auth_service.dart';
import '../services/storage_service.dart';
import '../utils/app_logger.dart';

/// Live source of truth for "other users of an already-known Jellyfin
/// server" — mirrors [PlexHomeService] but keyed by `serverMachineId`
/// (stable across baseUrl/IP changes) instead of a single account-level
/// connection id. Jellyfin has no account-level connection the way Plex
/// does: every [JellyfinConnection] is already a specific authenticated
/// user of a specific server. Any one of that server's existing
/// connections supplies a working `baseUrl` to query — `/Users/Public`
/// itself is unauthenticated, so no token is needed.
///
/// Stale-while-revalidate, same shape as `PlexHomeService`: the cache
/// returns immediately on subscribe; background refreshes happen on
/// connection add and via the periodic ticker.
class JellyfinPublicUsersService {
  JellyfinPublicUsersService({
    required this._connections,
    StorageService? storage,
    Future<List<JellyfinPublicUser>> Function(String baseUrl)? publicUserFetcher,
    this._refreshInterval = const Duration(hours: 1),
  }) : _storage = storage,
       _fetchPublicUsers = publicUserFetcher ?? _defaultPublicUserFetcher;

  final ConnectionRegistry _connections;
  StorageService? _storage;
  final Future<List<JellyfinPublicUser>> Function(String baseUrl) _fetchPublicUsers;
  final Duration _refreshInterval;

  final Map<String, List<JellyfinPublicUser>> _byServer = {};
  final _controller = StreamController<Map<String, List<JellyfinPublicUser>>>.broadcast();
  StreamSubscription<List<Connection>>? _connSub;
  Timer? _refreshTimer;
  Future<void>? _startFuture;
  bool _started = false;

  /// Snapshot of the current cache (immutable view).
  Map<String, List<JellyfinPublicUser>> get current => Map.unmodifiable(_byServer);

  /// Emits the current snapshot immediately on subscribe, then forwards
  /// every change. See `PlexHomeService.stream` for why the seed emission
  /// matters — late subscribers otherwise sit on `ConnectionState.waiting`
  /// forever.
  Stream<Map<String, List<JellyfinPublicUser>>> get stream {
    late StreamController<Map<String, List<JellyfinPublicUser>>> ctrl;
    StreamSubscription<Map<String, List<JellyfinPublicUser>>>? sub;
    ctrl = StreamController<Map<String, List<JellyfinPublicUser>>>(
      onListen: () {
        ctrl.add(Map.unmodifiable(_byServer));
        sub = _controller.stream.listen(ctrl.add, onError: ctrl.addError, onDone: ctrl.close);
      },
      onPause: () => sub?.pause(),
      onResume: () => sub?.resume(),
      onCancel: () => sub?.cancel(),
    );
    return ctrl.stream;
  }

  Future<void> start() {
    if (_started) return Future.value();
    final pending = _startFuture;
    if (pending != null) return pending;

    final future = _start().catchError((Object error, StackTrace stackTrace) {
      _startFuture = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
    _startFuture = future;
    return future;
  }

  Future<void> _start() async {
    _storage ??= await StorageService.getInstance();

    final initial = await _connections.list();
    for (final entry in _representativeServers(initial).entries) {
      final cached = _readCache(entry.key);
      if (cached != null) _byServer[entry.key] = cached;
    }
    _emit();

    _connSub = _connections.watchConnections().listen(_onChange);
    _refreshTimer = Timer.periodic(_refreshInterval, (_) => unawaited(_refreshAll()));

    _started = true;
    unawaited(_refreshAll());
  }

  /// One representative connection per `serverMachineId` — enough to read a
  /// current `baseUrl` from. Which already-authenticated user's connection
  /// object supplies the URL doesn't matter; `/Users/Public` is the same
  /// response for anyone asking.
  Map<String, JellyfinConnection> _representativeServers(List<Connection> conns) {
    final out = <String, JellyfinConnection>{};
    for (final c in conns) {
      if (c is JellyfinConnection) out.putIfAbsent(c.serverMachineId, () => c);
    }
    return out;
  }

  Future<void> _onChange(List<Connection> current) async {
    final storage = _storage;
    if (storage == null) return;
    final servers = _representativeServers(current);
    final currentIds = servers.keys.toSet();

    // Snapshot before any await, same race-avoidance reasoning as
    // PlexHomeService._onChange.
    final trackedBefore = _byServer.keys.toSet();
    final removed = trackedBefore.difference(currentIds);
    final toFetch = servers.entries.where((e) => !trackedBefore.contains(e.key)).toList();

    var changed = false;
    for (final id in removed) {
      _byServer.remove(id);
      await storage.clearJellyfinPublicUsersCache(id);
      changed = true;
    }
    if (changed) _emit();

    for (final entry in toFetch) {
      unawaited(_fetchAndCache(entry.key, entry.value.baseUrl));
    }
  }

  Future<void> _refreshAll() async {
    final list = await _connections.list();
    for (final entry in _representativeServers(list).entries) {
      unawaited(_fetchAndCache(entry.key, entry.value.baseUrl));
    }
  }

  /// Force-refresh a single server. Useful right after an add-server /
  /// sign-in flow so the switcher doesn't wait for the hourly ticker.
  Future<bool> refresh(String serverMachineId, String baseUrl) => _fetchAndCache(serverMachineId, baseUrl);

  Future<bool> _fetchAndCache(String serverMachineId, String baseUrl) async {
    final storage = _storage ?? await StorageService.getInstance();
    _storage = storage;
    try {
      final users = await _fetchPublicUsers(baseUrl);
      // The server's last connection may have been removed while the fetch
      // was in flight — caching now would resurrect virtual profiles as
      // ghosts until the next removal event.
      final stillKnown = _representativeServers(await _connections.list()).containsKey(serverMachineId);
      if (!stillKnown) {
        appLogger.d('JellyfinPublicUsersService: dropping fetch result for removed server $serverMachineId');
        return false;
      }
      final encoded = users.map((u) => u.toJson()).toList();
      // Unchanged fetches (the hourly ticker, mostly) must not emit — every
      // emission fans out into a full profile-list recompute.
      if (_byServer.containsKey(serverMachineId) &&
          storage.getJellyfinPublicUsersCacheJson(serverMachineId) == jsonEncode(encoded)) {
        return true;
      }
      _byServer[serverMachineId] = users;
      await storage.saveJellyfinPublicUsersCache(serverMachineId, encoded);
      _emit();
      appLogger.d('JellyfinPublicUsersService: cached ${users.length} public users for $serverMachineId');
      return true;
    } catch (e, st) {
      appLogger.w('JellyfinPublicUsersService: refresh failed for $serverMachineId', error: e, stackTrace: st);
      return false;
    }
  }

  List<JellyfinPublicUser>? _readCache(String serverMachineId) {
    final storage = _storage;
    if (storage == null) return null;
    final raw = storage.getJellyfinPublicUsersCacheJson(serverMachineId);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        appLogger.w('JellyfinPublicUsersService: cache for $serverMachineId is not a list — ignoring');
        return null;
      }
      return decoded.whereType<Map<String, dynamic>>().map(JellyfinPublicUser.fromJson).toList();
    } catch (e, st) {
      appLogger.w('JellyfinPublicUsersService: failed to read cache for $serverMachineId', error: e, stackTrace: st);
      return null;
    }
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(Map.unmodifiable(_byServer));
  }

  /// Wipe the cache (memory + disk). Used on sign-out.
  Future<void> clearAll() async {
    _byServer.clear();
    final storage = _storage ?? await StorageService.getInstance();
    await storage.clearAllJellyfinPublicUsersCache();
    _emit();
  }

  Future<void> dispose() async {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    await _connSub?.cancel();
    _connSub = null;
    _startFuture = null;
    if (!_controller.isClosed) await _controller.close();
    _started = false;
  }
}

Future<List<JellyfinPublicUser>> _defaultPublicUserFetcher(String baseUrl) async {
  final auth = await buildDefaultJellyfinAuthService();
  return auth.fetchPublicUsers(baseUrl);
}
