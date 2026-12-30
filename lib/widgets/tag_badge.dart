import 'package:flutter/material.dart';

import '../media/media_item.dart';
import '../services/settings_service.dart';
import '../services/tag_rules.dart';
import '../utils/media_label_matcher.dart';
import 'app_icon.dart';

enum TagRuleBadgeSize {
  standard(inset: 6, gap: 4, padding: 4, iconSize: 16),
  compact(inset: 4, gap: 3, padding: 3, iconSize: 12);

  const TagRuleBadgeSize({required this.inset, required this.gap, required this.padding, required this.iconSize});
  final double inset;
  final double gap;
  final double padding;
  final double iconSize;
}

/// Overlay badge(s) on poster and thumbnail cards for the tag rules that
/// match a title (BACKLOG-AA89): each rule's own icon and colour, in the
/// position set in Settings or by the plugin, only while badges are switched
/// on. With no rules there is nothing to show.
class TagRuleBadge extends StatelessWidget {
  final MediaItem item;
  final TagRuleBadgeSize size;

  const TagRuleBadge({super.key, required this.item, this.size = TagRuleBadgeSize.standard});

  /// The rules to show a badge for on [item] (empty if badges are off or
  /// nothing matches) - shared by this widget and by the detail screen's
  /// action row, which draws the same icons outside a poster overlay.
  static List<TagRule> rulesFor(MediaItem item) {
    final settings = SettingsService.instanceOrNull;
    if (settings == null || !settings.read(SettingsService.showMediaSourceBadges)) return const [];
    return TagRules.matching(item.labels).where((r) => r.showBadge).toList();
  }

  @override
  Widget build(BuildContext context) {
    final rules = rulesFor(item);
    if (rules.isEmpty) return const SizedBox.shrink();

    // Non-null: rulesFor() above only returns non-empty when the settings
    // singleton is already initialized.
    final position = SettingsService.instanceOrNull!.read(SettingsService.mediaSourceBadgePosition);
    return Positioned.fill(
      child: Align(
        alignment: _alignmentFor(position),
        child: Padding(
          padding: EdgeInsets.all(size.inset),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, rule) in rules.indexed) ...[if (i > 0) SizedBox(width: size.gap), _badgeCircle(rule)],
            ],
          ),
        ),
      ),
    );
  }

  Alignment _alignmentFor(MediaSourceBadgePosition position) => switch (position) {
    MediaSourceBadgePosition.topLeft => Alignment.topLeft,
    MediaSourceBadgePosition.topRight => Alignment.topRight,
    MediaSourceBadgePosition.middleLeft => Alignment.centerLeft,
    MediaSourceBadgePosition.middleRight => Alignment.centerRight,
    MediaSourceBadgePosition.bottomLeft => Alignment.bottomLeft,
    MediaSourceBadgePosition.bottomRight => Alignment.bottomRight,
  };

  Widget _badgeCircle(TagRule rule) {
    return Container(
      padding: EdgeInsets.all(size.padding),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), shape: BoxShape.circle),
      child: AppIcon(rule.iconData, fill: 1, size: size.iconSize, color: rule.colorValue),
    );
  }
}
