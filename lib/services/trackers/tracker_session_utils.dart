import 'dart:convert' as convert;

import '../../utils/log_redaction_manager.dart';
import 'tracker_session.dart';

/// Keeps a tracker session's tokens out of the logs, and so out of bug reports.
void registerTrackerSessionForRedaction(TrackerSession session) {
  LogRedactionManager.registerToken(session.accessToken);
  LogRedactionManager.registerToken(session.refreshToken);
}

/// Current epoch time in seconds, matching tracker OAuth expiry fields.
int trackerSessionNowEpochSeconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

bool isTrackerTokenExpired(int expiresAt, {int? nowSeconds}) =>
    (nowSeconds ?? trackerSessionNowEpochSeconds()) >= expiresAt;

bool trackerTokenNeedsRefresh(int expiresAt, {int refreshWindowSeconds = 300, int? nowSeconds}) =>
    (nowSeconds ?? trackerSessionNowEpochSeconds()) >= expiresAt - refreshWindowSeconds;

mixin EncodedTrackerSession {
  Map<String, dynamic> toJson();

  String encode() => encodeTrackerSessionJson(toJson());
}

String encodeTrackerSessionJson(Map<String, dynamic> value) => convert.json.encode(value);

T decodeTrackerSessionJson<T>(String raw, T Function(Map<String, dynamic> json) fromJson) {
  return fromJson(convert.json.decode(raw) as Map<String, dynamic>);
}
