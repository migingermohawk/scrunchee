import 'package:flutter/material.dart';

import '../focus/focus_ring.dart';

import 'package:provider/provider.dart';

import '../profiles/active_profile_provider.dart';
import '../theme/mono_tokens.dart';
import 'app_icon.dart';
import 'plugin_gated_setting.dart';
import 'settings_builder.dart';
import 'settings_target.dart';

/// The heading of a section of settings, with an optional [description] under it that says
/// what the section is for (user, 2026-10-25: "descriptions should be at the start of each
/// section"). Spacing is deliberately roomier than before: settings felt too close together.
class SettingsSectionHeader extends StatelessWidget {
  final String title;
  final String? description;

  const SettingsSectionHeader(this.title, {this.description, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = tokens(context).textMuted;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 28, 16, description == null ? 8 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(color: muted, fontWeight: FontWeight.w600),
          ),
          if (description != null) ...[
            const SizedBox(height: 4),
            Text(description!, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
          ],
        ],
      ),
    );
  }
}

/// M3E grouped list section: each child gets its own rounded surface card —
/// large radii on the section's outer corners, small radii between adjacent
/// items, hairline gaps — with an optional [SettingsSectionHeader] above.
///
/// Corner shapes are computed from the child list index, so conditional tiles
/// MUST be excluded with `if (...)` at list-build time. A child that renders
/// `SizedBox.shrink()` still occupies a corner slot and corrupts the group's
/// shape; hoist its condition (or wrap the whole group in a SettingsBuilder).
///
/// Each item is a shaped [Material] so the tiles' native ink focus/hover
/// highlight paints clipped inside the card — that is the d-pad focus visual
/// (background focus). The group adds no [Focus] nodes of its own; traversal
/// order and externally-owned tile focus nodes are untouched.
class SettingsGroup extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  const SettingsGroup({
    super.key,
    this.title,
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
  });

  BorderRadius _radiusFor(int i, MonoTokens t) {
    return BorderRadius.vertical(
      top: Radius.circular(i == 0 ? t.radiusLg : t.radiusXs),
      bottom: Radius.circular(i == children.length - 1 ? t.radiusLg : t.radiusXs),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = tokens(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: .start,
      children: [
        if (title != null) SettingsSectionHeader(title!),
        Padding(
          padding: margin,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: t.groupGap),
                Material(
                  color: t.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(borderRadius: _radiusFor(i, t)),
                  // The tile's own default ink focusColor (this class's own
                  // doc: "that is the d-pad focus visual") was whatever the
                  // ambient Theme.focusColor happened to be — Material's own
                  // near-invisible default (2026-09-12 feedback: "too dim").
                  // Themed here rather than passed per-tile since every
                  // SettingSwitchTile/SettingNavigationTile/etc already
                  // relies on that ambient fallback rather than a param of
                  // their own.
                  // Feature 75: focus is the accent ring (drawn inside the row's rounded edge), the
                  // same look as posters and chips, instead of a tinted wash.
                  child: FocusRingRow(
                    borderRadius: _radiusFor(i, t),
                    child: SettingsTargetMarker(
                      borderRadius: _radiusFor(i, t),
                      child: Theme(
                        data: theme.copyWith(
                          // Built from the outer theme, so the ring row's "no focus wash" is restated here.
                          focusColor: Colors.transparent,
                          // Roomier rows (user, 2026-10-25: settings were "way too close together").
                          listTileTheme: theme.listTileTheme.copyWith(minVerticalPadding: 12),
                        ),
                        child: children[i],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A section of settings: a heading, a description of what the section is for, and its rows.
///
/// **A row the plugin manages is left out, and a section with no visible row is not drawn at
/// all** (user, 2026-10-26: "if all options in a section are hidden then the section is
/// hidden"). Only [PluginGatedSetting] rows can hide, so they are the ones this checks; plain
/// `if` conditions are still decided when the list is built. Hidden rows are removed before the
/// group is laid out, so the corner shapes of the remaining rows stay right.
class SettingsSection extends StatelessWidget {
  final String? title;
  final String? description;
  final List<Widget> children;

  const SettingsSection({super.key, this.title, this.description, required this.children});

  Widget _content(BuildContext context, List<Widget> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) SettingsSectionHeader(title!, description: description),
        SettingsGroup(children: rows),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!children.any((c) => c is PluginGatedSetting)) return _content(context, children);
    final profileId = context.read<ActiveProfileProvider>().activeId;
    List<Widget> unwrap(BuildContext c, {required bool dropHidden}) => [
      for (final child in children)
        if (child is! PluginGatedSetting)
          child
        else if (!(dropHidden && profileId != null && PluginGatedSetting.isHiddenFor(profileId, child.fieldName)))
          child.builder(c),
    ];
    if (profileId == null) return _content(context, unwrap(context, dropHidden: false));
    return SettingsBuilder(
      prefs: PluginGatedSetting.watchedPrefs(profileId),
      builder: (c) => _content(c, unwrap(c, dropHidden: true)),
    );
  }
}

/// A switch in a section of its own, and the options that only matter while it is on in a second section
/// underneath it (user, 2026-10-31: options that appear straight under a switch belong in their own
/// section). The second section, header included, is not shown while the switch is off, or while every
/// option is hidden (for example managed by the plugin).
class SwitchWithOptions extends StatelessWidget {
  final String title;
  final String? description;

  /// The switch row, or a [PluginGatedSetting] around it.
  final Widget switchRow;

  /// Whether the switch is on, so the options are shown.
  final bool optionsVisible;
  final String optionsTitle;
  final String? optionsDescription;
  final List<Widget> options;

  const SwitchWithOptions({
    super.key,
    required this.title,
    this.description,
    required this.switchRow,
    required this.optionsVisible,
    required this.optionsTitle,
    this.optionsDescription,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SettingsSection(title: title, description: description, children: [switchRow]),
        SettingsSection(
          title: optionsTitle,
          description: optionsDescription,
          children: [if (optionsVisible) ...options],
        ),
      ],
    );
  }
}
