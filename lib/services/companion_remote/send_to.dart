import 'package:flutter/material.dart';

import '../../media/discover_media_item.dart';
import '../../media/media_item.dart';
import '../../media/media_kind.dart';
import '../../models/companion_remote/play_media_request.dart';
import '../../screens/companion_remote/mobile_remote_screen.dart';
import '../../utils/platform_detector.dart';
import '../settings_service.dart';
import 'companion_remote_visibility.dart';
import '../../navigation/tab_navigator.dart';

/// Whether "Send to…" is offered for [item] here (Feature 57 / BACKLOG-J1):
/// on a phone or tablet (the senders; desktop and TV are the receivers), with
/// the Companion Remote on, for an online movie or episode that lives on a
/// server. Never for offline items or Discovery titles.
bool canSendTo(BuildContext context, MediaItem item, {required bool online}) {
  if (!online || !PlatformDetector.isMobile(context)) return false;
  if (!(SettingsService.instanceOrNull?.read(CompanionRemoteVisibility.activePref) ?? false)) return false;
  return sendToRequestFor(item) != null;
}

/// The request for [item], from [position] (the sender's exact position; the
/// item's own resume point when it isn't playing here). Null when [item]
/// can't be sent: not a movie or episode, or no server id.
PlayMediaRequest? sendToRequestFor(MediaItem item, {Duration? position}) {
  if (item.kind != MediaKind.movie && item.kind != MediaKind.episode) return null;
  final serverId = item.serverId;
  if (serverId == null || serverId.isEmpty || item.isDiscoverItem) return null;
  return PlayMediaRequest(
    serverId: serverId,
    itemId: item.id,
    positionMs: position?.inMilliseconds ?? item.viewOffsetMs ?? 0,
    title: item.displayTitle,
  );
}

/// Opens the Send to page: pick a device (or use the connected one), the title
/// starts there, and the page becomes the remote. [onSent] runs when the
/// request has gone out (the player pauses itself there).
Future<void> openSendTo(BuildContext context, PlayMediaRequest request, {VoidCallback? onSent}) async {
  await pushFullScreen<void>(
    context,
    MaterialPageRoute(
      builder: (_) => MobileRemoteScreen(sendRequest: request, onSent: onSent),
    ),
  );
}
