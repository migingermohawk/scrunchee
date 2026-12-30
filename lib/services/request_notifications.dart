import 'dart:convert';

import '../media/discover_media_item.dart';

/// What happened to a request that is worth telling the person about.
enum NotificationStage { approved, declined, partiallyAvailable, available }

/// One notification: one per request, updated in place as the request moves on
/// (approved, then partly available, then available).
class RequestNotification {
  final int requestId;
  final int tmdbId;
  final DiscoverMediaKind mediaType;
  final String title;
  final String? posterPath;
  final NotificationStage stage;

  /// When [stage] last changed.
  final DateTime updatedAt;

  /// When the person read it; null while it is in the inbox. A read one stays in the history
  /// for [RequestNotificationStore.historyDays] days after this.
  final DateTime? readAt;

  const RequestNotification({
    required this.requestId,
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    required this.posterPath,
    required this.stage,
    required this.updatedAt,
    this.readAt,
  });

  bool get isUnread => readAt == null;

  RequestNotification copyWith({
    NotificationStage? stage,
    DateTime? updatedAt,
    DateTime? readAt,
    bool unread = false,
  }) => RequestNotification(
    requestId: requestId,
    tmdbId: tmdbId,
    mediaType: mediaType,
    title: title,
    posterPath: posterPath,
    stage: stage ?? this.stage,
    updatedAt: updatedAt ?? this.updatedAt,
    readAt: unread ? null : (readAt ?? this.readAt),
  );

  Map<String, Object?> toJson() => {
    'id': requestId,
    'tmdb': tmdbId,
    'type': mediaType.id,
    'title': title,
    'poster': posterPath,
    'stage': stage.name,
    'at': updatedAt.millisecondsSinceEpoch,
    'read': readAt?.millisecondsSinceEpoch,
  };

  static RequestNotification? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final stage = NotificationStage.values.where((s) => s.name == raw['stage']).firstOrNull;
    final id = raw['id'];
    final at = raw['at'];
    if (stage == null || id is! int || at is! int) return null;
    final read = raw['read'];
    return RequestNotification(
      requestId: id,
      tmdbId: raw['tmdb'] is int ? raw['tmdb'] as int : 0,
      mediaType: DiscoverMediaKind.fromId((raw['type'] as String?) ?? 'movie'),
      title: (raw['title'] as String?) ?? '',
      posterPath: raw['poster'] as String?,
      stage: stage,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(at),
      readAt: read is int ? DateTime.fromMillisecondsSinceEpoch(read) : null,
    );
  }
}

/// The notifications of one profile, worked out by comparing each fresh list of the profile's own
/// Seerr requests with the last one seen. Pure data: no timers, no storage (see
/// `NotificationsProvider`), so it can be tested on its own.
class RequestNotificationStore {
  RequestNotificationStore({List<RequestNotification>? entries, Map<int, String>? lastStages, bool baselined = false})
    : _entries = {for (final e in entries ?? const <RequestNotification>[]) e.requestId: e},
      _lastStages = {...?lastStages},
      _baselined = baselined;

  /// How long a read notification stays in the history.
  static const historyDays = 30;

  final Map<int, RequestNotification> _entries;
  final Map<int, String> _lastStages;
  bool _baselined;

  /// Unread, newest first.
  List<RequestNotification> get inbox =>
      _entries.values.where((e) => e.isUnread).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  /// Read, newest read first.
  List<RequestNotification> get history =>
      _entries.values.where((e) => !e.isUnread).toList()..sort((a, b) => b.readAt!.compareTo(a.readAt!));

  int get unreadCount => _entries.values.where((e) => e.isUnread).length;

  RequestNotification? byRequest(int requestId) => _entries[requestId];

