import '../i18n/strings.g.dart';

/// The fixed sections behind the single `NavigationTabId.discovery`
/// tab — unlike libraries (an arbitrary, server-driven list), this is
/// always exactly these, so a plain enum (not a dynamic list) is the
/// right fit.
enum DiscoverySection {
  movies,
  tv,
  myRequests,
  serverRequests;

  String get label => switch (this) {
    DiscoverySection.movies => t.seerr.discoverMovies,
    DiscoverySection.tv => t.seerr.discoverTv,
    DiscoverySection.myRequests => t.seerr.myRequests,
    DiscoverySection.serverRequests => t.seerr.serverRequests,
  };
}
