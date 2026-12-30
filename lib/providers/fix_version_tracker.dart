import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../i18n/strings.g.dart';
import '../media/ids.dart';
import '../services/jellyfin_client.dart';
import '../services/scrunch_sync_client.dart';
import '../services/settings_service.dart';
import '../utils/app_logger.dart';
import '../utils/snackbar_helper.dart';
import 'multi_server_provider.dart';

/// One "Fix this version" still waiting for its new file.
class PendingFixVersion {
  final String serverId;
  final String title;
  final FixVersionTicket ticket;
  final DateTime startedAt;

  const PendingFixVersion({required this.serverId, required this.title, required this.ticket, required this.startedAt});

  String encode() => jsonEncode({
    'ServerId': serverId,
    'Title': title,
    'Ticket': ticket.toJson(),
    'StartedAt': startedAt.toIso8601String(),
  });

  static PendingFixVersion? decode(String raw) {
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final ticket = FixVersionTicket.fromJson(json['Ticket']);
      final startedAt = DateTime.tryParse('${json['StartedAt']}');
      final serverId = json['ServerId'];
      if (ticket == null || startedAt == null || serverId is! String) return null;
      return PendingFixVersion(
        serverId: serverId,
        title: '${json['Title'] ?? ''}',
        ticket: ticket,
        startedAt: startedAt,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Feature 42 / BACKLOG-AA20: the profile's "Fix this version" requests
/// still waiting for a new file. Kept per profile (so they survive a
/// restart) and polled through the plugin every few minutes; once Jellyfin
/// has the new file a "better version is ready" snackbar shows and the
/// entry goes. Entries older than [giveUpAfter] are dropped quietly — the
/// arr keeps searching on its own schedule.
class FixVersionTracker extends ChangeNotifier {
  FixVersionTracker(
    this._multiServer, {
    required String? profileId,
    @visibleForTesting ScrunchSyncClient? Function(String serverId)? client,
    @visibleForTesting void Function(String message)? notify,
    @visibleForTesting DateTime Function()? now,
  }) : _profileId = profileId,
       _clientOverride = client,
       _notify = notify ?? showMainSnackBar,
       _now = now ?? DateTime.now {
    final profileId = _profileId;
    if (profileId != null) {
      _pending.addAll(
        SettingsService.instance
            .read(SettingsService.pendingFixVersionsForProfile(profileId))
            .map(PendingFixVersion.decode)
            .nonNulls,
      );
    }
    _schedule();
  }

  static const pollEvery = Duration(minutes: 3);
  static const giveUpAfter = Duration(hours: 48);

  final MultiServerProvider _multiServer;
  final String? _profileId;
  final ScrunchSyncClient? Function(String serverId)? _clientOverride;
  final void Function(String message) _notify;
  final DateTime Function() _now;
  final List<PendingFixVersion> _pending = [];
  Timer? _timer;
  bool _disposed = false;

  List<PendingFixVersion> get pending => List.unmodifiable(_pending);

  /// Starts watching a fix the plugin just accepted.
  Future<void> add({required String serverId, required String title, required FixVersionTicket ticket}) async {
    _pending.add(PendingFixVersion(serverId: serverId, title: title, ticket: ticket, startedAt: _now()));
    await _save();
    _schedule();
    notifyListeners();
  }

  /// Checks every pending fix once. Ready ones are announced and dropped;
  /// unreachable servers are left for the next round.
  Future<void> poll() async {
    var changed = false;
    for (final fix in _pending.toList()) {
      if (_now().difference(fix.startedAt) > giveUpAfter) {
        appLogger.i('FixVersionTracker: giving up on "${fix.title}" after ${giveUpAfter.inHours}h');
        _pending.remove(fix);
        changed = true;
        continue;
      }
      final client = _clientFor(fix.serverId);
      if (client == null) continue;
      final FixVersionState? state;
      try {
        state = await client.fixVersionStatus(fix.ticket);
      } finally {
        if (_clientOverride == null) client.dispose();
      }
      if (_disposed) return;
      if (state == FixVersionState.ready) {
        _pending.remove(fix);
        changed = true;
        _notify(t.fixVersion.ready(title: fix.title));
      }
    }
    if (changed) {
      await _save();
      _schedule();
      if (!_disposed) notifyListeners();
    }
  }

  ScrunchSyncClient? _clientFor(String serverId) {
    final override = _clientOverride;
    if (override != null) return override(serverId);
    final client = _multiServer.getClientForServer(ServerId(serverId));
    if (client is! JellyfinClient || !_multiServer.onlineServerIds.contains(serverId)) return null;
    final connection = client.connection;
    return ScrunchSyncClient(
      baseUrl: connection.baseUrl,
      accessToken: connection.accessToken,
      deviceId: connection.deviceId,
    );
  }

  void _schedule() {
    if (_pending.isEmpty) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(pollEvery, (_) => unawaited(poll()));
    }
  }

  Future<void> _save() async {
    final profileId = _profileId;
    if (profileId == null) return;
    await SettingsService.instance.write(SettingsService.pendingFixVersionsForProfile(profileId), [
      for (final fix in _pending) fix.encode(),
    ]);
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
