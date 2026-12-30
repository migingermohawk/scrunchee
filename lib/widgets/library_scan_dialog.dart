import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../i18n/strings.g.dart';
import '../media/media_library.dart';
import '../services/jellyfin_client.dart';
import '../services/scrunch_sync_client.dart';
import '../utils/dialogs.dart';
import '../utils/provider_extensions.dart';
import 'app_icon.dart';
import 'app_popup.dart';

/// Feature 42 / BACKLOG-AA18: starts Jellyfin's library scan through the
/// Scrunchee plugin and shows its real progress — a ring filling to 100% —
/// until it finishes. A scan is server-wide, so if one is already running
/// this just follows it; during a cooldown it says how long is left.
Future<void> showLibraryScanDialog(
  BuildContext context,
  ScrunchSyncClient client, {
  String? libraryId,
  LibraryRefreshMode mode = LibraryRefreshMode.scan,
}) => showAppPopup<void>(
  context: context,
  builder: (_) => LibraryScanDialog(client: client, libraryId: libraryId, mode: mode),
);

/// BACKLOG-AA84: asks what to do to [library] (scan for new and changed files,
/// or refresh metadata), then runs it on just that library with the progress
/// dialog. Used by the scan icon inside a library and by Manage libraries.
Future<void> showLibraryScanFlow(BuildContext context, MediaLibrary library) async {
  final client = context.getMediaClientForLibrary(library);
  if (client is! JellyfinClient) return;
  final mode = await showAppPopup<LibraryRefreshMode>(
    context: context,
    builder: (dialogContext) => AppPopupContent(
      title: Text(t.libraries.scanChoiceTitle(title: library.title)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            autofocus: true,
            leading: const AppIcon(Symbols.radar_rounded, fill: 1),
            title: Text(t.libraries.scanModeScan),
            subtitle: Text(t.libraries.scanModeScanDescription),
            onTap: () => Navigator.of(dialogContext).pop(LibraryRefreshMode.scan),
          ),
          ListTile(
            leading: const AppIcon(Symbols.sync_rounded, fill: 1),
            title: Text(t.libraries.scanModeMetadata),
            subtitle: Text(t.libraries.scanModeMetadataDescription),
            onTap: () => Navigator.of(dialogContext).pop(LibraryRefreshMode.metadata),
          ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(t.common.cancel))],
    ),
  );
  if (mode == null || !context.mounted) return;
  final sync = ScrunchSyncClient(
    baseUrl: client.connection.baseUrl,
    accessToken: client.connection.accessToken,
    deviceId: client.connection.deviceId,
  );
  try {
    await showLibraryScanDialog(context, sync, libraryId: library.id, mode: mode);
  } finally {
    sync.dispose();
  }
}

class LibraryScanDialog extends StatefulWidget {
  final ScrunchSyncClient client;

  /// Scan just this library (BACKLOG-AA84); null scans every library.
  final String? libraryId;
  final LibraryRefreshMode mode;

  /// How often the running scan's progress is read.
  final Duration pollEvery;

  const LibraryScanDialog({
    super.key,
    required this.client,
    this.libraryId,
    this.mode = LibraryRefreshMode.scan,
    this.pollEvery = const Duration(seconds: 2),
  });

  @override
  State<LibraryScanDialog> createState() => _LibraryScanDialogState();
}

enum _Phase { starting, running, finished, coolingDown, failed }

class _LibraryScanDialogState extends State<LibraryScanDialog> {
  _Phase _phase = _Phase.starting;
  LibraryRefreshStatus _status = const LibraryRefreshStatus();
  bool _alreadyRunning = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final status = await widget.client.startLibraryRefresh(libraryId: widget.libraryId, mode: widget.mode);
    if (!mounted) return;
    setState(() {
      _status = status;
      if (status.error != null) {
        _phase = _Phase.failed;
      } else if (status.coolingDown) {
        _phase = _Phase.coolingDown;
      } else {
        _phase = _Phase.running;
        _alreadyRunning = !status.started;
      }
    });
    if (_phase == _Phase.running) _poll = Timer.periodic(widget.pollEvery, (_) => _check());
  }

  Future<void> _check() async {
    final status = await widget.client.libraryRefreshStatus(libraryId: widget.libraryId);
    if (!mounted || _phase != _Phase.running) return;
    // A blip while polling isn't the scan failing: keep showing the last
    // progress and try again next tick.
    if (status.error != null) return;
    setState(() {
      _status = status;
      if (!status.running) {
        _phase = _Phase.finished;
        _poll?.cancel();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _status.progress;
    final Widget ring = switch (_phase) {
      _Phase.finished => AppIcon(Symbols.check_circle_rounded, fill: 1, size: 64, color: theme.colorScheme.primary),
      _Phase.coolingDown => AppIcon(
        Symbols.timer_rounded,
        fill: 1,
        size: 64,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      _Phase.failed => AppIcon(Symbols.error_rounded, fill: 1, size: 64, color: theme.colorScheme.error),
      _ => SizedBox(
        width: 72,
        height: 72,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                // Indeterminate until the scan reports how far it is.
                value: _phase == _Phase.running && progress != null ? progress / 100 : null,
                strokeWidth: 6,
              ),
            ),
            if (_phase == _Phase.running && progress != null)
              Text('${progress.round()}%', style: theme.textTheme.titleSmall),
          ],
        ),
      ),
    };
    final message = switch (_phase) {
      _Phase.starting => t.libraries.scanStarting,
      _Phase.running => _alreadyRunning ? t.libraries.scanAlreadyRunning : t.libraries.scanRunning,
      _Phase.finished => t.libraries.scanFinished,
      _Phase.coolingDown => t.libraries.scanCoolingDown(minutes: (_status.cooldownSeconds / 60).ceil().clamp(1, 999)),
      _Phase.failed => t.libraries.scanFailed(reason: _status.error ?? ''),
    };
    return AppPopupContent(
      title: Text(
        widget.mode == LibraryRefreshMode.metadata ? t.libraries.scanModeMetadata : t.libraries.scanForNewFiles,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ring,
          const SizedBox(height: 20),
          Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        ],
      ),
      actions: [
        // Closing doesn't stop the scan — it carries on on the server.
        TextButton(autofocus: true, onPressed: () => Navigator.of(context).pop(), child: Text(t.common.close)),
      ],
    );
  }
}
