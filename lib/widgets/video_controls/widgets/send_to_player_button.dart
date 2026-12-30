import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item.dart';
import '../../../mpv/mpv.dart';
import '../../../services/companion_remote/send_to.dart';
import '../video_control_button.dart';

/// "Send to…" in the phone player's top row (Feature 57 / BACKLOG-J1): sends
/// the title to a TV or desktop from the exact position here, then pauses this
/// device (the Send to page becomes the remote). Hidden for live TV, offline
/// playback and anything that can't be sent.
class SendToPlayerButton extends StatelessWidget {
  final MediaItem metadata;
  final Player player;
  final bool isLive;
  final bool isOffline;

  const SendToPlayerButton({
    super.key,
    required this.metadata,
    required this.player,
    required this.isLive,
    required this.isOffline,
  });

  @override
  Widget build(BuildContext context) {
    if (isLive || !canSendTo(context, metadata, online: !isOffline)) return const SizedBox.shrink();
    return VideoControlButton(
      icon: Symbols.cast_rounded,
      tooltip: t.companionRemote.send.sendTo,
      onPressed: () {
        final request = sendToRequestFor(metadata, position: player.state.position);
        if (request != null) {
          openSendTo(context, request, onSent: () => player.pause());
        }
      },
    );
  }
}
