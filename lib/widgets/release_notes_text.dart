import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'app_icon.dart';

/// Renders release notes in the lightweight structured convention this
/// project's own releases use going forward — bold `**Category**` lines as
/// top-level section headings (e.g. "Trakt", "UI", "Seerr" — whatever the
/// release actually touched), `### Sub Heading` lines as a second level
/// under a category (2026-09-02 follow-up: "New"/"Fixed" sub-sections
/// within a category), `- item` lines as bullets — matching how upstream
/// Plezy's own GitHub release notes are formatted (2026-09-01 follow-up:
/// "formatted the same way as the plezy notes"). Not a general-purpose
/// Markdown renderer: no images, tables, code blocks, or nested lists,
/// since Plezy's own notes don't use any of those either — a real
/// dependency for that wasn't worth pulling in for these few constructs.
///
/// Any line that doesn't match one of the above (including this project's
/// own older, plain-prose release notes, written before this convention)
/// falls back to a plain paragraph — old and new releases both render
/// sensibly, nothing crashes on unrecognized input.
class ReleaseNotesText extends StatelessWidget {
  final String notes;

  const ReleaseNotesText(this.notes, {super.key});

  static final _headingPattern = RegExp(r'^\*\*(.+)\*\*$');
  static final _subHeadingPattern = RegExp(r'^###\s+(.+)$');
  static final _bulletPattern = RegExp(r'^[-*]\s+(.+)$');
  // Markdown links (Plezy's notes use `[#1234](url)` inline references) —
  // shown as plain text rather than made tappable; a real link needs a
  // RichText/TextSpan per bullet, not justified for how rarely this
  // project's own notes would actually link out.
  static final _linkPattern = RegExp(r'\[([^\]]+)\]\([^)]+\)');

  String _stripLinks(String text) => text.replaceAllMapped(_linkPattern, (m) => m.group(1)!);

  // Keyword-matched rather than an exact-name map, since headings are
  // written freehand per release (e.g. "Trakt Recommendations" vs. "Trakt").
  // Uses this app's own bundled Material Symbols font (via [AppIcon]) rather
  // than emoji, so it renders identically everywhere instead of depending on
  // whatever emoji font (or lack of one) the OS happens to provide.
  static const _headingIcons = <String, IconData>{
    'fix': Symbols.build_rounded,
    'bug': Symbols.build_rounded,
    'new': Symbols.auto_awesome_rounded,
    'feature': Symbols.auto_awesome_rounded,
    'playback': Symbols.play_circle_rounded,
    'player': Symbols.play_circle_rounded,
    'subtitle': Symbols.subtitles_rounded,
    'ui': Symbols.palette_rounded,
    'design': Symbols.palette_rounded,
    'theme': Symbols.palette_rounded,
    'performance': Symbols.speed_rounded,
    'security': Symbols.lock_rounded,
    'auth': Symbols.lock_rounded,
    'trakt': Symbols.movie_rounded,
    'scrob': Symbols.star_rounded,
    'rating': Symbols.star_rounded,
    'comment': Symbols.chat_bubble_rounded,
    'friend': Symbols.group_rounded,
    'social': Symbols.group_rounded,
    'profile': Symbols.person_rounded,
    'download': Symbols.download_rounded,
    'update': Symbols.system_update_rounded,
    'discover': Symbols.explore_rounded,
    'search': Symbols.search_rounded,
    'request': Symbols.add_task_rounded,
    'seerr': Symbols.add_task_rounded,
    'librar': Symbols.video_library_rounded,
    'home': Symbols.home_rounded,
    'send to': Symbols.cast_rounded,
    'remote': Symbols.cast_rounded,
    'setting': Symbols.settings_rounded,
    'plugin': Symbols.extension_rounded,
    'sync': Symbols.sync_rounded,
    'backup': Symbols.backup_rounded,
    'notification': Symbols.notifications_rounded,
    'season': Symbols.celebration_rounded,
    'artwork': Symbols.image_rounded,
    'image': Symbols.image_rounded,
    'windows': Symbols.desktop_windows_rounded,
    'tv': Symbols.tv_rounded,
    'android': Symbols.android_rounded,
    'app': Symbols.smartphone_rounded,
  };

  /// Shown before a top-level heading that matches none of the words above, so every
  /// area heading carries an icon (user request, 2026-10-25).
  static const _fallbackHeadingIcon = Symbols.label_rounded;

  /// Short, ambiguous keywords must be a whole word (a plural "s" is allowed): "ui" must
  /// not match "Build" or "Quick", nor "app" match "Apple". Every other keyword matches
  /// the start of a word, so "Downloads" finds `download` and "Fixed" finds `fix`.
  static const _wholeWordKeys = {'ui', 'tv', 'app'};

  IconData? _iconForHeading(String heading, {bool fallback = false}) {
    final lower = heading.toLowerCase();
    for (final entry in _headingIcons.entries) {
      final key = RegExp.escape(entry.key);
      final pattern = _wholeWordKeys.contains(entry.key) ? RegExp('\\b${key}s?\\b') : RegExp('\\b$key');
      if (pattern.hasMatch(lower)) return entry.value;
    }
    return fallback ? _fallbackHeadingIcon : null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final children = <Widget>[];

    for (final rawLine in notes.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final heading = _headingPattern.firstMatch(line);
      if (heading != null) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 16));
        final headingText = _stripLinks(heading.group(1)!);
        final icon = _iconForHeading(headingText, fallback: true);
        final headingStyle = theme.textTheme.titleSmall?.copyWith(fontWeight: .w700);
        children.add(
          icon == null
              ? Text(headingText, style: headingStyle)
              : Row(
                  mainAxisSize: .min,
                  children: [
                    AppIcon(icon, size: 18, color: theme.colorScheme.primary),
                    const SizedBox(width: 6),
                    Flexible(child: Text(headingText, style: headingStyle)),
                  ],
                ),
        );
        children.add(const SizedBox(height: 4));
        continue;
      }

      final subHeading = _subHeadingPattern.firstMatch(line);
      if (subHeading != null) {
        if (children.isNotEmpty) children.add(const SizedBox(height: 8));
        final subHeadingText = _stripLinks(subHeading.group(1)!);
        final icon = _iconForHeading(subHeadingText);
        final subHeadingStyle = theme.textTheme.labelLarge?.copyWith(
          fontWeight: .w700,
          color: theme.colorScheme.onSurfaceVariant,
        );
        children.add(
          icon == null
              ? Text(subHeadingText, style: subHeadingStyle)
              : Row(
                  mainAxisSize: .min,
                  children: [
                    AppIcon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 5),
                    Flexible(child: Text(subHeadingText, style: subHeadingStyle)),
                  ],
                ),
        );
        children.add(const SizedBox(height: 4));
        continue;
      }

      final bullet = _bulletPattern.firstMatch(line);
      if (bullet != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: .start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 10),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                Expanded(child: Text(_stripLinks(bullet.group(1)!), style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
        );
        continue;
      }

      // Fallback for anything else — plain-prose older notes, or a stray
      // unformatted line.
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_stripLinks(line), style: theme.textTheme.bodyLarge),
        ),
      );
    }

    return Column(crossAxisAlignment: .start, children: children);
  }
}
