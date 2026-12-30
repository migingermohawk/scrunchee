import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/trakt/trakt_comment.dart';
import '../models/trakt/trakt_ids.dart';
import '../services/settings_service.dart';
import '../services/trackers/tracker_exceptions.dart';
import '../services/trakt/trakt_client.dart';
import '../utils/app_logger.dart';
import 'trakt_account_provider.dart';

/// Thrown by [TraktCommentsProvider.postComment] on failure — unlike this
/// provider's other action methods (which just return a bool), posting
/// needs to surface *why* it failed: Trakt enforces a real, undocumented
/// minimum comment length ("must be at least 5 words", found live
/// 2026-09-02 debugging a real 422) that a generic "couldn't post" message
/// would hide from the user.
///
/// [message] is the specific reason when Trakt provided one (its own
/// validation error text, passed through verbatim — not localized, since
/// it comes from the server in English regardless of app locale), or null
/// for an unexpected/network failure — callers should fall back to their
/// own localized generic message in that case, keeping this provider
/// itself i18n-agnostic like the rest of this app's providers.
class TraktCommentActionException implements Exception {
  final String? message;
  const TraktCommentActionException([this.message]);

  @override
  String toString() => message ?? 'TraktCommentActionException';
}

/// Extracts a human-readable message from a Trakt validation error body
/// (`{"errors": {"field": ["message", ...]}}`) if [e] has one. Trakt's own
/// API docs don't document per-field validation rules like the comment
/// min-length one above, so this is the only way to actually show users
/// why a write action was rejected instead of a generic failure. Public
/// (not `_`-prefixed) so it's directly unit-testable, matching this
/// codebase's existing `xxxForTesting` convention (e.g.
/// `update_service.dart`'s `selectNewestReleaseForTesting`) — only
/// [postComment] calls it in real app code.
@visibleForTesting
String? traktValidationMessageForTesting(TrackerApiException e) {
  if (e.statusCode < 400 || e.statusCode >= 500) return null;
  try {
    final decoded = jsonDecode(e.body);
    if (decoded is! Map) return null;
    final errors = decoded['errors'];
    if (errors is! Map) return null;
    final messages = errors.values.expand((v) => v is List ? v.map((x) => x.toString()) : const <String>[]);
    return messages.isEmpty ? null : messages.join(', ');
  } catch (_) {
    return null;
  }
}

/// Owns on-demand access to a title's Trakt community comments and the
/// signed-in profile's friends/following list (BACKLOG-U2).
///
/// Unlike [TraktRecommendationsProvider], this holds no background-fetched
/// list state — comments are per-title and fetched only when a detail
/// screen actually renders its comments section, via [fetchComments].
/// [isAvailable] gates whether that section renders at all.
class TraktCommentsProvider extends ChangeNotifier {
  TraktAccountProvider? _traktAccount;

  bool get isAvailable =>
      (_traktAccount?.isConnected ?? false) && SettingsService.instance.read(SettingsService.showTraktComments);

  /// The signed-in Trakt username, for "is this my own comment" checks
  /// (BACKLOG-U4) — a comment's `user.username` matches this iff the
  /// viewer wrote it. Exposed here so callers only need this provider,
  /// not a separate `TraktAccountProvider` read.
  String? get ownUsername => _traktAccount?.username;

  /// Lazily fetched once per profile session and cached — every detail
  /// screen's comments section shares the same lookup rather than each
  /// re-fetching the same friends/following list on every open.
  Set<int>? _friendTraktIds;
  Future<Set<int>>? _friendTraktIdsFuture;

  void onDependenciesChanged(TraktAccountProvider traktAccount) {
    final reconnected = _traktAccount?.isConnected != true && traktAccount.isConnected;
    _traktAccount = traktAccount;
    if (reconnected) _resetSocialGraphCache();
    notifyListeners();
  }

  void onToggleChanged() => notifyListeners();

  void _resetSocialGraphCache() {
    _friendTraktIds = null;
    _friendTraktIdsFuture = null;
  }

  /// Top-level comments for a title. [ids] should carry whichever id was
  /// available — a tmdb/tvdb-only [ids] (Discovery/Seerr items, which have
  /// no imdb id) is resolved to a real Trakt id first via
  /// [TraktClient.resolveTraktPathId], since Trakt doesn't accept those
  /// directly (BACKLOG-U2 follow-up, 2026-09-02). Returns an empty page
  /// rather than throwing when unavailable or on a network failure, since a
  /// comments section failing to load shouldn't disrupt the rest of the
  /// detail page.
  Future<TraktCommentsPage> fetchComments({
    required TraktIds ids,
    required bool isShow,
    String sort = 'newest',
    int page = 1,
    int limit = 20,
  }) => _run(
    (client) async {
      final pathId = await client.resolveTraktPathId(ids, isShow: isShow);
      if (pathId == null) return const TraktCommentsPage(comments: [], hasMore: false);
      return isShow
          ? client.getShowComments(pathId, sort: sort, page: page, limit: limit)
          : client.getMovieComments(pathId, sort: sort, page: page, limit: limit);
    },
    label: 'fetchComments',
    fallback: const TraktCommentsPage(comments: [], hasMore: false),
  );

