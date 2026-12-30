import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../focus/dpad_navigator.dart';
import '../focus/focus_ring.dart';
import '../focus/focusable_button.dart';
import '../focus/focus_theme.dart';
import '../focus/input_mode_tracker.dart';
import '../i18n/strings.g.dart';
import '../models/comments/unified_comment.dart';
import '../utils/formatters.dart';
import 'app_icon.dart';
import 'avatar_image.dart';
import 'bottom_sheet_header.dart';
import 'comment_source_badge.dart';
import 'overlay_sheet.dart';

/// What a comment card or sheet shows, whichever service the comment came from
/// (E7 review: comments were drawn four ways, with three sheets). Callers map
/// their own comment type onto this.
class CommentView {
  const CommentView({
    required this.heading,
    required this.content,
    this.avatarUrl,
    this.leading,
    this.aboutTitle,
    this.ratingLabel,
    this.source,
    this.isFriend = false,
    this.isSpoiler = false,
    this.createdAt,
    this.agoLabel,
  });

  /// The author's name, or the title when every comment is by the same person (a profile).
  final String heading;
  final String content;
  final String? avatarUrl;

  /// Shown instead of the avatar in a row (a profile shows the title's poster).
  final Widget? leading;

  /// "On <title>", for a comment shown away from its title.
  final String? aboutTitle;
  final String? ratingLabel;

  /// The source badge; null hides it (one source only, so it says nothing).
  final CommentSource? source;
  final bool isFriend;
  final bool isSpoiler;
  final DateTime? createdAt;

  /// A relative time ("2 h ago") shown instead of the date.
  final String? agoLabel;
}

/// One comment, in a rail ([CommentCard.rail]: a fixed-size card) or a list
/// ([CommentCard.row]: full width). Taps and focus belong to the caller.
class CommentCard extends StatelessWidget {
  const CommentCard.rail(this.comment, {super.key, required double this.width, required double this.height})
    : _rail = true,
      maxLines = 4;

  const CommentCard.row(this.comment, {super.key, this.maxLines = 3}) : _rail = false, width = null, height = null;

  final CommentView comment;
  final double? width;
  final double? height;
  final int maxLines;
  final bool _rail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = _Heading(comment: comment, style: _rail ? theme.textTheme.labelLarge : theme.textTheme.titleSmall);
    final meta = _MetaLine(comment: comment);
    final content = _Content(
      comment: comment,
      maxLines: maxLines,
      style: _rail ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium,
    );

    if (_rail) {
      return Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(12),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            Row(
              children: [
                CommentAvatar(url: comment.avatarUrl, diameter: 28),
                const SizedBox(width: 8),
                Expanded(child: heading),
              ],
            ),
            const SizedBox(height: 4),
            meta,
            const SizedBox(height: 6),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Row(
      crossAxisAlignment: .start,
      children: [
        comment.leading ?? CommentAvatar(url: comment.avatarUrl, diameter: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: .start,
            children: [heading, const SizedBox(height: 2), meta, const SizedBox(height: 6), content],
          ),
        ),
      ],
    );
  }
}

/// A commenter's picture, or a person icon when there is none or it fails to
/// load (UI-10): the picture is drawn over the icon, so the icon shows while
/// it loads and stays if it never does.
class CommentAvatar extends StatelessWidget {
  const CommentAvatar({super.key, required this.url, required this.diameter});

  final String? url;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = this.url;
    return CircleAvatar(
      radius: diameter / 2,
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      foregroundImage: url != null ? avatarImageProvider(context, url, diameter: diameter) : null,
      onForegroundImageError: url != null ? (_, _) {} : null,
      child: AppIcon(Symbols.person_rounded, size: diameter * 0.55),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.comment, required this.style});

  final CommentView comment;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            comment.heading,
            style: style?.copyWith(fontWeight: .w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (comment.ratingLabel != null) ...[
          const SizedBox(width: 4),
          Icon(Symbols.star_rounded, fill: 1, size: 14, color: Colors.amber.shade700),
          const SizedBox(width: 2),
          Text(comment.ratingLabel!, style: theme.textTheme.labelMedium),
        ],
      ],
    );
  }
}

/// Date (or "… ago"), the title it's about, and the source and friend badges, on one line.
class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.comment});

  final CommentView comment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final when =
        comment.agoLabel ??
        (comment.createdAt != null ? formatAbbreviatedDate(comment.createdAt!.toIso8601String()) : null);
    final text = [
      if (comment.aboutTitle != null && comment.aboutTitle!.isNotEmpty) t.social.onTitle(title: comment.aboutTitle!),
      ?when,
    ].join(' · ');
    return Row(
      children: [
        if (text.isNotEmpty)
          Flexible(
            child: Text(text, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        if (comment.source != null) ...[const SizedBox(width: 6), CommentSourceBadge(source: comment.source!)],
        if (comment.isFriend) ...[const SizedBox(width: 6), const FriendBadge()],
      ],
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.comment, required this.maxLines, required this.style});

  final CommentView comment;
  final int maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (comment.isSpoiler) {
      return Row(
        crossAxisAlignment: .start,
        children: [
          Icon(Symbols.visibility_off_rounded, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              spoilerHint(context),
              style: style?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
            ),
          ),
        ],
      );
    }
    return Text(comment.content, style: style, maxLines: maxLines, overflow: TextOverflow.ellipsis);
  }
}

