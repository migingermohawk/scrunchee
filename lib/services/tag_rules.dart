import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../utils/media_label_matcher.dart';
import 'base_shared_preferences_service.dart';
import 'settings_service.dart';
import 'trackers/tracker_settings.dart';

/// What a tag rule does to downloading a title to the device (BACKLOG-AA89).
enum TagRuleDownload {
  allow,
  warn,
  block;

  static TagRuleDownload parse(String? value) =>
      TagRuleDownload.values.firstWhere((v) => v.name == value, orElse: () => TagRuleDownload.allow);
}

/// A tag the person (or the jf-scrunchee plugin) has given a meaning to
/// (BACKLOG-AA89, Feature 63): which Jellyfin tags or Plex labels it matches,
/// what it is called, how its badge looks and what it does to downloads. The
/// app knows nothing about what any tag means: a rule only attaches a few
/// generic behaviours to a tag.
class TagRule {
  final String id;
  final String name;

  /// Any one of these (case-insensitive) makes a title match.
  final List<String> tags;
  final String explanation;
  final String icon;
  final String color;
  final bool showBadge;
  final TagRuleDownload download;

  /// Shown instead of the standard wording when the rule warns about or
  /// blocks a download.
  final String message;

  /// Offers "request a different version" from the badge's sheet (the
  /// replace flow of BACKLOG-X5), until that moves to the request buttons.
  final bool offersReplacement;

  const TagRule({
    required this.id,
    required this.name,
    this.tags = const [],
    this.explanation = '',
    this.icon = 'label',
    this.color = 'blue',
    this.showBadge = true,
    this.download = TagRuleDownload.allow,
    this.message = '',
    this.offersReplacement = false,
  });

  factory TagRule.fromJson(Map<String, dynamic> json) => TagRule(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    tags: (json['tags'] as List? ?? const [])
        .whereType<String>()
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList(),
    explanation: json['explanation'] as String? ?? '',
    icon: json['icon'] as String? ?? 'label',
    color: json['color'] as String? ?? 'blue',
    showBadge: json['showBadge'] as bool? ?? true,
    download: TagRuleDownload.parse(json['download'] as String?),
    message: json['message'] as String? ?? '',
    offersReplacement: json['offersReplacement'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tags': tags,
    'explanation': explanation,
    'icon': icon,
    'color': color,
    'showBadge': showBadge,
    'download': download.name,
    'message': message,
    'offersReplacement': offersReplacement,
  };

  TagRule copyWith({
    String? name,
    List<String>? tags,
    String? explanation,
    String? icon,
    String? color,
    bool? showBadge,
    TagRuleDownload? download,
    String? message,
    bool? offersReplacement,
  }) => TagRule(
    id: id,
    name: name ?? this.name,
    tags: tags ?? this.tags,
    explanation: explanation ?? this.explanation,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    showBadge: showBadge ?? this.showBadge,
    download: download ?? this.download,
    message: message ?? this.message,
    offersReplacement: offersReplacement ?? this.offersReplacement,
  );

  bool matches(List<String>? labels) => tags.any((tag) => MediaLabelMatcher.hasLabel(labels, tag));

  IconData get iconData => TagRuleIcons.byKey(icon);
  Color get colorValue => TagRuleColors.byKey(color);
}

/// The curated icons a rule can use. A fixed set, not free text, because a
/// release build only keeps the icons the code names.
abstract final class TagRuleIcons {
  static const Map<String, IconData> all = {
    'label': Symbols.label_rounded,
    'sell': Symbols.sell_rounded,
    'bookmark': Symbols.bookmark_rounded,
    'flag': Symbols.flag_rounded,
    'star': Symbols.star_rounded,
    'favorite': Symbols.favorite_rounded,
    'verified': Symbols.verified_rounded,
    'new': Symbols.fiber_new_rounded,
    'bolt': Symbols.bolt_rounded,
    'fire': Symbols.local_fire_department_rounded,
    'celebration': Symbols.celebration_rounded,
    'info': Symbols.info_rounded,
    'warning': Symbols.warning_rounded,
    'block': Symbols.block_rounded,
    'lock': Symbols.lock_rounded,
    'visibility': Symbols.visibility_rounded,
    'visibility_off': Symbols.visibility_off_rounded,
    'cloud': Symbols.cloud_rounded,
    'cloud_download': Symbols.cloud_download_rounded,
    'cloud_sync': Symbols.cloud_sync_rounded,
    'download': Symbols.download_rounded,
    'save': Symbols.save_rounded,
    'hard_drive': Symbols.hard_drive_rounded,
    'storage': Symbols.storage_rounded,
    'dns': Symbols.dns_rounded,
    'public': Symbols.public_rounded,
    'language': Symbols.language_rounded,
    'schedule': Symbols.schedule_rounded,
    'movie': Symbols.movie_rounded,
    'tv': Symbols.tv_rounded,
    'theaters': Symbols.theaters_rounded,
    'live_tv': Symbols.live_tv_rounded,
    'music': Symbols.music_note_rounded,
    'headphones': Symbols.headphones_rounded,
    'subtitles': Symbols.subtitles_rounded,
    'hd': Symbols.hd_rounded,
    'sd': Symbols.sd_rounded,
    'high_quality': Symbols.high_quality_rounded,
    'games': Symbols.sports_esports_rounded,
    'books': Symbols.auto_stories_rounded,
    'school': Symbols.school_rounded,
    'child': Symbols.child_care_rounded,
    'family': Symbols.family_restroom_rounded,
    'home': Symbols.home_rounded,
    'person': Symbols.person_rounded,
    'group': Symbols.groups_rounded,
  };

