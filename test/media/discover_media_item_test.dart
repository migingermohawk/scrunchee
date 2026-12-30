import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/media/discover_media_item.dart';
import 'package:scrunchee/media/media_backend.dart';
import 'package:scrunchee/media/media_item.dart';
import 'package:scrunchee/media/media_kind.dart';

/// BACKLOG-Y3: DiscoverMediaItem.toMediaItem() lets a Discovery row feed
/// straight into HubSection/MediaCard (the exact widgets native library rows
/// use) instead of a parallel Discovery-flavoured lookalike. The
/// DiscoverMediaItemRef extension is how navigation code
/// (media_navigation_helper.dart) recognizes and routes these synthetic
/// items back to RequestDetailScreen instead of the server-backed native
/// detail screen.
///
/// Phase 2 (below): DiscoverSource replaces RequestDetailScreen's old
/// fromTraktRecommendations bool constructor param with a real property of
/// the item itself, set by whichever provider resolved it.
void main() {
  const movie = DiscoverMediaItem(
    tmdbId: 42,
    title: 'A Movie',
    posterPath: '/poster.jpg',
    mediaType: DiscoverMediaKind.movie,
    overview: 'Overview text',
    year: 2024,
    voteAverage: 8.1,
    requestStatus: RequestStatus.pending,
    serviceUrl: 'https://radarr.example/movie/42',
  );

  const tvShow = DiscoverMediaItem(tmdbId: 7, title: 'A Show', mediaType: DiscoverMediaKind.tv);

  group('toMediaItem', () {
    test('maps fields and derives MediaKind from mediaType', () {
      final mi = movie.toMediaItem();

      expect(mi.id, 'discover:movie:42');
      expect(mi.kind, MediaKind.movie);
      expect(mi.title, 'A Movie');
      expect(mi.summary, 'Overview text');
      expect(mi.year, 2024);
      expect(mi.rating, 8.1);
      expect(mi.thumbPath, 'https://image.tmdb.org/t/p/w342/poster.jpg');
    });

    test('tv maps to MediaKind.show', () {
      expect(tvShow.toMediaItem().kind, MediaKind.show);
    });

    test('a null posterPath stays a null thumbPath, not a dangling base URL', () {
      expect(tvShow.toMediaItem().thumbPath, isNull);
    });

    test('the synthetic item is recognized as a discover item, carrying the original data', () {
      final mi = movie.toMediaItem();

      expect(mi.isDiscoverItem, isTrue);
      final roundTripped = mi.discoverItem;
      expect(roundTripped, isNotNull);
      expect(roundTripped!.tmdbId, movie.tmdbId);
      expect(roundTripped.title, movie.title);
      expect(roundTripped.posterPath, movie.posterPath);
      expect(roundTripped.mediaType, movie.mediaType);
      expect(roundTripped.overview, movie.overview);
      expect(roundTripped.year, movie.year);
      expect(roundTripped.voteAverage, movie.voteAverage);
      expect(roundTripped.requestStatus, movie.requestStatus);
      expect(roundTripped.serviceUrl, movie.serviceUrl);
    });

    test('a plain MediaItem (no marker) is never mistaken for a discover item', () {
      final mi = MediaItem(id: 'library-1', backend: MediaBackend.plex, kind: MediaKind.movie, title: 'A Movie');
      expect(mi.isDiscoverItem, isFalse);
      expect(mi.discoverItem, isNull);
    });
  });

  group('toJson / fromJson', () {
    test('round-trips every field, including a null-valued optional field', () {
      final restored = DiscoverMediaItem.fromJson(movie.toJson());

      expect(restored.tmdbId, movie.tmdbId);
      expect(restored.title, movie.title);
      expect(restored.posterPath, movie.posterPath);
      expect(restored.mediaType, movie.mediaType);
      expect(restored.overview, movie.overview);
      expect(restored.year, movie.year);
      expect(restored.voteAverage, movie.voteAverage);
      expect(restored.requestStatus, movie.requestStatus);
      expect(restored.serviceUrl, movie.serviceUrl);

      final restoredTv = DiscoverMediaItem.fromJson(tvShow.toJson());
      expect(restoredTv.posterPath, isNull);
      expect(restoredTv.requestStatus, RequestStatus.notRequested);
    });
  });

  group('source (BACKLOG-Y3 phase 2)', () {
    test('defaults to seerr when not specified', () {
      expect(movie.source, DiscoverSource.seerr);
    });

    test('copyWith overrides just the source, leaving everything else intact', () {
      final tagged = movie.copyWith(source: DiscoverSource.traktRecommendation);

      expect(tagged.source, DiscoverSource.traktRecommendation);
      expect(tagged.tmdbId, movie.tmdbId);
      expect(tagged.title, movie.title);
      expect(tagged.requestStatus, movie.requestStatus);
    });

    test('round-trips through toJson/fromJson', () {
      final tagged = movie.copyWith(source: DiscoverSource.scrobRecommendation);
      final restored = DiscoverMediaItem.fromJson(tagged.toJson());

      expect(restored.source, DiscoverSource.scrobRecommendation);
    });

    test('missing source in json defaults to seerr, not a throw', () {
      final json = movie.toJson()..remove('source');
      expect(DiscoverMediaItem.fromJson(json).source, DiscoverSource.seerr);
    });

    test('survives the toMediaItem()/discoverItem round trip too', () {
      final tagged = movie.copyWith(source: DiscoverSource.scrobProfile);
      final roundTripped = tagged.toMediaItem().discoverItem;

      expect(roundTripped?.source, DiscoverSource.scrobProfile);
    });
  });

  group('hideOwnedOrRequested (BACKLOG-AA1)', () {
    DiscoverMediaItem item(
      int id, {
      RequestStatus status = RequestStatus.notRequested,
      DiscoverMediaKind kind = DiscoverMediaKind.movie,
    }) => DiscoverMediaItem(tmdbId: id, title: 't$id', mediaType: kind, requestStatus: status);
    SeerrRequest req(
      int id,
      RequestStatus status, {
      RequestApprovalStatus approval = RequestApprovalStatus.approved,
      DiscoverMediaKind kind = DiscoverMediaKind.movie,
    }) => SeerrRequest(
      id: id,
      media: item(id, kind: kind),
      status: status,
      approvalStatus: approval,
      requestedAt: DateTime(2026),
    );

    test('drops available, partially available, and actively-requested titles; keeps the rest', () {
      final result = hideOwnedOrRequested(
        [
          item(1),
          item(2, status: RequestStatus.available),
          item(3, status: RequestStatus.partiallyAvailable),
          item(4, status: RequestStatus.pending),
          item(5),
          item(6, status: RequestStatus.unknown),
        ],
        [req(5, RequestStatus.processing)],
      );
      expect(result.map((i) => i.tmdbId), [1, 6]);
    });

    test('a declined server request does not hide the title', () {
      final result = hideOwnedOrRequested(
        [item(1)],
        [req(1, RequestStatus.pending, approval: RequestApprovalStatus.declined)],
      );
      expect(result.map((i) => i.tmdbId), [1]);
    });

    test('matches on media type too, not just tmdbId', () {
      final result = hideOwnedOrRequested([item(1, kind: DiscoverMediaKind.tv)], [req(1, RequestStatus.pending)]);
      expect(result, hasLength(1));
    });
  });

  group('DiscoveryRestrictions (BACKLOG-X4)', () {
    DiscoverMediaItem m({
      List<int> genres = const [],
      String? cert,
      DiscoverMediaKind kind = DiscoverMediaKind.movie,
    }) => DiscoverMediaItem(tmdbId: 1, title: 't', mediaType: kind, genreIds: genres, certification: cert);

    test('empty restrictions allow everything', () {
      expect(DiscoveryRestrictions.none.isEmpty, isTrue);
      expect(DiscoveryRestrictions.none.allows(m(genres: [27], cert: 'NC-17')), isTrue);
    });

    test('excluded genre blocks movies and tv', () {
      const r = DiscoveryRestrictions(excludedGenreIds: {27});
      expect(r.allows(m(genres: [27, 53])), isFalse);
      expect(r.allows(m(genres: [27], kind: DiscoverMediaKind.tv)), isFalse);
      expect(r.allows(m(genres: [35])), isTrue);
    });

    test('UK cap is strict: higher or unknown UK ratings are refused', () {
      const r = DiscoveryRestrictions(maxMovieCertification: '12A');
      expect(r.allowsUkCertification('U'), isTrue);
      expect(r.allowsUkCertification('PG'), isTrue);
      expect(r.allowsUkCertification('12A'), isTrue);
      expect(r.allowsUkCertification('12'), isTrue, reason: 'TV uses 12 where film uses 12A');
      expect(r.allowsUkCertification('15'), isFalse);
      expect(r.allowsUkCertification('18'), isFalse);
      expect(r.allowsUkCertification(null), isFalse, reason: 'no UK rating = hidden (strict)');
      expect(r.allowsUkCertification('TV-14'), isFalse, reason: 'non-UK ratings are unknown here');
    });

    test('legacy US cap values map to the nearest UK step', () {
      expect(const DiscoveryRestrictions(maxMovieCertification: 'PG-13').ukCapFor(DiscoverMediaKind.movie), '12A');
      expect(const DiscoveryRestrictions(maxMovieCertification: 'PG-13').ukCapFor(DiscoverMediaKind.tv), '12');
      expect(const DiscoveryRestrictions(maxMovieCertification: 'R').ukCapFor(DiscoverMediaKind.movie), '15');
      expect(const DiscoveryRestrictions(maxMovieCertification: 'G').ukCapFor(DiscoverMediaKind.tv), 'U');
      expect(DiscoveryRestrictions.none.ukCapFor(DiscoverMediaKind.movie), isNull);
    });

    test('allows() checks genres only - the rating cap is applied when fetching', () {
      const r = DiscoveryRestrictions(maxMovieCertification: '12A');
      expect(r.allows(m(cert: '18')), isTrue);
      expect(r.isEmpty, isFalse);
    });

    test('parseGenreIds tolerates whitespace and junk', () {
      expect(DiscoveryRestrictions.parseGenreIds(' 27, 53,x,,'), {27, 53});
    });

    test('genreIds and certification round-trip through json', () {
      final restored = DiscoverMediaItem.fromJson(m(genres: [1, 2], cert: 'R').toJson());
      expect(restored.genreIds, [1, 2]);
      expect(restored.certification, 'R');
    });
  });
}
