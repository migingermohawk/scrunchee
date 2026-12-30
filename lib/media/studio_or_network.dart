import 'seerr_media_detail.dart';

/// A studio (movies) or network (TV) — the same real-world concept
/// regardless of which backend supplied it, unified across native library
/// metadata (Jellyfin/Plex only ever give a plain name, e.g.
/// `MediaItem.studio`) and Jellyseerr/TMDB discovery data ([SeerrCompany]:
/// name + logo + a browsable id). BACKLOG-Y2's Studio/Network unification —
/// the point isn't "force library data to look like Discovery data," it's
/// that both sides are describing the same thing with different richness:
/// render the logo when one exists, fall back to plain text when it
/// doesn't, and simply don't construct one at all when a title has neither.
///
/// Deliberately a plain data class, no behavior: same shape as
/// [MediaItem]/[DiscoverMediaItem] — a [GenericHubRow] caller supplies
/// `onActivate`/`cardBuilder` closures that decide what tapping one does,
/// this type doesn't bake in navigation.
class StudioOrNetwork {
  /// The TMDB company id — present only for a Discovery-sourced entry,
  /// which is also the only kind that can be tapped through to "all titles
  /// from this studio/network" (Jellyseerr's catalog browsing). `null` for
  /// a library-only entry built from [MediaItem.studio]'s plain string,
  /// which has no such browsable identity.
  final int? tmdbCompanyId;

  final String name;

  /// TMDB-relative logo path. `null` for a library-only entry — render as
  /// plain text instead of a logo image, never a broken-image placeholder.
  final String? logoPath;

  const StudioOrNetwork({required this.name, this.tmdbCompanyId, this.logoPath});

  /// From Jellyseerr/TMDB data — always both browsable and (usually) has a
  /// real logo.
  factory StudioOrNetwork.fromSeerrCompany(SeerrCompany company) =>
      StudioOrNetwork(name: company.name, tmdbCompanyId: company.id, logoPath: company.logoPath);

  /// From a native library item's plain-text studio field
  /// ([MediaItem.studio]) — name only, never browsable, never has a logo.
  /// Returns `null` for a blank/absent name rather than constructing an
  /// empty entry — "gracefully do not show" starts here, at construction.
  static StudioOrNetwork? fromLibraryStudioName(String? name) {
    final trimmed = name?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return StudioOrNetwork(name: trimmed);
  }

  /// Whether this entry can be tapped through to a title list. Callers
  /// building a tap handler for a [StudioOrNetwork] row should gate on
  /// this rather than assuming every tile is interactive — a library-only
  /// entry is display-only.
  bool get isBrowsable => tmdbCompanyId != null;

  @override
  bool operator ==(Object other) =>
      other is StudioOrNetwork &&
      other.tmdbCompanyId == tmdbCompanyId &&
      other.name == name &&
      other.logoPath == logoPath;

  @override
  int get hashCode => Object.hash(tmdbCompanyId, name, logoPath);
}
