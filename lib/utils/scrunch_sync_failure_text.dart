import '../i18n/strings.g.dart';
import '../services/scrunch_sync_client.dart';

/// "Couldn't reach Scrunchee Sync (reason)" for a failed plugin call
/// (CON-02), so a sign-in, server or connection problem doesn't read like
/// "no plugin installed".
String scrunchSyncUnreachableText(ScrunchSyncFailure failure, {int? status}) {
  final s = t.settings;
  final reason = switch (failure) {
    ScrunchSyncFailure.signIn => s.scrunchSyncReasonSignIn,
    ScrunchSyncFailure.server => s.scrunchSyncReasonServer(status: status ?? 0),
    ScrunchSyncFailure.timeout => s.scrunchSyncReasonTimeout,
    ScrunchSyncFailure.network => s.scrunchSyncReasonNetwork,
    ScrunchSyncFailure.badAnswer => s.scrunchSyncReasonBadAnswer,
  };
  return s.scrunchSyncUnreachable(reason: reason);
}
