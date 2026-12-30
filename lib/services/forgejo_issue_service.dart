import '../utils/app_logger.dart';
import '../utils/media_server_http_client.dart';
import 'settings_service.dart';
import 'update_channel.dart';
import 'update_service.dart';

/// Thrown when no Forgejo server URL/token is configured yet — the caller
/// (the Logs screen) should surface this as "set up Beta/Prerelease updates
/// first", not a generic upload failure.
class ForgejoNotConfiguredException implements Exception {
  const ForgejoNotConfiguredException();
}

/// Files the current log/crash content as a Forgejo Issue on
/// `scrunchee-dev` (BACKLOG-E20). Reuses the same Forgejo base URL + PAT
/// already entered for the Beta/Prerelease update channels
/// (`BACKLOG-H5`) — the user upgrades that PAT's scope to include
/// `issue:write` themselves in Forgejo's own UI; nothing here requests or
/// changes scope.
///
/// The Forgejo base URL/token this reuses default to the maintainer's own
/// LAN-only instance (2026-09-04) — always present, so the Logs screen's
/// Upload button is shown unconditionally rather than gated behind a
/// build flag; [ForgejoNotConfiguredException] is the fallback if someone
/// clears both settings.
class ForgejoIssueService {
  ForgejoIssueService._();

  // Forgejo/Gitea doesn't document a hard issue-body length cap, but a full
  // debug log can run well past anything reasonable to render in an issue
  // thread. Keep the *tail* (most recent activity), not the head, since
  // that's what's most relevant to whatever just went wrong.
  static const int _maxBodyLength = 60000;

  // LogsScreen._formatAllLogs() prepends a one-time device-info header
  // (app version, platform, DevicePerformance.describeSync()'s "Effects:
  // ..." line) followed by this exact separator, then the rolling log
  // entries. A flat tail-only truncation drops that header on any session
  // long enough to fill the budget — losing the one diagnostic that can't
  // be recovered from the log entries themselves (2026-09-19, a real
  // device report needing the Effects line arrived truncated past it).
  static const String _headerSeparator = '\n---\n';

  /// Throws [ForgejoNotConfiguredException] if no base URL/token is set, or
  /// [MediaServerHttpException] on a non-2xx response from issue creation.
  /// Label lookup/assignment is best-effort — a failure there is logged and
  /// swallowed rather than failing the whole upload, since the log content
  /// landing in the issue is what actually matters.
  /// [httpClient] is exposed only so tests can inject a mocked transport —
  /// production callers always omit it and get a fresh, closed-after-use
  /// [MediaServerHttpClient].
  static Future<Uri> uploadLogAsIssue({
    required String title,
    required String body,
    MediaServerHttpClient? httpClient,
  }) async {
    // Through Scrunchee Sync (token kept on the server) or the base URL + token in Settings.
    final access = await UpdateService.forgejoAccess();
    if (access == null) {
      throw const ForgejoNotConfiguredException();
    }
    final normalizedBase = access.base;
    final headers = access.headers;
    final publicBase = SettingsService.instance.read(SettingsService.forgejoUpdateBaseUrl).trim();

    final client = httpClient ?? MediaServerHttpClient();
    try {
      final labelId = await _resolveChannelLabelId(client, normalizedBase, headers);

      final truncatedBody = _truncateKeepingHeader(body);

      final response = await client.post(
        '$normalizedBase/api/v1/repos/${UpdateService.forgejoRepo}/issues',
        headers: headers,
        body: {
          'title': title,
          'body': truncatedBody,
          if (labelId != null) 'labels': [labelId],
        },
      );
      throwIfHttpError(response);

      final data = response.data as Map<String, dynamic>?;
      final htmlUrl = data?['html_url'] as String?;
      appLogger.i('ForgejoIssueService: filed log-upload issue on ${UpdateService.forgejoRepo}: $htmlUrl');
      return Uri.parse(htmlUrl ?? '$publicBase/${UpdateService.forgejoRepo}/issues');
    } finally {
      // Only close a client we created — an injected test client is the
      // test's to own/close, not ours.
      if (httpClient == null) client.close();
    }
  }

  /// Truncates [body] to [_maxBodyLength], preserving the one-time device-
  /// info header (everything up to and including the first
  /// [_headerSeparator]) intact rather than treating the whole string as a
  /// flat tail — otherwise the header (which carries the un-reproducible
  /// "Effects: ..." line) is the first thing lost on a long session, while
  /// the truncation's whole point is to keep what's most useful. Falls
  /// back to the old flat-tail behavior when no header separator is found
  /// (e.g. a body that isn't `LogsScreen._formatAllLogs()`'s shape) or when
  /// the header alone would already exceed the budget.
  static String _truncateKeepingHeader(String body) {
    if (body.length <= _maxBodyLength) return body;

    final notice = '(truncated — showing the device info header and the most recent activity)\n...\n';
    final separatorIndex = body.indexOf(_headerSeparator);
    if (separatorIndex == -1) {
      return '$notice${body.substring(body.length - _maxBodyLength)}';
    }

    final header = body.substring(0, separatorIndex + _headerSeparator.length);
    final rest = body.substring(separatorIndex + _headerSeparator.length);
    final restBudget = _maxBodyLength - header.length - notice.length;
    if (restBudget <= 0) {
      return '$notice${body.substring(body.length - _maxBodyLength)}';
    }

    final truncatedRest = rest.length <= restBudget ? rest : rest.substring(rest.length - restBudget);
    return '$header$notice$truncatedRest';
  }

  /// Maps the current update channel (beta/prerelease) to a pre-created
  /// label's numeric id via `GET .../labels` — Forgejo/Gitea's issue-create
  /// API takes label ids, not names, and has no "create if missing"
  /// behavior (confirmed live 2026-08-31: an unrecognized name 422s the
  /// whole request). Returns null (skip labeling) for the stable channel,
  /// if the label doesn't exist yet, or if the lookup itself fails — none
  /// of those should block the actual log upload.
  static Future<int?> _resolveChannelLabelId(
    MediaServerHttpClient httpClient,
    String normalizedBase,
    Map<String, String> headers,
  ) async {
    final channel = SettingsService.instance.read(SettingsService.updateChannel);
    final labelName = switch (channel) {
      UpdateChannel.beta => 'beta',
      UpdateChannel.prerelease => 'prerelease',
      UpdateChannel.stable => null,
    };
    if (labelName == null) return null;

    try {
      final response = await httpClient.get(
        '$normalizedBase/api/v1/repos/${UpdateService.forgejoRepo}/labels',
        headers: headers,
      );
      throwIfHttpError(response);
      final labels = (response.data as List?)?.whereType<Map<String, dynamic>>() ?? const [];
      final match = labels.where((l) => l['name'] == labelName).firstOrNull;
      return match?['id'] as int?;
    } catch (e) {
      appLogger.w('ForgejoIssueService: could not resolve "$labelName" label id; uploading without a label', error: e);
      return null;
    }
  }
}
