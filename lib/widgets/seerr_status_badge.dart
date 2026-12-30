import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../i18n/strings.g.dart';
import '../media/discover_media_item.dart';
import '../providers/seerr_provider.dart';
import 'app_icon.dart';

/// Shared with `discovery_media_card.dart`'s `_StatusBadge` poster-corner
/// badge, which imports these rather than keeping its own copy, so the two
/// can't drift apart again (2026-09-01 follow-up — they'd been defined
/// twice, by coincidence with the same values, before this).
const seerrStatusAmber = Color(0xFFE5A00D);
const seerrStatusGreen = Color(0xFF4CAF50);

/// Label/icon/color for the Seerr *connection* itself (Settings), distinct
/// from [seerrStatusPresentation]'s per-title request status. [baseUrl] is
/// only used (and only needed) for the `connected` label.
SeerrStatusPresentation seerrConnectionStatusPresentation(SeerrConnectionStatus status, {String? baseUrl}) =>
    switch (status) {
      SeerrConnectionStatus.notSet => SeerrStatusPresentation(
        label: t.seerr.connectionStatusNotSet,
        icon: Symbols.link_off_rounded,
        color: (scheme) => scheme.onSurfaceVariant,
      ),
      SeerrConnectionStatus.notConnected => SeerrStatusPresentation(
        label: t.seerr.connectionStatusNotConnected,
        icon: Symbols.error_rounded,
        color: (scheme) => scheme.error,
      ),
      SeerrConnectionStatus.connected => SeerrStatusPresentation(
        label: t.seerr.connectionStatusConnected(baseUrl: baseUrl ?? ''),
        icon: Symbols.check_circle_rounded,
        color: (scheme) => scheme.primary,
      ),
    };

/// The single label/icon/color to show for a request, combining both wire
/// fields Seerr exposes (see [RequestApprovalStatus]'s doc comment for why
/// there are two): a declined request always wins regardless of media
/// status (an admin rejected it, media availability is irrelevant); a
/// pending request that hasn't been approved yet shows as "Pending" even if
/// `RequestStatus` is still `notRequested`/`unknown` on the wire; otherwise
/// `RequestStatus` (the actual media-availability progress) drives the
/// label. Only real API-reported states are shown — no client-side
/// inference.
class SeerrStatusPresentation {
  final String label;
  final IconData icon;
  final Color Function(ColorScheme scheme) color;

  const SeerrStatusPresentation({required this.label, required this.icon, required this.color});
}

SeerrStatusPresentation seerrStatusPresentation({
  required RequestStatus mediaStatus,
  RequestApprovalStatus? approvalStatus,
}) {
  if (approvalStatus == RequestApprovalStatus.declined) {
    return SeerrStatusPresentation(
      label: t.seerr.statusDeclined,
      icon: Symbols.cancel_rounded,
      color: (scheme) => scheme.error,
    );
  }
  return switch (mediaStatus) {
    RequestStatus.notRequested => SeerrStatusPresentation(
      label: '',
      icon: Symbols.add_rounded,
      color: (scheme) => scheme.onSurface,
    ),
    // Icon *and* color now match _StatusBadge's poster-corner badge
    // (discovery_media_card.dart) exactly, per direct user request — same
    // status, same glyph, same color, wherever it's shown. Amber
    // (0xFFE5A00D) for in-progress states, green (0xFF4CAF50) for
    // available/partially-available, grey for unknown — the poster badge's
    // own hardcoded colors, not this app's theme roles (2026-09-01
    // follow-up; an earlier pass here had kept theme-role colors
    // deliberately, but they read too close together in practice).
    RequestStatus.pending => SeerrStatusPresentation(
      label: t.seerr.statusPending,
      icon: Symbols.hourglass_top_rounded,
      color: (_) => seerrStatusAmber,
    ),
    RequestStatus.approved => SeerrStatusPresentation(
      label: t.seerr.statusApproved,
      icon: Symbols.check_rounded,
      color: (_) => seerrStatusAmber,
    ),
    RequestStatus.processing => SeerrStatusPresentation(
      label: t.seerr.statusProcessing,
      icon: Symbols.downloading_rounded,
      color: (_) => seerrStatusAmber,
    ),
    RequestStatus.partiallyAvailable => SeerrStatusPresentation(
      label: t.seerr.statusPartiallyAvailable,
      icon: Symbols.incomplete_circle_rounded,
      color: (_) => seerrStatusGreen,
    ),
    RequestStatus.available => SeerrStatusPresentation(
      label: t.seerr.statusAvailable,
      icon: Symbols.check_circle_rounded,
      color: (_) => seerrStatusGreen,
    ),
    RequestStatus.unknown => SeerrStatusPresentation(
      label: t.seerr.statusUnknown,
      icon: Symbols.help_rounded,
      color: (_) => Colors.grey,
    ),
  };
}

/// Faded-pill icon+label badge for a request's status, shown on
/// [RequestDetailScreen] — [seerrStatusPresentation] also independently
/// informs that screen's button state.
class SeerrStatusBadge extends StatelessWidget {
  final RequestStatus mediaStatus;
  final RequestApprovalStatus? approvalStatus;

  const SeerrStatusBadge({super.key, required this.mediaStatus, this.approvalStatus});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final presentation = seerrStatusPresentation(mediaStatus: mediaStatus, approvalStatus: approvalStatus);
    final color = presentation.color(theme.colorScheme);
    // Faded pill — same treatment as the detail screen's genre chips
    // (low-alpha tinted background, rounded, tinted text), swapped in from
    // a bare icon+text row per direct user feedback (2026-09-01 follow-up).
    // Keeps this status's own color (amber/green/grey/error, see
    // seerrStatusPresentation) rather than the genre pills' fixed
    // theme-accent color, since the color is meaningful here (declined vs.
    // available vs. still-pending), not just decorative.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: const BorderRadius.all(Radius.circular(100)),
      ),
      child: Row(
        mainAxisSize: .min,
        children: [
          AppIcon(presentation.icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            presentation.label,
            style: theme.textTheme.labelMedium?.copyWith(color: color, fontWeight: .w600),
          ),
        ],
      ),
    );
  }
}
