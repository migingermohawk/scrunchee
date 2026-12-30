import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../media/discover_media_item.dart';
import '../../profiles/active_profile_provider.dart';
import '../../providers/seerr_provider.dart';
import '../../services/jellyfin_client.dart';
import '../../services/scrunch_sync_client.dart';
import '../../services/settings_service.dart';
import '../../utils/dialogs.dart';
import '../../utils/provider_extensions.dart';
import '../../utils/snackbar_helper.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/loading_indicator_box.dart';
import '../../widgets/overlay_sheet.dart';

/// Whether the signed-in person may manage other people's requests: cancel or refresh anyone's,
/// and delete the downloaded media when cancelling (SYNC-01). That is a Jellyfin administrator, or
/// someone Scrunchee Sync lists as a request manager (`CanManageRequests` from /keys). The plugin
/// checks the same rule and refuses everyone else.
bool mayManageOthersRequests(BuildContext context) {
  final client = context.tryGetMediaClientWithFallback(null);
  String? profileId;
  try {
    profileId = context.read<ActiveProfileProvider>().activeId;
  } on ProviderNotFoundException {
    profileId = null;
  }
  return mayManageOthersRequestsFor(
    isAdministrator: client is JellyfinClient && client.connection.isAdministrator,
    profileId: profileId,
  );
}

/// [mayManageOthersRequests] once the administrator flag and the active profile are known.
bool mayManageOthersRequestsFor({required bool isAdministrator, required String? profileId}) {
  if (isAdministrator) return true;
  if (profileId == null) return false;
  return SettingsService.instanceOrNull?.read(SettingsService.canManageRequestsForProfile(profileId)) ?? false;
}

/// BACKLOG-D23: the cancel sheet for one of the user's own requests, shared
/// by My Requests (long-press) and the Discovery detail page's "Cancel
/// request" action (2026-10-12 follow-up). The plugin does the Seerr-side
/// work under the admin key (arr first, then Seerr) and verifies ownership
/// itself. Completes with true once the request was actually cancelled.
/// "Cancel and delete downloaded media" is only offered to someone who may
/// manage others' requests (SYNC-01); the plugin refuses it for anyone else.
Future<bool> showSeerrRequestCancelSheet(BuildContext context, SeerrRequest request) async {
  final mayDeleteMedia = mayManageOthersRequests(context);
  bool? deleteMedia;
  await OverlaySheetController.showAdaptive<void>(
    context,
    builder: (sheetContext) => SeerrRequestCancelChoices(
      request: request,
      mayDeleteMedia: mayDeleteMedia,
      onChoice: (delete) {
        deleteMedia = delete;
        OverlaySheetController.closeAdaptive(sheetContext);
      },
    ),
  );
  final choice = deleteMedia;
  if (choice == null || !context.mounted) return false;
  return _cancel(context, request, deleteMedia: choice);
}

/// The cancel sheet's choices: cancel the request, and, for a title that is (partly) downloaded
/// and a person allowed to ([mayDeleteMedia]), cancel and delete the media.
class SeerrRequestCancelChoices extends StatelessWidget {
  const SeerrRequestCancelChoices({
    super.key,
    required this.request,
    required this.mayDeleteMedia,
    required this.onChoice,
  });

  final SeerrRequest request;
  final bool mayDeleteMedia;

  /// Called with whether the media should be deleted too.
  final ValueChanged<bool> onChoice;

  @override
  Widget build(BuildContext context) {
    final downloaded = request.status == RequestStatus.available || request.status == RequestStatus.partiallyAvailable;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(request.media.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ListTile(
            leading: const AppIcon(Symbols.cancel_rounded, fill: 1),
            title: Text(t.seerr.cancelRequest),
            subtitle: Text(t.seerr.cancelRequestHint),
            onTap: () => onChoice(false),
          ),
          if (downloaded && mayDeleteMedia)
            ListTile(
              leading: AppIcon(Symbols.delete_forever_rounded, fill: 1, color: Theme.of(context).colorScheme.error),
              title: Text(t.seerr.cancelAndDeleteMedia),
              subtitle: Text(t.seerr.cancelAndDeleteMediaHint),
              onTap: () => onChoice(true),
            ),
        ],
      ),
    );
  }
}

Future<bool> _cancel(BuildContext context, SeerrRequest request, {required bool deleteMedia}) async {
  if (deleteMedia) {
    final confirmed = await showConfirmDialog(
      context,
      title: t.seerr.cancelDeleteConfirmTitle,
      message: t.seerr.cancelDeleteConfirmMessage,
      confirmText: t.seerr.cancelDeleteConfirmButton,
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return false;
  }
  final client = context.tryGetMediaClientWithFallback(null);
  if (client is! JellyfinClient) return false;
  final seerr = context.read<SeerrProvider>();

  showLoadingDialog(context);
  final sync = ScrunchSyncClient(
    baseUrl: client.connection.baseUrl,
    accessToken: client.connection.accessToken,
    deviceId: client.connection.deviceId,
  );
  final result = await sync.cancelRequest(request.id, deleteMedia: deleteMedia);
  sync.dispose();
  // Refresh either way - a half-finished cancel still changed Seerr's state.
  // Just the request lists (SP-17).
  unawaited(seerr.refreshRequests(cancelled: request.media, mediaDeleted: deleteMedia && result.ok));
  if (!context.mounted) return result.ok;
  Navigator.pop(context);
  if (result.ok) {
    showSuccessSnackBar(context, t.seerr.cancelDone);
  } else {
    showErrorSnackBar(context, t.seerr.cancelFailed(reason: result.error ?? 'unknown'));
  }
  return result.ok;
}

/// Feature 71: "Refresh request" - removes a stuck request and files it again as the same
/// requester. Asks first; completes with true once the request was filed again.
Future<bool> showSeerrRequestRefresh(BuildContext context, SeerrRequest request) async {
  final confirmed = await showConfirmDialog(
    context,
    title: t.seerr.refreshRequest,
    message: t.seerr.refreshRequestMessage(title: request.media.title, name: request.requestedByName ?? '-'),
    confirmText: t.seerr.refreshRequest,
  );
  if (!confirmed || !context.mounted) return false;
  final client = context.tryGetMediaClientWithFallback(null);
  if (client is! JellyfinClient) return false;
  final seerr = context.read<SeerrProvider>();

  showLoadingDialog(context);
  final sync = ScrunchSyncClient(
    baseUrl: client.connection.baseUrl,
    accessToken: client.connection.accessToken,
    deviceId: client.connection.deviceId,
  );
  final result = await sync.refreshRequest(request.id);
  sync.dispose();
  // Refresh either way: a half-finished refresh still changed Seerr's state.
  // Just the request lists (SP-17).
  unawaited(seerr.refreshRequests());
  if (!context.mounted) return result.requested;
  Navigator.pop(context);
  if (result.requested) {
    showSuccessSnackBar(context, t.seerr.refreshDone);
  } else {
    showErrorSnackBar(context, t.seerr.refreshFailed(reason: result.error ?? 'unknown'));
  }
  return result.requested;
}
