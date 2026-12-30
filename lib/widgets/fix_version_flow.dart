import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n/strings.g.dart';
import '../media/media_backend.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_server_client.dart';
import '../profiles/active_profile_provider.dart';
import '../providers/fix_version_tracker.dart';
import '../screens/settings/settings_utils.dart';
import '../services/jellyfin_client.dart';
import '../services/scrunch_sync_client.dart';
import '../services/settings_service.dart';
import '../utils/dialogs.dart';
import '../utils/snackbar_helper.dart';

/// Feature 42 / BACKLOG-AA20: whether "Fix this version" is offered for
/// [item] — a Jellyfin movie or episode, for a profile the plugin allows.
/// The plugin re-checks the permission itself.
bool canFixVersion(BuildContext context, MediaItem item) {
  if (item.backend != MediaBackend.jellyfin) return false;
  if (item.kind != MediaKind.movie && item.kind != MediaKind.episode) return false;
  final profileId = context.read<ActiveProfileProvider?>()?.activeId;
  return SettingsService.instance.read(
    profileId == null ? SettingsService.allowFixVersion : SettingsService.allowFixVersionForProfile(profileId),
  );
}

/// Asks why, confirms, then asks the plugin to blocklist the release behind
/// [item]'s file, delete it and search for another. On success the fix is
/// handed to [FixVersionTracker], which announces when the new file is in.
Future<void> runFixVersion(BuildContext context, {required MediaItem item, required MediaServerClient client}) async {
  if (client is! JellyfinClient) return;
  final reason = await showSelectionDialog<FixVersionReason?>(
    context: context,
    title: t.fixVersion.reasonPrompt,
    options: [
      DialogOption(value: FixVersionReason.wontPlay, title: t.fixVersion.reason.wontPlay),
      DialogOption(value: FixVersionReason.badQuality, title: t.fixVersion.reason.badQuality),
      DialogOption(value: FixVersionReason.wrongLanguage, title: t.fixVersion.reason.wrongLanguage),
      DialogOption(value: FixVersionReason.badAudioOrSubs, title: t.fixVersion.reason.badAudioOrSubs),
    ],
    currentValue: null,
  );
  if (reason == null || !context.mounted) return;
  final confirmed = await showConfirmDialog(
    context,
    title: t.fixVersion.confirmTitle,
    message: t.fixVersion.confirmMessage,
    confirmText: t.fixVersion.confirmButton,
    isDestructive: true,
  );
  if (!confirmed || !context.mounted) return;

  final tracker = context.read<FixVersionTracker?>();
  final connection = client.connection;
  final sync = ScrunchSyncClient(
    baseUrl: connection.baseUrl,
    accessToken: connection.accessToken,
    deviceId: connection.deviceId,
  );
  showLoadingDialog(context, message: t.fixVersion.working);
  final FixVersionResult result;
  try {
    result = await sync.fixVersion(itemId: item.id, reason: reason);
  } finally {
    sync.dispose();
  }
  if (!context.mounted) return;
  Navigator.pop(context);

  final title = item.displayTitle;
  if (result.deleted && result.ticket != null) {
    await tracker?.add(serverId: item.serverId ?? client.serverId, title: title, ticket: result.ticket!);
  }
  if (!context.mounted) return;
  if (result.ok) {
    showSuccessSnackBar(
      context,
      result.blocklisted ? t.fixVersion.started(title: title) : t.fixVersion.startedNoBlocklist(title: title),
    );
  } else {
    showErrorSnackBar(context, t.fixVersion.failed(reason: result.error ?? 'unknown'));
  }
}
