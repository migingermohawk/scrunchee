import 'dart:async';

import '../../focus/focusable_text_field.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../profiles/active_profile_provider.dart';
import '../../services/scrunch_sync_service.dart';
import '../../services/settings_service.dart';
import '../../services/tag_rules.dart';
import '../../utils/media_label_matcher.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_popup.dart';
import '../../widgets/dialog_action_button.dart';
import '../../widgets/plugin_gated_setting.dart';
import '../../widgets/setting_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';
import 'settings_utils.dart';
import '../../focus/focus_ring.dart';

/// BACKLOG-AA89 (Feature 63): the person's own tag rules, and whether and
/// where badges show on posters. Hidden where the jf-scrunchee plugin
/// supplies the rules or the badge settings.
class TagRulesSettingsScreen extends StatelessWidget {
  const TagRulesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profileId = context.watch<ActiveProfileProvider>().activeId;
    return SettingsPage(
      title: Text(t.settings.tagRules),
      children: [
        // The badges switch in its own section, and where they sit in a second one while it is on.
        SettingsBuilder(
          prefs: [SettingsService.showMediaSourceBadges],
          builder: (context) => SwitchWithOptions(
            title: t.settings.badgesSection,
            description: t.settings.badgesSectionDescription,
            switchRow: PluginGatedSetting(
              fieldName: ScrunchManagedField.mediaSourceBadges,
              builder: (context) => SettingSwitchTile(
                pref: SettingsService.showMediaSourceBadges,
                icon: Symbols.new_releases_rounded,
                title: t.settings.showBadges,
              ),
            ),
            optionsVisible: context.settingsRead(SettingsService.showMediaSourceBadges),
            optionsTitle: t.settings.badgePositionSection,
            optionsDescription: t.settings.badgePositionSectionDescription,
            options: [
              PluginGatedSetting(
                fieldName: ScrunchManagedField.mediaSourceBadges,
                builder: (context) => SettingSelectionTile<MediaSourceBadgePosition, MediaSourceBadgePosition>(
                  pref: SettingsService.mediaSourceBadgePosition,
                  icon: Symbols.pin_drop_rounded,
                  title: t.settings.badgePosition,
                  subtitleBuilder: _positionLabel,
                  options: [
                    for (final p in MediaSourceBadgePosition.values) DialogOption(value: p, title: _positionLabel(p)),
                  ],
                  decode: (v) => v,
                  encode: (v) => v,
                ),
              ),
            ],
          ),
        ),
        _RulesGroup(profileId: profileId),
      ],
    );
  }

  static String _positionLabel(MediaSourceBadgePosition p) => switch (p) {
    MediaSourceBadgePosition.topLeft => t.settings.badgePositionTopLeft,
    MediaSourceBadgePosition.topRight => t.settings.badgePositionTopRight,
    MediaSourceBadgePosition.middleLeft => t.settings.badgePositionMiddleLeft,
    MediaSourceBadgePosition.middleRight => t.settings.badgePositionMiddleRight,
    MediaSourceBadgePosition.bottomLeft => t.settings.badgePositionBottomLeft,
    MediaSourceBadgePosition.bottomRight => t.settings.badgePositionBottomRight,
  };
}

class _RulesGroup extends StatelessWidget {
  final String? profileId;
  const _RulesGroup({required this.profileId});

  @override
  Widget build(BuildContext context) {
    final pref = TagRules.prefFor(profileId);
    return PluginGatedSetting(
      fieldName: ScrunchManagedField.tagRules,
      builder: (context) => SettingValueBuilder<String>(
        pref: pref,
        builder: (context, raw, _) {
          final rules = TagRules.parse(raw);
          return SettingsGroup(
            title: t.settings.tagRules,
            children: [
              for (final rule in rules)
                ListTile(
                  leading: AppIcon(rule.iconData, fill: 1, color: rule.colorValue),
                  title: Text(rule.name),
                  subtitle: Text('${rule.tags.join(', ')} · ${_downloadLabel(rule.download)}'),
                  trailing: const AppIcon(Symbols.chevron_right_rounded, fill: 1),
                  onTap: () => unawaited(_edit(context, pref, rules, rule)),
                ),
              if (rules.isEmpty)
                ListTile(leading: const AppIcon(Symbols.info_rounded, fill: 1), title: Text(t.settings.tagRulesEmpty)),
              ListTile(
                leading: const AppIcon(Symbols.add_rounded, fill: 1),
                title: Text(t.settings.addTagRule),
                onTap: () => unawaited(_edit(context, pref, rules, null)),
              ),
            ],
          );
        },
      ),
    );
  }

  static String _downloadLabel(TagRuleDownload d) => switch (d) {
    TagRuleDownload.allow => t.settings.tagRuleDownloadAllow,
    TagRuleDownload.warn => t.settings.tagRuleDownloadWarn,
    TagRuleDownload.block => t.settings.tagRuleDownloadBlock,
  };

