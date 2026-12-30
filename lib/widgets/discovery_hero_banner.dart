import 'package:flutter/material.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';

import '../i18n/strings.g.dart';
import '../media/discover_media_item.dart';
import '../services/image_cache_service.dart';
import '../utils/formatters.dart';
import '../utils/platform_detector.dart';
import 'app_icon.dart';
import 'clickable_cursor.dart';
import 'sidebar_bleed.dart';
import 'tmdb_image.dart';

const _tmdbBackdropUrlBase = 'https://image.tmdb.org/t/p/w1280';
const _tmdbPosterUrlBase = 'https://image.tmdb.org/t/p/w780';

/// BACKLOG-AA9: a static hero banner for Discovery Movies/TV/My Requests,
/// matching the visual language of Home's own Seerr hero slide
/// (`_buildSeerrHeroItem` in `discover_screen.dart`) but extended with an
/// overview line and a release-date line — Home's hero never needed either
/// (no overview-in-hero precedent there, and Continue Watching items are
/// always already-released). Deliberately not a carousel: the user asked
/// for "the hero item" (singular) at the top of each screen, backed by
/// whichever item the caller considers most relevant (first Trending result
/// for Movies/TV, first request for My Requests).
///
/// Used identically on TV and non-TV — Discovery's list screens have no
/// pinned-background spotlight architecture the way Home/Library's TV hero
/// does (that's `TvSpotlightBackground`, tracking focus across a dedicated
/// rail), so this is a deliberately simpler, non-focusable banner on both
/// platforms rather than a from-scratch TV spotlight rebuild.
class DiscoveryHeroBanner extends StatelessWidget {
  final DiscoverMediaItem item;
  final String categoryLabel;
  final IconData categoryIcon;
  final VoidCallback onTap;

  const DiscoveryHeroBanner({
    super.key,
    required this.item,
    required this.categoryLabel,
    required this.categoryIcon,
    required this.onTap,
  });

  String? _releaseLabel() {
    final date = item.releaseDate;
    if (date != null) {
      final formatted = formatAbbreviatedDate(date.toIso8601String());
      return date.isAfter(DateTime.now())
          ? t.discoveryHero.releasingOn(date: formatted)
          : t.discoveryHero.releasedOn(date: formatted);
    }
    final year = item.year;
    if (year == null) return null;
    return year > DateTime.now().year ? t.discoveryHero.comingSoon : t.discoveryHero.released;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isTv = PlatformDetector.isTV();
    final useSideNav = PlatformDetector.shouldUseSideNavigation(context);
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final height = isTv
        ? MediaQuery.sizeOf(context).height * 0.6
        : useSideNav
        ? MediaQuery.sizeOf(context).height * 0.55
        : 380 + statusBarHeight;
    final imageUrl = item.backdropPath != null
        ? '$_tmdbBackdropUrlBase${item.backdropPath}'
        : item.posterPath != null
        ? '$_tmdbPosterUrlBase${item.posterPath}'
        : null;
    final releaseLabel = _releaseLabel();

    return Semantics(
      label: item.title,
      button: true,
      hint: t.accessibility.tapForDetails,
      child: ClickableCursor(
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imageUrl != null)
                  TmdbImage(
                    url: imageUrl,
                    decodeWidth: MediaQuery.sizeOf(context).width,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => ColoredBox(color: colorScheme.surfaceContainerHighest),
                    errorWidget: (context, url, error) => ColoredBox(color: colorScheme.surfaceContainerHighest),
                  )
                else
                  ColoredBox(color: colorScheme.surfaceContainerHighest),
                // Solid a little before the bottom edge, and drawn a pixel past it:
                // with the fade only reaching solid on the very last pixel row,
                // a fractional display scale (Windows 125%/150%) left a faint
                // line of image along the banner's bottom edge (Feature 53
                // Windows test, 2026-10-20).
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: -1,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, theme.scaffoldBackgroundColor],
                          stops: const [0.3, 0.96],
                        ),
                      ),
                    ),
                  ),
                ),
                const SidebarBleedScrim(),
                Positioned(
                  left: isTv || useSideNav ? 48 : 16,
                  right: 16,
                  bottom: 32,
                  child: SidebarBleedInset(
                    child: Column(
                      crossAxisAlignment: .start,
                      mainAxisSize: .min,
                      children: [
                        Row(
                          mainAxisSize: .min,
                          children: [
                            AppIcon(categoryIcon, fill: 1, color: colorScheme.primary, size: 18),
                            const SizedBox(width: 6),
                            Text(
                              categoryLabel,
                              style: theme.textTheme.labelLarge?.copyWith(color: colorScheme.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.title,
                          style: theme.textTheme.displaySmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: .bold,
                            shadows: [Shadow(color: colorScheme.surface.withValues(alpha: 0.8), blurRadius: 8)],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (releaseLabel != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            releaseLabel,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: colorScheme.onSurface.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                        if ((item.overview ?? '').isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            item.overview!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurface.withValues(alpha: 0.85),
                            ),
                            maxLines: isTv ? 3 : 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
