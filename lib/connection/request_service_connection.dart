import 'package:freezed_annotation/freezed_annotation.dart';

part 'request_service_connection.freezed.dart';

/// Kind of request/discovery service. `ombi` is declared but not yet
/// implemented (BACKLOG-D7, deferred) — the enum exists now so adding it
/// later isn't a schema migration.
enum RequestServiceKind {
  seerr,
  ombi;

  String get id => switch (this) {
    RequestServiceKind.seerr => 'seerr',
    RequestServiceKind.ombi => 'ombi',
  };

  static RequestServiceKind fromId(String id) => switch (id) {
    'seerr' => RequestServiceKind.seerr,
    'ombi' => RequestServiceKind.ombi,
    _ => throw ArgumentError('Unknown RequestServiceKind id: $id'),
  };
}

/// A shared Seerr/Ombi instance the server points at.
///
/// Deliberately separate from [Connection] (Plex/Jellyfin) — see Track D's
/// architecture note in `backlog.md`: request services aren't a
/// `MediaServerClient` and shouldn't be forced into that sealed hierarchy.
/// Per-user login (email+password) lives in [ProfileRequestServiceConnection],
/// not here — this only carries what's shared across every profile pointed
/// at the same instance.
@freezed
sealed class RequestServiceConnection with _$RequestServiceConnection {
  const RequestServiceConnection._();

  const factory RequestServiceConnection({
    required String id,
    required RequestServiceKind kind,
    required String displayName,
    required String baseUrl,
    String? apiKey,
    String? linkedConnectionId,
    @Default(false) bool isDefault,
    required DateTime createdAt,
  }) = _RequestServiceConnection;
}
