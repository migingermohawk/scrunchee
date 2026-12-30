import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../focus/focus_ring.dart';
import '../focus/input_mode_tracker.dart';
import '../i18n/strings.g.dart';
import '../media/discover_media_item.dart';
import '../media/ids.dart';
import '../media/media_server_client.dart';
import '../providers/multi_server_provider.dart';
import '../providers/notifications_provider.dart';
import '../services/request_notifications.dart';
import '../services/settings_service.dart';
import '../utils/formatters.dart';
import '../utils/snackbar_helper.dart';
import '../widgets/app_icon.dart';
import '../widgets/focusable_tab_chip.dart';
import '../widgets/tv_clock.dart';
import '../widgets/tmdb_image.dart';
import 'discovery/seerr_request_cancel.dart';
import 'media_detail_screen.dart';

/// Feature 71: what happened to the profile's own requests. Unread ones on top; read ones stay in
/// the history for 30 days. Tapping one marks it read, then: a title that is in the library opens
/// its library page, a request still waiting or downloading offers Cancel request.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _currentChip = FocusNode(debugLabel: 'notifications_current');
  final _historyChip = FocusNode(debugLabel: 'notifications_history');

  @override
  void initState() {
    super.initState();
    // With a remote or keyboard, start on the Current pill.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && InputModeTracker.isKeyboardMode(context)) _currentChip.requestFocus();
    });
  }

  @override
  void dispose() {
    _currentChip.dispose();
    _historyChip.dispose();
    super.dispose();
  }

  void _focusList() => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down);

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationsProvider>();
    final inbox = provider.inbox;
    final history = provider.history;
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.seerr.notificationsTitle),
          actions: [
            if (inbox.isNotEmpty)
              TextButton(onPressed: provider.markAllRead, child: Text(t.seerr.notificationsMarkAllRead)),
            const TvClock(),
          ],
          // Two pills, the same chips as Library's and Discovery's tabs (TV focus included); swipe left
          // and right on the list to move between them.
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(52),
            child: Builder(
              builder: (context) {
                final controller = DefaultTabController.of(context);
                return AnimatedBuilder(
                  animation: controller,
                  builder: (context, _) => Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FocusableTabChip(
                            label: '${t.seerr.notificationsCurrent}${inbox.isEmpty ? '' : ' (${inbox.length})'}',
                            isSelected: controller.index == 0,
                            focusNode: _currentChip,
                            onSelect: () => controller.animateTo(0),
                            // The chip swallows Down unless told where to go; without this the
                            // remote could never reach the list (2026-11-06).
                            onNavigateDown: _focusList,
                            // Moving onto a tab chooses it, as on Library, Discovery and Search.
                            onNavigateRight: () {
                              _historyChip.requestFocus();
                              controller.animateTo(1);
                            },
                          ),
                        ),
                        FocusableTabChip(
                          label: t.seerr.notificationsHistory,
                          isSelected: controller.index == 1,
                          focusNode: _historyChip,
                          onSelect: () => controller.animateTo(1),
                          onNavigateDown: _focusList,
                          onNavigateLeft: () {
                            _currentChip.requestFocus();
                            controller.animateTo(0);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        body: TabBarView(
          children: [
            inbox.isEmpty
                ? Center(child: Text(t.seerr.notificationsEmpty, style: theme.textTheme.bodyLarge))
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [for (final n in inbox) _NotificationTile(notification: n)],
                  ),
            history.isEmpty
                ? Center(child: Text(t.seerr.notificationsHistoryEmpty, style: theme.textTheme.bodyLarge))
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Text(
                          t.seerr.notificationsHistoryHint,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                      for (final n in history) _NotificationTile(notification: n),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final RequestNotification notification;

  const _NotificationTile({required this.notification});

  String _stageText() => switch (notification.stage) {
    NotificationStage.approved => t.seerr.notificationApproved,
    NotificationStage.declined => t.seerr.notificationDeclined,
    NotificationStage.partiallyAvailable => t.seerr.notificationPartiallyAvailable,
    NotificationStage.available => t.seerr.notificationAvailable,
  };

  IconData _stageIcon() => switch (notification.stage) {
    NotificationStage.approved => Symbols.check_circle_rounded,
    NotificationStage.declined => Symbols.cancel_rounded,
    NotificationStage.partiallyAvailable => Symbols.downloading_rounded,
    NotificationStage.available => Symbols.play_circle_rounded,
  };

  Future<void> _open(BuildContext context) async {
    final provider = context.read<NotificationsProvider>();
    provider.markRead(notification.requestId);
    switch (notification.stage) {
      case NotificationStage.declined:
        return;
      case NotificationStage.available || NotificationStage.partiallyAvailable:
        await _openLibrary(context);
      case NotificationStage.approved:
        final live = provider.liveRequest(notification.requestId);
        if (live == null || !live.isActive) return;
        // The cancel sheet reloads the request lists itself (SP-17).
        await showSeerrRequestCancelSheet(context, live);
    }
  }

  /// The library's own copy of the title, not the request page.
  Future<void> _openLibrary(BuildContext context) async {
    final multiServer = context.read<MultiServerProvider>();
    final isShow = notification.mediaType == DiscoverMediaKind.tv;
    for (final id in multiServer.onlineServerIds) {
      final client = multiServer.getClientForServer(ServerId(id));
      if (client is! TmdbLookupClient) continue;
      try {
        final match = await (client as TmdbLookupClient).findByTmdbId(notification.tmdbId, isShow: isShow);
        if (match == null) continue;
        if (!context.mounted) return;
        await Navigator.push(context, mediaDetailRoute(metadata: match));
        return;
      } catch (_) {
        continue;
      }
    }
    if (context.mounted) showErrorSnackBar(context, t.seerr.notificationNotInLibrary);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final live = notification.stage == NotificationStage.approved
        ? context.read<NotificationsProvider>().liveRequest(notification.requestId)
        : null;
    final progress = live?.progress;
    final eta = live?.estimatedCompletion;
    final poster = notification.posterPath;
    final is24 = SettingsService.instance.read(SettingsService.clockUse24Hour);
    // Feature 75: the same focus ring as every other row.
    return FocusRingRow(
      child: ListTile(
        onTap: () => unawaited(_open(context)),
        leading: poster == null
            ? AppIcon(_stageIcon(), fill: 1)
            : ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TmdbImage(url: 'https://image.tmdb.org/t/p/w185$poster', width: 40, height: 60),
              ),
        title: Text(
          notification.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: notification.isUnread ? const TextStyle(fontWeight: FontWeight.bold) : null,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_stageText()),
            if (progress != null) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 4),
              Text(
                [
                  t.seerr.notificationDownloading(percent: (progress * 100).round()),
                  if (eta != null) t.seerr.notificationExpected(time: formatClockTime(eta.toLocal(), is24Hour: is24)),
                ].join(' · '),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
        trailing: notification.isUnread
            ? Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle),
              )
            : null,
      ),
    );
  }
}
