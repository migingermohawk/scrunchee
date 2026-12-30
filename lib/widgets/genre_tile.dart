import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'seerr_company_logo.dart';
import 'tmdb_image.dart';

/// `MediaItem.raw` flag a studio-type chip hub item sets to show its logo in
/// full colour (streaming platforms - BACKLOG-AA2 follow-up).
const fullColourLogoRawKey = 'fullColourLogo';

const _tmdbImageBase = 'https://image.tmdb.org/t/p/w300';

/// Renders one genre tile — a backdrop photo with a per-genre coloured tint
/// and the genre name overlaid. Extracted from `SeerrTileRow`'s original
/// `_backdropTile` (BACKLOG-Y2 phase 2 step 4) so a
/// `GenericHubRow<SeerrGenreTile>` `cardBuilder` can reuse it, same split
/// `StudioOrNetworkTile` already has for the logo-tile side of that old
/// widget.
///
/// Matches Jellyseerr's own genre tile treatment (2026-07-13, corrected
/// against real Jellyseerr screenshots): a flat **per-genre coloured**
/// overlay — Action is red, Adventure is purple, Animation is teal, Comedy
/// is amber, etc. (see [_genreTintColor]) — not one uniform black tint.
class GenreTile extends StatelessWidget {
  final String label;

  /// TMDB-relative backdrop path. `null` falls back to a plain surface
  /// tint instead of a broken-image placeholder. Ignored when
  /// [imageBuilder] is supplied.
  final String? imagePath;
  final double width;
  final double height;

  /// BACKLOG-Y28 follow-up (2026-09-26, explicit user direction): lets a
  /// caller whose backdrop isn't a plain TMDB path (e.g. a server-relative
  /// Jellyfin/Plex `artPath`, needing an authenticated `OptimizedMediaImage`
  /// rather than a TMDB `CachedNetworkImage` URL) supply its own image
  /// widget while still getting this tile's shape/tint/label chrome. Takes
  /// priority over [imagePath] when both are given; `null` (every caller
  /// before this) keeps the original TMDB-URL-or-nothing behavior.
  final WidgetBuilder? imageBuilder;

  /// BACKLOG-Y28 follow-up (2026-09-30, explicit user direction): the
  /// label font normally scales proportionally to [width] (see the doc on
  /// that calculation below) — right for TV, where box size and text size
  /// were tuned together across several real-device rounds. Library's new
  /// mobile/desktop chip-hub row wants Discovery's own larger box size
  /// but explicitly *smaller* text than that proportional scaling would
  /// give it — this bypasses the calculation with a fixed size instead
  /// when set, leaving every other (TV) caller's behavior untouched.
  final double? fontSizeOverride;

  /// BACKLOG-Y28 follow-up (2026-09-30, explicit user direction): a
  /// TMDB-relative studio/network logo path — when set, this tile shows
  /// that logo (via [SeerrCompanyLogo], same greyscale treatment
  /// `StudioOrNetworkTile` uses) centered over a plain dimmed colour
  /// background instead of [imagePath]/[imageBuilder] + the text [label].
  /// `null` (every genre caller, and a studio with no resolved logo) keeps
  /// the original backdrop-or-tint + label behavior.
  final String? logoPath;

  /// Show [logoPath] in full colour - see [SeerrCompanyLogo.fullColour].
  final bool logoFullColour;

  const GenreTile({
    super.key,
    required this.label,
    this.imagePath,
    this.imageBuilder,
    this.width = 160,
    this.height = 100,
    this.fontSizeOverride,
    this.logoPath,
    this.logoFullColour = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logoPath = this.logoPath;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (logoPath == null) ...[
              if (imageBuilder != null)
                imageBuilder!(context)
              else if (imagePath != null)
                TmdbImage(url: '$_tmdbImageBase$imagePath', decodeWidth: 300)
              else
                ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
            ] else
              ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
            DecoratedBox(decoration: BoxDecoration(color: _genreTintColor(label).withValues(alpha: 0.55))),
            if (logoPath != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SeerrCompanyLogo(
                    imageUrl: '$_tmdbImageBase$logoPath',
                    height: height * 0.4,
                    fullColour: logoFullColour,
                  ),
                ),
              )
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    // BACKLOG-Y28 follow-up (2026-09-27, real device report):
                    // `headlineSmall` is a fixed ~24px, tuned for this
                    // widget's own 160-wide default — a smaller caller (the
                    // Library/Discovery-detail chip hub, scaled down to match
                    // its neighbouring rows) wrapped short single-word labels
                    // mid-character ("Fami" / "ly") since there wasn't room
                    // for even one word at that size. Scales proportionally
                    // to width instead, unchanged (24px) at the 160 default.
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      // BACKLOG-Y33 follow-up (2026-10-04, real-device
                      // report): "the genre, studio and scrob text in the
                      // cards can those be reduced a little" — 24/11 ->
                      // 20/10, proportional scaling otherwise unchanged.
                      fontSize: fontSizeOverride ?? (width / 160 * 20).clamp(10.0, 20.0),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Per-genre tint colour, keyed by name (TMDB's genre vocabulary is a
  /// fixed, well-known list). Covers every standard TMDB movie/TV genre;
  /// anything unrecognised falls back to a neutral slate so a
  /// future/renamed genre still looks intentional rather than broken.
  static const _genreTintColors = <String, Color>{
    'Action': Color(0xFFB33A3A),
    'Action & Adventure': Color(0xFF6C4AA8),
    'Adventure': Color(0xFF6C4AA8),
    'Animation': Color(0xFF1F7A9C),
    'Comedy': Color(0xFFC77B1F),
    'Crime': Color(0xFF2E4C7D),
    'Documentary': Color(0xFF5A6B4E),
    'Drama': Color(0xFF7A2E4C),
    'Family': Color(0xFF2E8B5A),
    'Fantasy': Color(0xFF8B3E9C),
    'History': Color(0xFF8A6A3C),
    'Horror': Color(0xFF6B1A1A),
    'Kids': Color(0xFF2E9C7A),
    'Music': Color(0xFFB03E7A),
    'Mystery': Color(0xFF3E3E8B),
    'News': Color(0xFF5A5A5A),
    'Reality': Color(0xFFA8892E),
    'Romance': Color(0xFFB0507A),
    'Sci-Fi & Fantasy': Color(0xFF2E6B9C),
    'Science Fiction': Color(0xFF2E6B9C),
    'Soap': Color(0xFFB05A8B),
    'Talk': Color(0xFF2E8B8B),
    'Thriller': Color(0xFF4A2E4A),
    'TV Movie': Color(0xFF4A5A7A),
    'War': Color(0xFF5A5A2E),
    'War & Politics': Color(0xFF5A5A2E),
    'Western': Color(0xFF8A5A2E),
  };

  static Color _genreTintColor(String genreName) => _genreTintColors[genreName] ?? const Color(0xFF3A3F4B);
}
