import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../models/companion_remote/play_media_request.dart';
import '../../models/companion_remote/remote_command.dart';
import '../../utils/app_logger.dart';
import '../../utils/key_event_simulator.dart';

class CompanionRemoteReceiver {
  CompanionRemoteReceiver._();

  static CompanionRemoteReceiver? _instance;

  static CompanionRemoteReceiver get instance {
    _instance ??= CompanionRemoteReceiver._();
    return _instance!;
  }

  /// Called on any remote input so InputModeTracker can switch to keyboard mode.
  /// Same pattern as [GamepadService.onGamepadInput].
  static VoidCallback? onRemoteInput;

  VoidCallback? onTabNext;
  VoidCallback? onTabPrevious;
  VoidCallback? onTabDiscover;
  VoidCallback? onTabDiscovery;
  VoidCallback? onTabLibraries;
  VoidCallback? onTabSearch;
  VoidCallback? onTabDownloads;
  VoidCallback? onTabSettings;
  VoidCallback? onHome;
  void Function(String? query)? onSearchAction;
  VoidCallback? onNextTrack;
  VoidCallback? onPreviousTrack;
  VoidCallback? onStop;
  VoidCallback? onSeekForward;
  VoidCallback? onSeekBackward;
  VoidCallback? onVolumeUp;
  VoidCallback? onVolumeDown;
  VoidCallback? onVolumeMute;
  VoidCallback? onSubtitles;
  VoidCallback? onAudioTracks;
  VoidCallback? onFullscreen;

  Object? _navigationOwner;

  /// Records [owner] as the screen whose tab and home handlers are installed.
  void claimNavigation(Object owner) => _navigationOwner = owner;

  /// Clears the tab, home, search and play-media handlers, but only if [owner]
  /// installed the current ones. A profile switch builds the new main screen
  /// before the old one is disposed; clearing unconditionally wiped the new
  /// screen's handlers, so the remote's D-pad still worked but its shortcuts
  /// did nothing (Feature 77 device pass, 2026-11-12).
  void releaseNavigation(Object owner) {
    if (!identical(_navigationOwner, owner)) return;
    _navigationOwner = null;
    onTabNext = null;
    onTabPrevious = null;
    onTabDiscover = null;
    onTabDiscovery = null;
    onTabLibraries = null;
    onTabSearch = null;
    onTabDownloads = null;
    onTabSettings = null;
    onHome = null;
    onSearchAction = null;
    onPlayMedia = null;
  }

  /// Whether a video player is open on this device: the player installs its
  /// transport callbacks (such as [onStop]) only while it is.
  bool get isPlayerOpen => onStop != null;

  /// Commands that switch tab or go Home, which would close an open player.
  static bool leavesThePlayer(RemoteCommandType type) => switch (type) {
    RemoteCommandType.tabNext ||
    RemoteCommandType.tabPrevious ||
    RemoteCommandType.tabDiscover ||
    RemoteCommandType.tabDiscovery ||
    RemoteCommandType.tabLibraries ||
    RemoteCommandType.tabSearch ||
    RemoteCommandType.tabDownloads ||
    RemoteCommandType.tabSettings ||
    RemoteCommandType.home ||
    RemoteCommandType.search => true,
    _ => false,
  };

  /// A phone asked this device to play a title (Feature 57).
  void Function(PlayMediaRequest request)? onPlayMedia;

  void handleCommand(RemoteCommand command, BuildContext? _) {
    appLogger.d('CompanionRemoteReceiver: Handling command: ${command.type}');

    // Switch to keyboard mode so focus visuals render
    onRemoteInput?.call();
    _setTraditionalFocusHighlight();
    scheduleFrameIfIdle();

    if (isPlayerOpen && leavesThePlayer(command.type)) {
      // UI-05: these used to pop everything above the main screen, player
      // included, skipping its normal exit. The phone offers Stop instead
      // while something plays; this also covers older phones.
      appLogger.i('CompanionRemoteReceiver: ignored ${command.type.name} while the player is open');
      return;
    }

    switch (command.type) {
      case RemoteCommandType.dpadUp:
        simulateKeyPress(LogicalKeyboardKey.arrowUp);
      case RemoteCommandType.dpadDown:
        simulateKeyPress(LogicalKeyboardKey.arrowDown);
      case RemoteCommandType.dpadLeft:
        simulateKeyPress(LogicalKeyboardKey.arrowLeft);
      case RemoteCommandType.dpadRight:
        simulateKeyPress(LogicalKeyboardKey.arrowRight);
      case RemoteCommandType.select:
        simulateKeyPress(LogicalKeyboardKey.enter);
      case RemoteCommandType.back:
        simulateKeyPress(LogicalKeyboardKey.escape);
      case RemoteCommandType.contextMenu:
        simulateKeyPress(LogicalKeyboardKey.contextMenu);

      case RemoteCommandType.play:
        simulateKeyPress(LogicalKeyboardKey.space);
      case RemoteCommandType.pause:
        simulateKeyPress(LogicalKeyboardKey.space);
      case RemoteCommandType.playPause:
        simulateKeyPress(LogicalKeyboardKey.space);
      case RemoteCommandType.seekForward:
        onSeekForward?.call();
      case RemoteCommandType.seekBackward:
        onSeekBackward?.call();

      case RemoteCommandType.volumeUp:
        onVolumeUp?.call();
      case RemoteCommandType.volumeDown:
        onVolumeDown?.call();
      case RemoteCommandType.volumeMute:
        onVolumeMute?.call();

      case RemoteCommandType.tabNext:
        onTabNext?.call();
      case RemoteCommandType.tabPrevious:
        onTabPrevious?.call();
      case RemoteCommandType.tabDiscover:
        onTabDiscover?.call();
      case RemoteCommandType.tabDiscovery:
        onTabDiscovery?.call();
      case RemoteCommandType.tabLibraries:
        onTabLibraries?.call();
      case RemoteCommandType.tabSearch:
        onTabSearch?.call();
      case RemoteCommandType.tabDownloads:
        onTabDownloads?.call();
      case RemoteCommandType.tabSettings:
        onTabSettings?.call();

      case RemoteCommandType.home:
        onHome?.call();
      case RemoteCommandType.search:
        final query = command.data?['query'] as String?;
        onSearchAction?.call(query);

      case RemoteCommandType.stop:
        onStop?.call();
      case RemoteCommandType.nextTrack:
        onNextTrack?.call();
      case RemoteCommandType.previousTrack:
        onPreviousTrack?.call();

      case RemoteCommandType.subtitles:
        onSubtitles?.call();
      case RemoteCommandType.audioTracks:
        onAudioTracks?.call();

      case RemoteCommandType.fullscreen:
        if (onFullscreen != null) {
          onFullscreen!.call();
        } else {
          simulateKeyPress(LogicalKeyboardKey.keyF);
        }

      case RemoteCommandType.playMedia:
        final request = PlayMediaRequest.fromData(command.data);
        if (request == null) {
          appLogger.w('CompanionRemoteReceiver: playMedia without a usable server/item id');
        } else {
          onPlayMedia?.call(request);
        }

      case RemoteCommandType.ping:
      case RemoteCommandType.pong:
      case RemoteCommandType.ack:
      case RemoteCommandType.deviceInfo:
      case RemoteCommandType.disconnect:
      case RemoteCommandType.syncState:
        break;

      default:
        appLogger.w('CompanionRemoteReceiver: Unhandled command type: ${command.type}');
    }
  }

  void _setTraditionalFocusHighlight() {
    if (FocusManager.instance.highlightStrategy != FocusHighlightStrategy.alwaysTraditional) {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    }
  }
}
