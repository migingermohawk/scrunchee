import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../focus/focusable_wrapper.dart';
import '../i18n/strings.g.dart';
import '../models/scrob/scrob_watcher.dart';
import '../providers/scrob_ratings_provider.dart';
import '../screens/profile/profile_screen.dart';
import '../utils/platform_detector.dart';
import '../theme/mono_tokens.dart';
import '../utils/formatters.dart';
import 'app_icon.dart';
import 'avatar_image.dart';
import 'overlay_sheet.dart';
import '../providers/scrob_pictures_provider.dart';

/// "Watched by" — overlapping avatars of followed scrob accounts that have
/// watched this title (Feature 46, BACKLOG-AA23). One widget for both the
/// Library and Discovery detail pages. Up to [maxAvatars] faces, then "+N";
/// hovering a face shows "Name · date". Selecting the row (tap, click, TV
/// Select) opens the full list. Draws nothing when scrob isn't set up, the
/// friends' ratings toggle is off, or nobody has watched it.
class ScrobWatchersRow extends StatefulWidget {
  final int tmdbId;
  final bool isShow;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onNavigateUp;
  final VoidCallback? onNavigateDown;

  /// False draws the avatars only (no focus stop, no list) — TV's detail
  /// hero, where the row isn't part of the D-pad order yet.
  final bool interactive;

  /// Draws it as a pill matching the hero's rating chips — the mobile/
  /// desktop detail heroes (2026-10-15 user request: a lone line between
  /// rails looked out of place).
  final bool asChip;

  /// Size factor for the chip (TV passes its detail scale so it matches the
  /// genre pill next to it).
  final double scale;

  /// Already-fetched watchers — the Library hero loads them itself so it
  /// can reserve the chip's line only when there is one. Null fetches.
  final List<ScrobWatcher>? watchers;

  static const maxAvatars = 5;

  const ScrobWatchersRow({
    super.key,
    required this.tmdbId,
    required this.isShow,
    this.padding = EdgeInsets.zero,
    this.onNavigateUp,
    this.onNavigateDown,
    this.interactive = true,
    this.asChip = false,
    this.scale = 1,
    this.watchers,
  });

  @override
  State<ScrobWatchersRow> createState() => _ScrobWatchersRowState();
}

class _ScrobWatchersRowState extends State<ScrobWatchersRow> {
  Future<List<ScrobWatcher>>? _watchers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ScrobWatchersRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tmdbId != widget.tmdbId ||
        oldWidget.isShow != widget.isShow ||
        oldWidget.watchers != widget.watchers) {
      _load();
    }
  }

  void _load() {
    final preloaded = widget.watchers;
    if (preloaded != null) {
      _watchers = Future.value(preloaded);
      return;
    }
    final provider = Provider.of<ScrobRatingsProvider?>(context, listen: false);
    _watchers = provider?.watchersFor(tmdbId: widget.tmdbId, isShow: widget.isShow);
  }

  void _showAll(List<ScrobWatcher> watchers) {
    OverlaySheetController.showAdaptive<void>(
      context,
      showDragHandle: true,
      builder: (sheetContext) => _WatchersList(
        watchers: watchers,
        onOpen: (watcher) {
          // The list sits in an overlay sheet on desktop/TV and a plain bottom
          // sheet on a phone; close whichever it is.
          final controller = OverlaySheetController.maybeOf(sheetContext);
          if (controller != null) {
            controller.close();
          } else {
            Navigator.of(sheetContext).pop();
          }
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ProfileScreen(
                userId: watcher.id,
                initialDisplayName: watcher.displayName,
                initialAvatarUrl: watcher.avatarUrl,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ScrobWatcher>>(
      future: _watchers,
      builder: (context, snapshot) {
        final watchers = snapshot.data ?? const <ScrobWatcher>[];
        if (watchers.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        if (widget.asChip) return Padding(padding: widget.padding, child: _buildChip(theme, watchers));
        return Padding(
          padding: widget.padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.discover.watchedBy, style: theme.textTheme.bodySmall?.copyWith(color: tokens(context).textMuted)),
              const SizedBox(width: 8),
              if (widget.interactive)
                FocusableWrapper(
                  onSelect: () => _showAll(watchers),
                  onNavigateUp: widget.onNavigateUp,
                  onNavigateDown: widget.onNavigateDown,
                  useFocusGlow: true,
                  borderRadius: 16,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _showAll(watchers),
                    child: _AvatarStack(watchers: watchers),
                  ),
                )
              else
                _AvatarStack(watchers: watchers),
            ],
          ),
        );
      },
    );
  }

  // Same pill as the hero's rating chips (secondaryContainer at 0.8, 13px
  // w600 text): label, then the overlapping faces.
  Widget _buildChip(ThemeData theme, List<ScrobWatcher> watchers) {
    final colorScheme = theme.colorScheme;
    final fg = colorScheme.onSecondaryContainer;
    final scale = widget.scale;
    final chip = Container(
      padding: EdgeInsets.fromLTRB(12 * scale, 4 * scale, 6 * scale, 4 * scale),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.8),
        borderRadius: const BorderRadius.all(Radius.circular(100)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t.discover.watchedBy,
            style: TextStyle(color: fg, fontSize: 13 * scale, fontWeight: .w600),
          ),
          SizedBox(width: 6 * scale),
          // Larger faces on desktop and phone (Windows test feedback 2026-10-23); TV keeps its size.
          _AvatarStack(watchers: watchers, size: (PlatformDetector.isTV() ? 28 : 36) * scale),
        ],
      ),
    );
    if (!widget.interactive) return chip;
    return FocusableWrapper(
      onSelect: () => _showAll(watchers),
      onNavigateUp: widget.onNavigateUp,
      onNavigateDown: widget.onNavigateDown,
      useFocusGlow: true,
      disableScale: true,
      borderRadius: 100,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _showAll(watchers), child: chip),
    );
  }
}

