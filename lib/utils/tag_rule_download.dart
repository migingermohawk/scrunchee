import 'package:flutter/material.dart';

import '../i18n/strings.g.dart';
import '../media/media_item.dart';
import '../services/tag_rules.dart';
import 'dialogs.dart';
import 'snackbar_helper.dart';

/// BACKLOG-AA89: asks before downloading a title whose tag rule says to warn,
/// and refuses (with the rule's message) when it says to block. Returns true
/// when the download may go ahead.
Future<bool> confirmTagRuleDownload(BuildContext context, MediaItem item, {List<TagRule>? rules}) async {
  final verdict = TagRules.downloadVerdict(item.labels, rules: rules);
  final rule = verdict.rule;
  if (rule == null || verdict.policy == TagRuleDownload.allow) return true;
  final message = rule.message.trim().isNotEmpty ? rule.message.trim() : t.downloads.tagRuleBlocked(name: rule.name);
  if (verdict.policy == TagRuleDownload.block) {
    showErrorSnackBar(context, message);
    return false;
  }
  return showConfirmDialog(
    context,
    title: t.downloads.tagRuleWarnTitle,
    message: rule.message.trim().isNotEmpty ? rule.message.trim() : t.downloads.tagRuleWarnMessage(name: rule.name),
    confirmText: t.downloads.tagRuleWarnConfirm,
  );
}

/// The titles of a list (collection, playlist) that may be downloaded after
/// the tag rules have had their say. Tells the person how many are blocked
/// and which, notes any that only warn, and lets them continue with the rest
/// or cancel. Null means cancel (or nothing left to download).
Future<List<MediaItem>?> filterTagRuleDownloads(
  BuildContext context,
  List<MediaItem> items, {
  List<TagRule>? rules,
}) async {
  final blocked = <MediaItem>[];
  final warned = <MediaItem>[];
  for (final item in items) {
    switch (TagRules.downloadVerdict(item.labels, rules: rules).policy) {
      case TagRuleDownload.block:
        blocked.add(item);
      case TagRuleDownload.warn:
        warned.add(item);
      case TagRuleDownload.allow:
        break;
    }
  }
  if (blocked.isEmpty && warned.isEmpty) return items;

  String names(List<MediaItem> list) {
    const shown = 6;
    final titles = list.take(shown).map((i) => i.displayTitle).join(', ');
    return list.length > shown ? '$titles ${t.downloads.tagRuleAndMore(count: list.length - shown)}' : titles;
  }

  final remaining = items.where((i) => !blocked.contains(i)).toList();
  final lines = <String>[
    if (blocked.isNotEmpty)
      t.downloads.tagRuleBulkBlocked(blocked: blocked.length, total: items.length, names: names(blocked)),
    if (warned.isNotEmpty) t.downloads.tagRuleBulkWarned(count: warned.length, names: names(warned)),
    if (blocked.isNotEmpty) t.downloads.tagRuleAskAdmin,
  ];

  if (remaining.isEmpty) {
    // Nothing left to download: just say why.
    await showConfirmDialog(
      context,
      title: t.downloads.tagRuleBulkTitle,
      message: lines.join('\n\n'),
      confirmText: t.common.ok,
      cancelText: t.common.close,
    );
    return null;
  }
  final proceed = await showConfirmDialog(
    context,
    title: t.downloads.tagRuleBulkTitle,
    message: lines.join('\n\n'),
    confirmText: t.downloads.tagRuleContinueWithRest,
  );
  return proceed ? remaining : null;
}
