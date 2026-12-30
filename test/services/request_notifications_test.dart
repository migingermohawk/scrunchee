import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/services/request_notifications.dart';
import 'package:scrunchee/services/seerr_client.dart';

SeerrRequest req(
  int id,
  RequestStatus status, {
  RequestApprovalStatus approval = RequestApprovalStatus.pending,
  String title = 'Film',
}) => SeerrRequest(
  id: id,
  media: DiscoverMediaItem(tmdbId: id * 10, title: title, mediaType: DiscoverMediaKind.movie, requestStatus: status),
  status: status,
  approvalStatus: approval,
  requestedAt: DateTime(2026, 10, 1),
);

void main() {
  final t0 = DateTime(2026, 11, 1, 12);

  test('the first list only sets the starting point', () {
    final s = RequestNotificationStore();
    expect(s.sync([req(1, RequestStatus.available), req(2, RequestStatus.pending)], t0), isEmpty);
    expect(s.inbox, isEmpty);
  });

  test('a request moving through the stages is one notification, updated in place and unread again', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending)], t0);
    expect(s.sync([req(1, RequestStatus.pending)], t0), isEmpty, reason: 'pending is no event');

    s.sync([req(1, RequestStatus.processing, approval: RequestApprovalStatus.approved)], t0);
    expect(s.inbox.single.stage, NotificationStage.approved);

    s.markRead(1, t0);
    expect(s.inbox, isEmpty);
    expect(s.history.single.stage, NotificationStage.approved);

    s.sync([req(1, RequestStatus.partiallyAvailable, approval: RequestApprovalStatus.approved)], t0);
    expect(s.inbox.single.stage, NotificationStage.partiallyAvailable, reason: 'back in the inbox');
    expect(s.history, isEmpty);

    s.sync([req(1, RequestStatus.available, approval: RequestApprovalStatus.approved)], t0);
    expect(s.inbox.single.stage, NotificationStage.available);
    expect(s.inbox, hasLength(1));
  });

  test('an approved notice goes away when the title is deleted or blacklisted in Seerr', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending)], t0);
    s.sync([req(1, RequestStatus.processing, approval: RequestApprovalStatus.approved)], t0);
    expect(s.inbox.single.stage, NotificationStage.approved);
    s.sync([req(1, RequestStatus.unknown, approval: RequestApprovalStatus.approved)], t0);
    expect(s.inbox, isEmpty);
    expect(s.history, isEmpty);
  });

  test('an approved request Seerr does not track yet still counts as approved', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending)], t0);
    s.sync([req(1, RequestStatus.notRequested, approval: RequestApprovalStatus.approved)], t0);
    expect(s.inbox.single.stage, NotificationStage.approved);
  });

  test('declined is an event, whatever the media status says', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending)], t0);
    s.sync([req(1, RequestStatus.pending, approval: RequestApprovalStatus.declined)], t0);
    expect(s.inbox.single.stage, NotificationStage.declined);
  });

  test('a cancelled request loses its "approved" notice but a finished one stays', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending), req(2, RequestStatus.pending)], t0);
    s.sync([
      req(1, RequestStatus.processing, approval: RequestApprovalStatus.approved),
      req(2, RequestStatus.available, approval: RequestApprovalStatus.approved),
    ], t0);
    expect(s.inbox, hasLength(2));
    s.sync([], t0);
    expect(s.inbox.single.requestId, 2);
  });

  test('mark all read, then the history is kept 30 days and purged after', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending), req(2, RequestStatus.pending)], t0);
    s.sync([
      req(1, RequestStatus.available, approval: RequestApprovalStatus.approved),
      req(2, RequestStatus.available, approval: RequestApprovalStatus.approved),
    ], t0);
    s.markAllRead(t0);
    expect(s.unreadCount, 0);
    expect(s.history, hasLength(2));
    s.purge(t0.add(const Duration(days: 29)));
    expect(s.history, hasLength(2));
    s.purge(t0.add(const Duration(days: 31)));
    expect(s.history, isEmpty);
  });

  test('survives being saved and loaded, and bad data gives an empty store', () {
    final s = RequestNotificationStore()..sync([req(1, RequestStatus.pending)], t0);
    s.sync([req(1, RequestStatus.available, approval: RequestApprovalStatus.approved, title: 'Dune')], t0);
    final back = RequestNotificationStore.fromJsonString(s.toJsonString());
    expect(back.inbox.single.title, 'Dune');
    expect(back.sync([req(1, RequestStatus.available, approval: RequestApprovalStatus.approved)], t0), isEmpty);
    expect(RequestNotificationStore.fromJsonString('not json').inbox, isEmpty);
    expect(RequestNotificationStore.fromJsonString('').inbox, isEmpty);
  });

  test('active means still waiting or downloading, not declined or in the library', () {
    expect(req(1, RequestStatus.pending).isActive, isTrue);
    expect(req(1, RequestStatus.processing, approval: RequestApprovalStatus.approved).isActive, isTrue);
    expect(req(1, RequestStatus.partiallyAvailable).isActive, isFalse);
    expect(req(1, RequestStatus.available).isActive, isFalse);
    expect(req(1, RequestStatus.pending, approval: RequestApprovalStatus.declined).isActive, isFalse);
    expect(req(1, RequestStatus.notRequested, approval: RequestApprovalStatus.approved).isActive, isTrue);
    expect(req(1, RequestStatus.notRequested).isActive, isTrue, reason: 'pending approval');
    expect(req(1, RequestStatus.unknown, approval: RequestApprovalStatus.approved).isActive, isFalse);
    expect(req(1, RequestStatus.notRequested).withStatus(RequestStatus.available).isActive, isFalse);
  });

  test('download progress adds up the entries and takes the latest finish time', () {
    final r = SeerrClient.parseDownloads([
      {'size': 100, 'sizeLeft': 50, 'estimatedCompletionTime': '2026-11-01T12:00:00Z'},
      {'size': 100, 'sizeLeft': 0, 'estimatedCompletionTime': '2026-11-01T13:00:00Z'},
    ]);
    expect(r.progress, closeTo(0.75, 0.001));
    expect(r.estimatedCompletion, DateTime.utc(2026, 11, 1, 13));
    expect(SeerrClient.parseDownloads(null).progress, isNull);
    expect(SeerrClient.parseDownloads([]).progress, isNull);
  });
}