  /// The stage a request is at, as a name; `pending` and `unknown` produce no notification.
  static String _stageOf(SeerrRequest r) {
    if (r.approvalStatus == RequestApprovalStatus.declined) return NotificationStage.declined.name;
    return switch (r.status) {
      RequestStatus.available => NotificationStage.available.name,
      RequestStatus.partiallyAvailable => NotificationStage.partiallyAvailable.name,
      RequestStatus.approved || RequestStatus.processing => NotificationStage.approved.name,
      // Approved but Seerr has not moved the title on yet (still "pending" as a title).
      RequestStatus.pending when r.approvalStatus == RequestApprovalStatus.approved => NotificationStage.approved.name,
      // Seerr not tracking the title yet ("not requested") while the request is approved.
      RequestStatus.notRequested when r.approvalStatus == RequestApprovalStatus.approved =>
        NotificationStage.approved.name,
      // Anything else (waiting for approval, or a title Seerr marks deleted or blacklisted) is not
      // an event, the same as My Requests.
      _ => 'pending',
    };
  }

  /// Compare [requests] (the profile's own, freshly fetched) with the last list. Returns the
  /// notifications that were created or moved on. The first list ever seen only sets the
  /// starting point, so an install does not announce everything already requested.
  List<RequestNotification> sync(List<SeerrRequest> requests, DateTime now) {
    final changed = <RequestNotification>[];
    final seen = <int>{};
    for (final r in requests) {
      seen.add(r.id);
      final stage = _stageOf(r);
      final before = _lastStages[r.id];
      _lastStages[r.id] = stage;
      if (!_baselined || stage == before) continue;
      final event = NotificationStage.values.where((s) => s.name == stage).firstOrNull;
      if (event == null) {
        // It is no longer waiting for a download: an old "approved" notice would be wrong.
        if (_entries[r.id]?.stage == NotificationStage.approved) _entries.remove(r.id);
        continue;
      }
      final previous = _entries[r.id];
      final entry = RequestNotification(
        requestId: r.id,
        tmdbId: r.media.tmdbId,
        mediaType: r.media.mediaType,
        title: r.media.title.isNotEmpty ? r.media.title : (previous?.title ?? ''),
        posterPath: r.media.posterPath ?? previous?.posterPath,
        stage: event,
        updatedAt: now,
      );
      _entries[r.id] = entry;
      changed.add(entry);
    }
    // A request that is gone was cancelled: an "approved" notice for it no longer means anything.
    for (final id in _lastStages.keys.where((id) => !seen.contains(id)).toList()) {
      _lastStages.remove(id);
      if (_entries[id]?.stage == NotificationStage.approved) _entries.remove(id);
    }
    _baselined = true;
    return changed;
  }

  void markRead(int requestId, DateTime now) {
    final e = _entries[requestId];
    if (e != null && e.isUnread) _entries[requestId] = e.copyWith(readAt: now);
  }

  void markAllRead(DateTime now) {
    for (final id in _entries.keys.toList()) {
      markRead(id, now);
    }
  }

  /// Forget read notifications older than [historyDays].
  void purge(DateTime now) {
    final cutoff = now.subtract(const Duration(days: historyDays));
    _entries.removeWhere((_, e) => e.readAt != null && e.readAt!.isBefore(cutoff));
  }

  String toJsonString() => jsonEncode({
    'baselined': _baselined,
    'stages': {for (final e in _lastStages.entries) '${e.key}': e.value},
    'entries': [for (final e in _entries.values) e.toJson()],
  });

  factory RequestNotificationStore.fromJsonString(String raw) {
    if (raw.isEmpty) return RequestNotificationStore();
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return RequestNotificationStore();
      final stages = <int, String>{};
      final rawStages = data['stages'];
      if (rawStages is Map) {
        for (final e in rawStages.entries) {
          final id = int.tryParse('${e.key}');
          if (id != null && e.value is String) stages[id] = e.value as String;
        }
      }
      return RequestNotificationStore(
        entries: [for (final e in (data['entries'] as List? ?? const [])) ?RequestNotification.fromJson(e)],
        lastStages: stages,
        baselined: data['baselined'] == true,
      );
    } catch (_) {
      return RequestNotificationStore();
    }
  }
}
