import 'package:freezed_annotation/freezed_annotation.dart';

part 'profile_request_service_connection.freezed.dart';

/// A binding between a [Profile] and a [RequestServiceConnection], carrying
/// the per-profile identity used when the profile is active.
///
/// `email`/`password` are the original per-profile login (BACKLOG-D1's
/// first design, email+password against Seerr's `/api/v1/auth/local') —
/// kept only for backward-compat with any pre-existing rows, never written
/// by new code (default to `''`). `seerrUserId` is the replacement
/// (2026-09-08): resolved automatically via the shared connection's admin
/// API key + a Jellyfin-identity lookup, no password ever entered.
@freezed
sealed class ProfileRequestServiceConnection with _$ProfileRequestServiceConnection {
  const ProfileRequestServiceConnection._();

  const factory ProfileRequestServiceConnection({
    required String profileId,
    required String requestServiceConnectionId,
    @Default('') String email,
    @Default('') String password,
    int? seerrUserId,
    @Default(false) bool isDefault,
    DateTime? lastUsedAt,
  }) = _ProfileRequestServiceConnection;
}