  Future<void> _edit(BuildContext context, pref, List<TagRule> rules, TagRule? existing) async {
    final result = await showTagRuleEditor(context, existing);
    if (result == null) return;
    final updated = [...rules];
    final index = existing == null ? -1 : updated.indexWhere((r) => r.id == existing.id);
    if (result.deleted) {
      if (index >= 0) updated.removeAt(index);
    } else if (index >= 0) {
      updated[index] = result.rule!;
    } else {
      updated.add(result.rule!);
    }
    await SettingsService.instance.write(pref, TagRules.encode(updated));
  }
}

class TagRuleEditorResult {
  final TagRule? rule;
  final bool deleted;
  const TagRuleEditorResult.saved(TagRule this.rule) : deleted = false;
  const TagRuleEditorResult.deleted() : rule = null, deleted = true;
}

/// The dialog for adding or changing one rule. Null when cancelled.
Future<TagRuleEditorResult?> showTagRuleEditor(BuildContext context, TagRule? existing) {
  final nameController = TextEditingController(text: existing?.name ?? '');
  final tagsController = TextEditingController(text: existing?.tags.join(', ') ?? '');
  final explanationController = TextEditingController(text: existing?.explanation ?? '');
  final messageController = TextEditingController(text: existing?.message ?? '');
  var icon = existing?.icon ?? 'label';
  var color = existing?.color ?? 'blue';
  var showBadge = existing?.showBadge ?? true;
  var download = existing?.download ?? TagRuleDownload.allow;
  var offersReplacement = existing?.offersReplacement ?? false;
  String? error;

  return showAppPopup<TagRuleEditorResult>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) {
        final theme = Theme.of(context);
        return AppPopupContent(
          title: Text(existing == null ? t.settings.addTagRule : t.settings.editTagRule),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FocusableTextField(
                  controller: nameController,
                  onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
                  onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
                  decoration: InputDecoration(labelText: t.settings.tagRuleName, hintText: t.settings.tagRuleNameHint),
                ),
                const SizedBox(height: 12),
                FocusableTextField(
                  controller: tagsController,
                  onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
                  onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
                  decoration: InputDecoration(labelText: t.settings.tagRuleTags, hintText: t.settings.tagRuleTagsHint),
                ),
                const SizedBox(height: 12),
                FocusableTextField(
                  controller: explanationController,
                  onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
                  onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
                  maxLines: 2,
                  decoration: InputDecoration(labelText: t.settings.tagRuleExplanation),
                ),
                const SizedBox(height: 16),
                Text(t.settings.tagRuleIcon, style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final entry in TagRuleIcons.all.entries)
                      IconButton(
                        tooltip: entry.key,
                        isSelected: icon == entry.key,
                        onPressed: () => setState(() => icon = entry.key),
                        icon: AppIcon(entry.value, fill: icon == entry.key ? 1 : 0),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(t.settings.tagRuleColor, style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in TagRuleColors.all.entries)
                      InkWell(
                        onTap: () => setState(() => color = entry.key),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: entry.value,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: color == entry.key ? theme.colorScheme.onSurface : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                FocusRingRow(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t.settings.tagRuleShowBadge),
                    value: showBadge,
                    onChanged: (v) => setState(() => showBadge = v),
                  ),
                ),
                DropdownButtonFormField<TagRuleDownload>(
                  initialValue: download,
                  decoration: InputDecoration(labelText: t.settings.tagRuleDownload),
                  items: [
                    for (final d in TagRuleDownload.values)
                      DropdownMenuItem(value: d, child: Text(_RulesGroup._downloadLabel(d))),
                  ],
                  onChanged: (v) => setState(() => download = v ?? TagRuleDownload.allow),
                ),
                if (download != TagRuleDownload.allow) ...[
                  const SizedBox(height: 12),
                  FocusableTextField(
                    controller: messageController,
                    onNavigateDown: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.down),
                    onNavigateUp: () => FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.up),
                    maxLines: 2,
                    decoration: InputDecoration(labelText: t.settings.tagRuleMessage),
                  ),
                ],
                FocusRingRow(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t.settings.tagRuleOffersReplacement),
                    subtitle: Text(t.settings.tagRuleOffersReplacementDescription),
                    value: offersReplacement,
                    onChanged: (v) => setState(() => offersReplacement = v),
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
                  ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              DialogActionButton(
                onPressed: () => Navigator.pop(dialogContext, const TagRuleEditorResult.deleted()),
                label: t.settings.tagRuleDelete,
              ),
            DialogActionButton(onPressed: () => Navigator.pop(dialogContext), label: t.common.cancel),
            DialogActionButton(
              isPrimary: true,
              label: t.common.save,
              onPressed: () {
                final tags = tagsController.text
                    .split(',')
                    .map((tag) => tag.trim())
                    .where((tag) => tag.isNotEmpty)
                    .toList();
                if (nameController.text.trim().isEmpty || tags.isEmpty) {
                  setState(() => error = t.settings.tagRuleNeedsNameAndTag);
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  TagRuleEditorResult.saved(
                    TagRule(
                      id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                      name: nameController.text.trim(),
                      tags: tags,
                      explanation: explanationController.text.trim(),
                      icon: icon,
                      color: color,
                      showBadge: showBadge,
                      download: download,
                      message: messageController.text.trim(),
                      offersReplacement: offersReplacement,
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    ),
  );
}
