enum MediaSourceBadgePosition { topLeft, topRight, middleLeft, middleRight, bottomLeft, bottomRight }

/// Matches Jellyfin `Tags` / Plex `Label` values (unified as `MediaItem.labels`)
/// against user-configured tag names, case-insensitively.
class MediaLabelMatcher {
  MediaLabelMatcher._();

  static bool hasLabel(List<String>? labels, String target) {
    final trimmedTarget = target.trim();
    if (trimmedTarget.isEmpty || labels == null) return false;
    return labels.any((label) => label.trim().toLowerCase() == trimmedTarget.toLowerCase());
  }
}
