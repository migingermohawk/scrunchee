/// Resolves one of scrob's own relative avatar paths (`/profile/avatar/{id}`
/// — confirmed via the real backend's `get_public_profile`/`list_comments`
/// responses, both of which return this exact shape) into a real, loadable
/// URL. Real bug found and fixed (2026-09-09): every scrob avatar path was
/// previously passed straight through to `CachedNetworkImageProvider` as-is
/// — a relative path with no scheme/host, so it silently never rendered
/// anywhere (comment cards, friend-rating cards) despite `avatarUrl` being
/// non-null and space being reserved for it. Same failure shape as the
/// TMDB avatar bug fixed in `tmdb_review.dart`, different cause (missing
/// base URL prefix here, not an unresolved TMDB CDN path).
///
/// Second real bug (2026-10-15): `$baseUrl$rawPath` is scrob's *web page*
/// at that path (HTML, or a redirect to login), not the image — the path is
/// the backend's, reached through the frontend's `/api/proxy`, and like
/// every other call it needs the API key. Unnoticed because no server
/// account had uploaded an avatar yet.
String? resolveScrobAvatarUrl(String baseUrl, String? rawPath, {String? apiKey}) {
  if (rawPath == null || rawPath.isEmpty) return null;
  if (rawPath.startsWith('http')) return rawPath;
  final uri = Uri.parse('$baseUrl/api/proxy$rawPath');
  if (apiKey == null || apiKey.isEmpty) return uri.toString();
  return uri.replace(queryParameters: {...uri.queryParameters, 'api_key': apiKey}).toString();
}
