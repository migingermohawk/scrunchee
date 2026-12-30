import 'package:flutter/material.dart';

import '../theme/mono_tokens.dart';
import 'centred_sliver.dart';
import 'focused_scroll_scaffold.dart';

/// Standard scaffold for settings pages made of ordinary list rows.
class SettingsPage extends StatelessWidget {
  final Widget title;

  /// What this screen is for, in one line, shown under the title (user, 2026-10-25).
  final String? description;
  final List<Widget>? children;

  /// A sliver that stays under the title while the rows scroll.
  final Widget? pinnedHeader;
  final List<Widget>? slivers;
  final List<Widget>? actions;
  final EdgeInsetsGeometry? padding;
  final bool pinned;
  final bool automaticallyImplyLeading;
  final VoidCallback? onBackPressed;

  const SettingsPage({
    super.key,
    required this.title,
    this.description,
    required List<Widget> this.children,
    this.pinnedHeader,
    this.actions,
    this.padding,
    this.pinned = true,
    this.automaticallyImplyLeading = true,
    this.onBackPressed,
  }) : slivers = null;

  const SettingsPage.slivers({
    super.key,
    required this.title,
    required List<Widget> this.slivers,
    this.actions,
    this.pinned = true,
    this.automaticallyImplyLeading = true,
    this.onBackPressed,
  }) : children = null,
       pinnedHeader = null,
       description = null,
       padding = null;

  @override
  Widget build(BuildContext context) {
    final pageSlivers = slivers ?? [_buildListSliver(context)];
    return FocusedScrollScaffold(
      title: title,
      actions: actions,
      pinned: pinned,
      automaticallyImplyLeading: automaticallyImplyLeading,
      onBackPressed: onBackPressed,
      maxContentWidth: settingsMaxContentWidth,
      pinnedHeader: pinnedHeader,
      slivers: pageSlivers,
    );
  }

  Widget _buildListSliver(BuildContext context) {
    final intro = description;
    final list = SliverList(
      delegate: SliverChildListDelegate([
        if (intro != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              intro,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: tokens(context).textMuted),
            ),
          ),
        ...children!,
      ]),
    );
    final pagePadding = padding;
    if (pagePadding == null) return list;
    return SliverPadding(padding: pagePadding, sliver: list);
  }
}