String _watcherLabel(ScrobWatcher watcher) {
  final when = watcher.lastWatchedAt;
  return when == null
      ? watcher.displayName
      : '${watcher.displayName} · ${formatAbbreviatedDate(when.toIso8601String())}';
}

class _AvatarStack extends StatelessWidget {
  final List<ScrobWatcher> watchers;
  final double size;

  const _AvatarStack({required this.watchers, this.size = 28});

  @override
  Widget build(BuildContext context) {
    final step = size * 0.7;
    final shown = watchers.take(ScrobWatchersRow.maxAvatars).toList();
    final extra = watchers.length - shown.length;
    final slots = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      width: size + step * (slots - 1),
      height: size,
      child: Stack(
        children: [
          for (final (index, watcher) in shown.indexed)
            Positioned(
              left: step * index,
              child: Tooltip(
                message: _watcherLabel(watcher),
                child: _Avatar(watcher: watcher, size: size),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: step * shown.length,
              child: _Circle(
                size: size,
                child: Text(t.discover.watchedByMore(count: extra), style: Theme.of(context).textTheme.labelSmall),
              ),
            ),
        ],
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  final double size;
  final Widget child;
  final ImageProvider? image;

  const _Circle({required this.size, required this.child, this.image});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.surfaceContainerHighest,
        // Outline keeps overlapping faces apart.
        border: Border.all(color: theme.colorScheme.surface, width: 2),
        image: image == null ? null : DecorationImage(image: image!, fit: BoxFit.cover),
      ),
      child: image == null ? child : null,
    );
  }
}

class _Avatar extends StatelessWidget {
  final ScrobWatcher watcher;
  final double size;

  const _Avatar({required this.watcher, required this.size});

  @override
  Widget build(BuildContext context) {
    final url = scrobAvatarUrl(context, watcher.id, watcher.avatarUrl);
    return _Circle(
      size: size,
      image: url == null ? null : avatarImageProvider(context, url, diameter: size),
      child: AppIcon(Symbols.person_rounded, size: size * 0.6),
    );
  }
}

class _WatchersList extends StatelessWidget {
  final List<ScrobWatcher> watchers;
  final void Function(ScrobWatcher watcher) onOpen;

  const _WatchersList({required this.watchers, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(t.discover.watchedBy, style: theme.textTheme.titleMedium),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final (index, watcher) in watchers.indexed)
                  ListTile(
                    autofocus: index == 0,
                    leading: _Avatar(watcher: watcher, size: 36),
                    title: Text(watcher.displayName),
                    subtitle: watcher.lastWatchedAt == null
                        ? null
                        : Text(formatAbbreviatedDate(watcher.lastWatchedAt!.toIso8601String())),
                    trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                    onTap: () => onOpen(watcher),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