/// The hidden-spoiler line: "tap to reveal" for touch and mouse, "select to
/// reveal" for a remote or keyboard (UI-10).
String spoilerHint(BuildContext context) =>
    InputModeTracker.isKeyboardMode(context) ? t.trakt.spoilerWarningSelect : t.trakt.spoilerWarning;

/// "Friend", on a comment by someone the viewer follows.
class FriendBadge extends StatelessWidget {
  const FriendBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: .min,
        children: [
          Icon(Symbols.people_rounded, fill: 1, size: 12, color: theme.colorScheme.primary),
          const SizedBox(width: 3),
          Text(
            t.trakt.friendBadge,
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: .w600),
          ),
        ],
      ),
    );
  }
}

/// The one comment sheet: who, when, the rating and badges, the comment (a
/// spoiler is hidden until asked for), then what this kind of comment adds
/// ([extras]: Trakt's likes and replies, a friend's "Open title").
class CommentSheet extends StatefulWidget {
  const CommentSheet({super.key, required this.comment, this.headerAction, this.extras = const []});

  final CommentView comment;

  /// An action in the sheet's header (deleting your own Trakt comment).
  final Widget? headerAction;
  final List<Widget> extras;

  @override
  State<CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<CommentSheet> {
  bool _spoilerRevealed = false;

  /// The comment text: focus starts here on TV (or with a keyboard), Up and
  /// Down scroll it, and the accent ring shows it (UI-01).
  final _textFocusNode = FocusNode(debugLabel: 'CommentSheetText');
  final _spoilerFocusNode = FocusNode(debugLabel: 'CommentSheetSpoiler');
  final _scrollController = ScrollController();

  /// Moving focus onto the text (Down from the header, Up from a button
  /// under it) keeps the scroll position, so a long comment doesn't jump to
  /// its end or back to its start; everything else scrolls into view as usual.
  late final _traversalPolicy = ReadingOrderTraversalPolicy(requestFocusCallback: _requestTraversalFocus);

  bool _preferredFocusSet = false;

  bool get _spoilerHidden => widget.comment.isSpoiler && !_spoilerRevealed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_preferredFocusSet) {
      _preferredFocusSet = true;
      OverlaySheetController.maybeOf(context)?.preferInitialFocus(_spoilerHidden ? _spoilerFocusNode : _textFocusNode);
    }
  }

  @override
  void dispose() {
    _textFocusNode.dispose();
    _spoilerFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _revealSpoiler() {
    setState(() => _spoilerRevealed = true);
    if (!InputModeTracker.isKeyboardMode(context)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _textFocusNode.requestFocus();
    });
  }

  void _requestTraversalFocus(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    if (node != _textFocusNode) {
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        node,
        alignmentPolicy: alignmentPolicy,
        alignment: alignment,
        duration: duration,
        curve: curve,
      );
      return;
    }
    node.requestFocus();
    // Only when none of the text is on screen: bring its nearest edge in.
    final edges = _textEdgesInViewport();
    if (edges == null || node.context == null) return;
    final (top, bottom, height) = edges;
    if (bottom <= 0) {
      Scrollable.ensureVisible(node.context!, alignment: 1, duration: const Duration(milliseconds: 150));
    } else if (top >= height) {
      Scrollable.ensureVisible(node.context!, duration: const Duration(milliseconds: 150));
    }
  }

  /// The text block's top and bottom edges, and the visible height, in the
  /// scroll view's own coordinates; null before layout.
  (double, double, double)? _textEdgesInViewport() {
    final textBox = _textFocusNode.context?.findRenderObject();
    final scrollContext = _scrollController.hasClients ? _scrollController.position.context.notificationContext : null;
    final viewportBox = scrollContext?.findRenderObject();
    if (textBox is! RenderBox || viewportBox is! RenderBox || !textBox.attached || !viewportBox.attached) return null;
    final top = textBox.localToGlobal(Offset.zero, ancestor: viewportBox).dy;
    return (top, top + textBox.size.height, viewportBox.size.height);
  }

  /// Scrolls the sheet a step (most of what's visible, so the reader keeps a
  /// line or two for context). Returns false when it can't go further.
  bool _scrollStep({required bool down}) {
    if (!_scrollController.hasClients) return false;
    final position = _scrollController.position;
    final step = position.viewportDimension * 0.75;
    final target = (position.pixels + (down ? step : -step)).clamp(position.minScrollExtent, position.maxScrollExtent);
    if (target == position.pixels) return false;
    _scrollController.animateTo(target, duration: const Duration(milliseconds: 150), curve: Curves.easeOut);
    return true;
  }

  /// Down scrolls until the end of the text shows, then moves to what's under
  /// it (Trakt's like button, "Open title"), or keeps scrolling when nothing
  /// under it takes focus (loaded replies). Up scrolls back to the top, then
  /// moves to the header's buttons.
  KeyEventResult _handleTextKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (!key.isDownKey && !key.isUpKey) return KeyEventResult.ignored;
    if (!event.isActionable) return KeyEventResult.ignored;
    if (key.isDownKey) {
      final edges = _textEdgesInViewport();
      final textRunsOn = edges != null && edges.$2 > edges.$3 + 1;
      if (textRunsOn || !node.focusInDirection(TraversalDirection.down)) _scrollStep(down: true);
      return KeyEventResult.handled;
    }
    if (!_scrollStep(down: false)) node.focusInDirection(TraversalDirection.up);
    return KeyEventResult.handled;
  }

  Widget _buildText(ThemeData theme, String content) {
    return Focus(
      focusNode: _textFocusNode,
      autofocus: InputModeTracker.isKeyboardMode(context),
      onKeyEvent: _handleTextKey,
      child: ListenableBuilder(
        listenable: _textFocusNode,
        builder: (context, child) => AnimatedContainer(
          duration: FocusTheme.getAnimationDuration(context),
          // The title page overview's accent ring, drawn 4 px clear of the
          // text without moving it (the phone layout stays as it was).
          decoration: FocusRingDecoration(
            color: FocusTheme.getFocusBorderColor(context),
            borderRadius: BorderRadius.circular(8),
            visible: _textFocusNode.hasFocus && InputModeTracker.isKeyboardMode(context) ? 1 : 0,
            gap: 4,
          ),
          child: child,
        ),
        child: Text(content, style: theme.textTheme.bodyLarge),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.comment;
    final muted = theme.colorScheme.onSurfaceVariant;
    final subtitle = [
      if (c.aboutTitle != null && c.aboutTitle!.isNotEmpty) t.social.onTitle(title: c.aboutTitle!),
      if (c.createdAt != null) formatFullDate(c.createdAt!.toIso8601String()),
    ].join(' · ');

    return FocusTraversalGroup(
      policy: _traversalPolicy,
      child: SafeArea(
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .start,
          children: [
            // A generic title: the author's name is right under it (UI-10).
            BottomSheetHeader(title: t.social.comment, action: widget.headerAction, closeInTraversal: true),
            Flexible(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Row(
                      children: [
                        c.leading ?? CommentAvatar(url: c.avatarUrl, diameter: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: .start,
                            children: [
                              Text(c.heading, style: theme.textTheme.titleSmall),
                              if (subtitle.isNotEmpty)
                                Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                            ],
                          ),
                        ),
                        if (c.source != null) CommentSourceBadge(source: c.source!),
                        if (c.ratingLabel != null) ...[
                          const SizedBox(width: 8),
                          Icon(Symbols.star_rounded, fill: 1, size: 18, color: Colors.amber.shade700),
                          const SizedBox(width: 3),
                          Text(c.ratingLabel!, style: theme.textTheme.titleSmall),
                        ],
                      ],
                    ),
                    if (c.isFriend) ...[const SizedBox(height: 8), const FriendBadge()],
                    const SizedBox(height: 16),
                    if (_spoilerHidden)
                      // The shared focus ring (UI-28), like the sheet's other controls.
                      FocusableButton(
                        focusNode: _spoilerFocusNode,
                        autofocus: InputModeTracker.isKeyboardMode(context),
                        onPressed: _revealSpoiler,
                        child: OutlinedButton.icon(
                          onPressed: _revealSpoiler,
                          icon: const AppIcon(Symbols.visibility_off_rounded),
                          label: Text(spoilerHint(context)),
                        ),
                      )
                    else
                      _buildText(theme, c.content),
                    ...widget.extras,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A [CommentView] from the merged comment model used on title pages.
CommentView commentViewOf(UnifiedComment comment, {String? avatarUrl, bool showSource = true}) => CommentView(
  heading: commentAuthorName(comment),
  content: comment.content,
  avatarUrl: avatarUrl,
  ratingLabel: comment.ratingLabel,
  source: showSource ? comment.source : null,
  isFriend: comment.isFriend,
  isSpoiler: comment.isSpoiler,
  createdAt: comment.createdAt,
);

/// TMDB gives some reviewers a generated name, "tmdb" and digits; show those as "TMDB user" (UI-10).
String commentAuthorName(UnifiedComment comment) =>
    comment.source == CommentSource.tmdb && _generatedTmdbName.hasMatch(comment.displayName.trim())
    ? t.social.tmdbUser
    : comment.displayName;

final _generatedTmdbName = RegExp(r'^tmdb\d+$', caseSensitive: false);