  static IconData byKey(String key) => all[key] ?? Symbols.label_rounded;
}

/// The curated colours a rule can use (the green and light blue of the first
/// two built-in badges are among them).
abstract final class TagRuleColors {
  static const Map<String, Color> all = {
    'green': Colors.green,
    'lightBlue': Colors.lightBlueAccent,
    'blue': Colors.blueAccent,
    'teal': Colors.tealAccent,
    'amber': Colors.amber,
    'orange': Colors.orangeAccent,
    'red': Colors.redAccent,
    'pink': Colors.pinkAccent,
    'purple': Colors.purpleAccent,
    'grey': Colors.blueGrey,
  };

  static Color byKey(String key) => all[key] ?? Colors.blueAccent;
}

/// The result of checking a title against the rules for downloading it.
class TagRuleVerdict {
  final TagRuleDownload policy;

  /// The rule that decided it (the strictest one that matched); null when
  /// nothing matched.
  final TagRule? rule;

  const TagRuleVerdict(this.policy, this.rule);
  static const none = TagRuleVerdict(TagRuleDownload.allow, null);
}

/// Reading the active profile's rules. They are stored as JSON in one setting
/// per profile; the plugin can supply them (then the app's own editor is
/// hidden) and the person can edit them in Settings.
abstract final class TagRules {
  static StringPref prefFor(String? profileId) =>
      profileId == null ? SettingsService.tagRules : SettingsService.tagRulesForProfile(profileId);

  static String? _cachedRaw;
  static List<TagRule> _cachedRules = const [];

  /// Parses a stored value; anything unreadable is no rules.
  static List<TagRule> parse(String raw) {
    if (raw.trim().isEmpty) return const [];
    try {
      final data = jsonDecode(raw);
      if (data is! List) return const [];
      return data.whereType<Map<String, dynamic>>().map(TagRule.fromJson).toList();
    } catch (_) {
      return const [];
    }
  }

  static String encode(List<TagRule> rules) => jsonEncode(rules.map((r) => r.toJson()).toList());

  /// The active profile's rules.
  static List<TagRule> active() {
    final settings = SettingsService.instanceOrNull;
    if (settings == null) return const [];
    final raw = settings.read(prefFor(TrackerSettings.activeProfileId));
    if (raw != _cachedRaw) {
      _cachedRaw = raw;
      _cachedRules = parse(raw);
    }
    return _cachedRules;
  }

  /// Every rule [labels] match.
  static List<TagRule> matching(List<String>? labels, {List<TagRule>? rules}) {
    if (labels == null || labels.isEmpty) return const [];
    return (rules ?? active()).where((r) => r.matches(labels)).toList();
  }

  /// What the rules say about downloading a title with [labels]: block over
  /// warn over allow; the first rule at the strictest level decides.
  static TagRuleVerdict downloadVerdict(List<String>? labels, {List<TagRule>? rules}) {
    final hits = matching(labels, rules: rules);
    for (final level in [TagRuleDownload.block, TagRuleDownload.warn]) {
      final rule = hits.where((r) => r.download == level).firstOrNull;
      if (rule != null) return TagRuleVerdict(level, rule);
    }
    return TagRuleVerdict.none;
  }
}