  /// Replies for one comment, fetched lazily only when the user asks to
  /// see them (BACKLOG-U2 — Trakt doesn't return replies inline).
  Future<List<TraktComment>> fetchReplies(int commentId) =>
      _run((client) => client.getCommentReplies(commentId), label: 'fetchReplies', fallback: const <TraktComment>[]);

  /// Likes/unlikes a comment (BACKLOG-U2 follow-up). Returns whether it
  /// succeeded, unlike the fetch methods above — an explicit user action
  /// should surface failure rather than silently no-op.
  Future<bool> likeComment(int commentId) => _run(
    (client) async {
      await client.likeComment(commentId);
      return true;
    },
    label: 'likeComment',
    fallback: false,
  );

  /// See [likeComment].
  Future<bool> unlikeComment(int commentId) => _run(
    (client) async {
      await client.unlikeComment(commentId);
      return true;
    },
    label: 'unlikeComment',
    fallback: false,
  );

  /// Posts a new top-level comment (BACKLOG-U4). Throws
  /// [TraktCommentActionException] with a human-readable message on
  /// failure — unlike this provider's read/fallback-swallowing methods, an
  /// explicit compose action needs to tell the user *why* it failed (see
  /// [TraktCommentActionException]'s own doc for the real example that
  /// justified this).
  Future<TraktComment> postComment({
    required TraktIds ids,
    required bool isShow,
    required String comment,
    required bool spoiler,
  }) async {
    final traktAccount = _traktAccount;
    final client = traktAccount?.buildReadOnlyClient();
    if (client == null) throw const TraktCommentActionException();
    try {
      final traktId = await client.resolveTraktId(ids, isShow: isShow);
      if (traktId == null) throw const TraktCommentActionException();
      return await client.postComment(traktId: traktId, isShow: isShow, comment: comment, spoiler: spoiler);
    } on TrackerApiException catch (e) {
      appLogger.d('TraktCommentsProvider: postComment failed', error: e);
      throw TraktCommentActionException(traktValidationMessageForTesting(e));
    } on TraktCommentActionException {
      rethrow;
    } catch (e) {
      appLogger.d('TraktCommentsProvider: postComment failed', error: e);
      throw const TraktCommentActionException();
    } finally {
      client.dispose();
    }
  }

  /// Deletes a comment (BACKLOG-U4) — only ever offered in the UI for the
  /// viewer's own comments (see [ownUsername]); Trakt itself also enforces
  /// authorship server-side. Returns whether it succeeded.
  Future<bool> deleteComment(int commentId) => _run(
    (client) async {
      await client.deleteComment(commentId);
      return true;
    },
    label: 'deleteComment',
    fallback: false,
  );

  /// The signed-in user's own rating for a title, if any (BACKLOG-U4) — for
  /// the comment composer to show "your rating" or offer an inline rate
  /// picker when there isn't one yet.
  Future<int?> getOwnRating({required TraktIds ids, required bool isShow}) =>
      _run((client) => client.getOwnRating(ids, isShow: isShow), label: 'getOwnRating', fallback: null);

  /// Sets the signed-in user's rating for a title (BACKLOG-U4). Returns
  /// whether it succeeded.
  Future<bool> setOwnRating({required TraktIds ids, required bool isShow, required int rating}) => _run(
    (client) async {
      await client.setOwnRating(ids, isShow: isShow, rating: rating);
      return true;
    },
    label: 'setOwnRating',
    fallback: false,
  );

  /// Trakt ids of friends/people the signed-in profile follows, cached for
  /// the rest of the profile session. Returns an empty set (not an error)
  /// when unavailable — the friend badge just doesn't show.
  Future<Set<int>> friendTraktIds() {
    final cached = _friendTraktIds;
    if (cached != null) return Future.value(cached);
    return _friendTraktIdsFuture ??= _run(
      (client) => client.getFriendAndFollowingTraktIds(),
      label: 'friendTraktIds',
      fallback: const <int>{},
    ).then((ids) => _friendTraktIds = ids).whenComplete(() => _friendTraktIdsFuture = null);
  }

  Future<T> _run<T>(Future<T> Function(TraktClient client) action, {required String label, required T fallback}) async {
    final traktAccount = _traktAccount;
    final client = traktAccount?.buildReadOnlyClient();
    if (client == null) return fallback;
    try {
      return await action(client);
    } catch (e) {
      appLogger.d('TraktCommentsProvider: $label failed', error: e);
      return fallback;
    } finally {
      client.dispose();
    }
  }
}
