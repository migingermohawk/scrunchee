import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../services/credential_vault.dart';
import '../utils/app_logger.dart';
import 'profile_request_service_connection.dart';

/// CRUD over the [ProfileRequestServiceConnections] join table.
///
/// Mirrors [ProfileConnectionRegistry] in shape. Unlike that registry's
/// `userToken` (a session token refreshed via the media server's own auth
/// flow), [password] here is the actual account credential — encrypted at
/// rest via [CredentialVault.protect]/[CredentialVault.reveal], the same
/// primitives `ProfileConnectionRegistry` uses for `userToken`. Deliberately
/// not routed through `CredentialVault.protectConnectionConfig`'s kind
/// switch — that switch is tied to `Connections`/`configJson`, which this
/// table doesn't use.
class ProfileRequestServiceRegistry {
  ProfileRequestServiceRegistry(this._db);

  final AppDatabase _db;

  Stream<List<ProfileRequestServiceConnection>> watchForProfile(String profileId) {
    return (_db.select(_db.profileRequestServiceConnections)
          ..where((t) => t.profileId.equals(profileId))
          ..orderBy(_orderingForProfile))
        .watch()
        .asyncMap((rows) async => Future.wait(rows.map(_rowToModel)));
  }

  Future<List<ProfileRequestServiceConnection>> listForProfile(String profileId) async {
    final rows =
        await (_db.select(_db.profileRequestServiceConnections)
              ..where((t) => t.profileId.equals(profileId))
              ..orderBy(_orderingForProfile))
            .get();
    return Future.wait(rows.map(_rowToModel));
  }

  static List<OrderingTerm Function($ProfileRequestServiceConnectionsTable)> get _orderingForProfile => [
    (t) => OrderingTerm.desc(t.isDefault),
    (t) => OrderingTerm.asc(t.requestServiceConnectionId),
  ];

  Future<ProfileRequestServiceConnection?> get(String profileId, String requestServiceConnectionId) async {
    final row =
        await (_db.select(_db.profileRequestServiceConnections)..where(
              (t) => t.profileId.equals(profileId) & t.requestServiceConnectionId.equals(requestServiceConnectionId),
            ))
            .getSingleOrNull();
    return row == null ? null : _rowToModel(row);
  }

  /// Insert or update a profile's login for [requestServiceConnectionId].
  /// First row for a profile becomes the default automatically.
  Future<void> upsert(ProfileRequestServiceConnection prc) async {
    final existing = await get(prc.profileId, prc.requestServiceConnectionId);
    final bool isDefault;
    if (existing != null) {
      isDefault = existing.isDefault;
    } else {
      isDefault = !await _hasAnyForProfile(prc.profileId);
    }
    await _db
        .into(_db.profileRequestServiceConnections)
        .insertOnConflictUpdate(await _companion(prc, isDefault: isDefault));
    appLogger.d('ProfileRequestServiceRegistry: upserted ${prc.profileId}/${prc.requestServiceConnectionId}');
  }

  Future<bool> _hasAnyForProfile(String profileId) async {
    final row =
        await (_db.selectOnly(_db.profileRequestServiceConnections)
              ..addColumns([_db.profileRequestServiceConnections.requestServiceConnectionId])
              ..where(_db.profileRequestServiceConnections.profileId.equals(profileId))
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  Future<ProfileRequestServiceConnectionsCompanion> _companion(
    ProfileRequestServiceConnection prc, {
    required bool isDefault,
  }) async {
    return ProfileRequestServiceConnectionsCompanion(
      profileId: Value(prc.profileId),
      requestServiceConnectionId: Value(prc.requestServiceConnectionId),
      email: Value(prc.email),
      password: Value(await CredentialVault.protect(prc.password)),
      seerrUserId: Value(prc.seerrUserId),
      isDefault: Value(isDefault),
      lastUsedAt: Value(prc.lastUsedAt?.millisecondsSinceEpoch),
    );
  }

  Future<void> markUsed(String profileId, String requestServiceConnectionId) async {
    await (_db.update(_db.profileRequestServiceConnections)..where(
          (t) => t.profileId.equals(profileId) & t.requestServiceConnectionId.equals(requestServiceConnectionId),
        ))
        .write(ProfileRequestServiceConnectionsCompanion(lastUsedAt: Value(DateTime.now().millisecondsSinceEpoch)));
  }

  Future<void> remove(String profileId, String requestServiceConnectionId) async {
    await (_db.delete(_db.profileRequestServiceConnections)..where(
          (t) => t.profileId.equals(profileId) & t.requestServiceConnectionId.equals(requestServiceConnectionId),
        ))
        .go();
  }

  /// Remove every join row referencing [requestServiceConnectionId] (e.g.
  /// when a RequestServiceConnection is deleted). The FK cascade already
  /// does this at the DB level; this stays the explicit path for callers
  /// that need it synchronously in the same transaction as other cleanup.
  Future<int> removeAllForConnection(String requestServiceConnectionId) async {
    return (_db.delete(
      _db.profileRequestServiceConnections,
    )..where((t) => t.requestServiceConnectionId.equals(requestServiceConnectionId))).go();
  }

  Future<void> clear() async {
    await _db.delete(_db.profileRequestServiceConnections).go();
  }

  Future<ProfileRequestServiceConnection> _rowToModel(ProfileRequestServiceConnectionRow row) async {
    return ProfileRequestServiceConnection(
      profileId: row.profileId,
      requestServiceConnectionId: row.requestServiceConnectionId,
      email: row.email,
      password: await CredentialVault.reveal(row.password),
      seerrUserId: row.seerrUserId,
      isDefault: row.isDefault,
      lastUsedAt: row.lastUsedAt == null ? null : DateTime.fromMillisecondsSinceEpoch(row.lastUsedAt!),
    );
  }
}
