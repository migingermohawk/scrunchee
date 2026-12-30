import 'dart:async';
import '../../../media/ids.dart';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../media/media_item_types.dart';
import '../../../mixins/mounted_set_state_mixin.dart';
import '../../../models/livetv_channel.dart';
import '../../../models/livetv_hub_result.dart';
import '../../../providers/multi_server_provider.dart';
import '../../../theme/mono_tokens.dart';
import '../../../utils/app_logger.dart';
import '../../../utils/provider_extensions.dart';
import '../../../widgets/overlay_sheet.dart';
import '../../../widgets/optimized_media_image.dart';
import '../../../widgets/generic_hub_row.dart';
import '../live_tv_actions_mixin.dart';
import '../live_tv_show_schedule_screen.dart';

class WhatsOnTab extends StatefulWidget {
  final List<LiveTvChannel> channels;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onBack;

  const WhatsOnTab({super.key, required this.channels, this.onNavigateUp, this.onBack});

  @override
  State<WhatsOnTab> createState() => WhatsOnTabState();
}

class WhatsOnTabState extends State<WhatsOnTab> with LiveTvActionsMixin<WhatsOnTab>, MountedSetStateMixin {
  List<LiveTvHubResult> _hubs = [];
  bool _isLoading = true;
  Timer? _refreshTimer;
  List<GlobalKey<GenericHubRowState<LiveTvHubEntry>>> _hubKeys = [];

  @override
  List<LiveTvChannel> get liveTvChannels => widget.channels;

  @override
  void initState() {
    super.initState();
    _loadHubs();
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) _loadHubs();
    });
  }

  void pauseRefresh() => _refreshTimer?.cancel();

  void resumeRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) _loadHubs();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadHubs() async {
    if (!mounted) return;
    setState(() => _isLoading = _hubs.isEmpty);

    try {
      final multiServer = context.read<MultiServerProvider>();
      final liveTvServers = multiServer.liveTvServers;
      final allHubs = <LiveTvHubResult>[];
      final queriedServers = <String>{};

      for (final serverInfo in liveTvServers) {
        if (!queriedServers.add(serverInfo.serverId)) continue;
        try {
          // Plex-only: Live TV hubs API is Plex-specific.
          final client = multiServer.getPlexClientForServer(ServerId(serverInfo.serverId));
          if (client == null) continue;

          final hubs = await client.getLiveTvHubs();
          allHubs.addAll(hubs);
        } catch (e) {
          appLogger.e('Failed to load hubs from server ${serverInfo.serverId}', error: e);
        }
      }

      if (!mounted) return;
      setState(() {
        _hubs = allHubs;
        _hubKeys = List.generate(allHubs.length, (_) => GlobalKey<GenericHubRowState<LiveTvHubEntry>>());
        _isLoading = false;
      });
    } catch (e) {
      appLogger.e('Failed to load live TV hubs', error: e);
      setStateIfMounted(() => _isLoading = false);
    }
  }

  /// Focus the first hub (called from parent when tab bar navigates down)
  void focusFirstHub() {
    if (_hubKeys.isNotEmpty) {
      _hubKeys.first.currentState?.requestFocusAtStart();
    }
  }

  bool _handleVerticalNavigation(int hubIndex, bool isUp) {
    if (_hubKeys.isEmpty) return false;

    if (isUp && hubIndex == 0) {
      widget.onNavigateUp?.call();
      return true;
    }

    final targetIndex = isUp ? hubIndex - 1 : hubIndex + 1;

    if (targetIndex < 0 || targetIndex >= _hubKeys.length) {
      return true; // At boundary, consume the event
    }

    final targetState = _hubKeys[targetIndex].currentState;
    if (targetState != null) {
      targetState.requestFocusAtStart();
      return true;
    }

    return false;
  }

  void _onItemTap(LiveTvHubEntry entry) {
    final channel = findChannelForProgram(entry.program);

    if (entry.program.isCurrentlyAiring && channel != null) {
      // Live → play directly
      tuneChannel(channel);
    } else if (entry.metadata.isShow && serverIdOrNull(entry.metadata.serverId) != null) {
      // Show with upcoming episodes → show full schedule
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LiveTvShowScheduleScreen(
            showTitle: entry.metadata.displayTitle,
            serverId: entry.metadata.serverId!,
            channels: widget.channels,
          ),
        ),
      );
    } else {
      // Individual program (episode, movie, etc.) → bottom sheet
      showProgramDetails(
        program: entry.program,
        channel: channel,
        posterThumb: entry.metadata.grandparentThumbPath ?? entry.metadata.thumbPath,
        posterServerId: entry.metadata.serverId,
      );
    }
  }

  void _showDetails(LiveTvHubEntry entry) => showProgramDetails(
    program: entry.program,
    channel: findChannelForProgram(entry.program),
    posterThumb: entry.metadata.grandparentThumbPath ?? entry.metadata.thumbPath,
    posterServerId: entry.metadata.serverId,
  );

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_hubs.isEmpty) {
      return Center(child: Text(t.liveTv.noPrograms));
    }

    return OverlaySheetHost(
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        clipBehavior: Clip.none,
        itemCount: _hubs.length,
        itemBuilder: (context, index) {
          final hub = _hubs[index];
          return GenericHubRow<LiveTvHubEntry>(
            key: _hubKeys[index],
            items: hub.entries,
            rowKey: hub.hubKey,
            title: hub.title,
            icon: Symbols.live_tv_rounded,
            limitItems: false,
            // The cards draw no focus of their own; the row draws the ring and glow.
            useFocusGlow: true,
            delegateFocusBorder: false,
            cardBuilder: (context, entry, {required index, required width, required height, required isMixedHub}) =>
                // The engine only wires taps in D-pad mode; a card draws its own
                // for touch and mouse.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _onItemTap(entry),
                  onLongPress: () => _showDetails(entry),
                  child: _LiveTvProgramCard(entry: entry, width: width, posterHeight: height),
                ),
            onActivate: _onItemTap,
            onLongPress: (entry, _) => _showDetails(entry),
            onVerticalNavigation: (isUp) => _handleVerticalNavigation(index, isUp),
            onBack: widget.onBack,
            onNavigateToSidebar: widget.onBack,
          );
        },
      ),
    );
  }
}

/// One programme in a What's On row: its poster, title and subtitle. The
/// shared row ([GenericHubRow]) supplies focus, scale, border and glow.
class _LiveTvProgramCard extends StatelessWidget {
  final LiveTvHubEntry entry;
  final double width;
  final double posterHeight;

  const _LiveTvProgramCard({required this.entry, required this.width, required this.posterHeight});

  @override
  Widget build(BuildContext context) {
    final metadata = entry.metadata;
    // Always use poster image: show poster for episodes, thumb for others
    final posterImage = metadata.grandparentThumbPath ?? metadata.thumbPath;

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: .start,
        children: [
          SizedBox(
            width: double.infinity,
            height: posterHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens(context).radiusSm),
              child: OptimizedMediaImage.poster(
                client: context.tryGetMediaClientWithFallback(serverIdOrNull(metadata.serverId)),
                imagePath: posterImage,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            metadata.displayTitle,
            maxLines: 1,
            overflow: .ellipsis,
            style: const TextStyle(fontWeight: .w600, fontSize: 13, height: 1.1),
          ),
          if (metadata.displaySubtitle != null)
            Text(
              metadata.displaySubtitle!,
              maxLines: 1,
              overflow: .ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tokens(context).textMuted, fontSize: 11, height: 1.1),
            ),
        ],
      ),
    );
  }
}
