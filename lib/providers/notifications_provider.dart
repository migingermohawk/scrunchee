import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../media/discover_media_item.dart';
import '../mixins/disposable_change_notifier_mixin.dart';
import '../services/request_notifications.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import 'seerr_provider.dart';

/// Feature 71: in-app notifications about the profile's own Seerr requests.
///
/// Watches [SeerrProvider.myRequests], asks Seerr again when the app opens or comes back and every
/// [pollEvery] while it is open, and keeps the result in a [RequestNotificationStore] saved per
/// profile. Does nothing while the profile's notification setting is off.
class NotificationsProvider extends ChangeNotifier with DisposableChangeNotifierMixin, WidgetsBindingObserver {
  NotificationsProvider({
    required this.profileId,
    this.pollEvery = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _store = RequestNotificationStore.fromJsonString(_read());
    WidgetsBinding.instance.addObserver(this);
    final id = profileId;
    if (id != null) {
      try {
        _enabledNotifier = SettingsService.instance.listenable(SettingsService.requestNotificationsForProfile(id))
          ..addListener(_onEnabledChanged);
      } catch (_) {
        // Settings not available (a test).
      }
    }
  }

  ValueNotifier<bool>? _enabledNotifier;

  void _onEnabledChanged() {
    safeNotifyListeners();
    if (enabled) unawaited(poll());
  }

  final String? profileId;
  final Duration pollEvery;
  final DateTime Function() _now;

  late RequestNotificationStore _store;
  SeerrProvider? _seerr;
  Timer? _timer;
  List<SeerrRequest>? _lastSeen;

  String _read() {
    final profileId = this.profileId;
    if (profileId == null) return '';
    try {
      return SettingsService.instance.read(SettingsService.requestNotificationDataForProfile(profileId));
    } catch (_) {
      return '';
    }
  }

  void _save() {
    final profileId = this.profileId;
    if (profileId == null) return;
    try {
      unawaited(
        SettingsService.instance.write(
          SettingsService.requestNotificationDataForProfile(profileId),
          _store.toJsonString(),
        ),
      );
    } catch (_) {
      // Settings not available (a test): the list simply is not kept.
    }
  }

  /// Whether the profile has notifications on (the plugin or the person decides).
  bool get enabled {
    final profileId = this.profileId;
    if (profileId == null) return false;
    try {
      return SettingsService.instance.read(SettingsService.requestNotificationsForProfile(profileId));
    } catch (_) {
      return true;
    }
  }

  List<RequestNotification> get inbox => enabled ? _store.inbox : const [];
  List<RequestNotification> get history => enabled ? _store.history : const [];
  int get unreadCount => enabled ? _store.unreadCount : 0;

  /// Live progress of the request behind a notification, if it is still downloading.
  SeerrRequest? liveRequest(int requestId) => _seerr?.myRequests.where((r) => r.id == requestId).firstOrNull;

  /// Called by the proxy provider whenever [SeerrProvider] changes.
  void onDependenciesChanged(SeerrProvider seerr) {
    if (!identical(_seerr, seerr)) {
      _seerr = seerr;
      _startTimer();
      unawaited(poll());
    }
    if (!identical(_lastSeen, seerr.myRequests)) {
      _lastSeen = seerr.myRequests;
      _process(seerr.myRequests);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(pollEvery, (_) => poll());
  }

  /// Ask Seerr for the profile's requests now.
  Future<void> poll() async {
    final seerr = _seerr;
    if (seerr == null || !enabled || !seerr.isConfigured) return;
    await seerr.pollRequests();
  }

  void _process(List<SeerrRequest> requests) {
    if (!enabled) return;
    // Before the first real list there is nothing to compare, and an empty list from a Seerr
    // that has not answered yet must not read as "everything was cancelled".
    if (_seerr?.isConfigured != true || (_seerr?.errorMessage != null)) return;
    final now = _now();
    final changed = _store.sync(requests, now);
    _store.purge(now);
    if (changed.isNotEmpty) appLogger.i('Notifications: ${changed.length} new or updated');
    _save();
    safeNotifyListeners();
  }

  void markRead(int requestId) {
    _store.markRead(requestId, _now());
    _save();
    safeNotifyListeners();
  }

  void markAllRead() {
    _store.markAllRead(_now());
    _save();
    safeNotifyListeners();
  }

  // Notifications show only inside the app, so checking while it is in the
  // background only spends battery and data: stop, and check at once on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_seerr != null) _startTimer();
        unawaited(poll());
      case AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached:
        _timer?.cancel();
        _timer = null;
      case AppLifecycleState.inactive:
        break;
    }
  }

  @visibleForTesting
  bool get debugIsPolling => _timer?.isActive ?? false;

  @override
  void dispose() {
    _timer?.cancel();
    _enabledNotifier?.removeListener(_onEnabledChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
