import 'dart:async';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../services/credential_vault.dart';
import '../utils/app_logger.dart';
import 'request_service_connection.dart';

/// CRUD over the persisted [RequestServiceConnections] table.
///
/// Mirrors [ConnectionRegistry] in shape — deliberately a separate,
/// independent registry rather than folding request services into
/// `ConnectionRegistry`/`Connection`'s sealed hierarchy (see Track D's
/// architecture note in `backlog.md`). [RequestServiceConnection.apiKey] is
/// encrypted at rest via [CredentialVault.protect]/[CredentialVault.reveal],
/// the same primitives `ProfileRequestServiceRegistry` uses for its
/// (now-deprecated) `password` column.
class RequestServiceRegistry {
  RequestServiceRegistry(this._db);

  final AppDatabase _db;

  Stream<List<RequestServiceConnection>> watchAll() {
    return (_db.select(
      _db.requestServiceConnections,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch().asyncMap((rows) => Future.wait(rows.map(_rowToModel)));
  }

  Future<List<RequestServiceConnection>> list() async {
    final rows = await (_db.select(
      _db.requestServiceConnections,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
    return Future.wait(rows.map(_rowToModel));
  }

  Future<RequestServiceConnection?> get(String id) async {
    final row = await (_db.select(_db.requestServiceConnections)..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : await _rowToModel(row);
  }

  /// Insert or replace [connection]. If this is the first stored connection
  /// it is automatically marked default; re-upserting an existing row keeps
  /// the row's current `isDefault`.
  Future<void> upsert(RequestServiceConnection connection) async {
    final existing = await (_db.select(
      _db.requestServiceConnections,
    )..where((t) => t.id.equals(connection.id))).getSingleOrNull();
    final bool isDefault;
    if (existing != null) {
      isDefault = existing.isDefault;
    } else {
      final any =
          await (_db.selectOnly(_db.requestServiceConnections)
                ..addColumns([_db.requestServiceConnections.id])
                ..limit(1))
              .getSingleOrNull();
      isDefault = any == null;
    }
    final apiKey = connection.apiKey;
    final row = RequestServiceConnectionsCompanion(
      id: Value(connection.id),
      kind: Value(connection.kind.id),
      displayName: Value(connection.displayName),
      baseUrl: Value(connection.baseUrl),
      apiKey: Value(apiKey == null ? null : await CredentialVault.protect(apiKey)),
      linkedConnectionId: Value(connection.linkedConnectionId),
      isDefault: Value(isDefault),
      createdAt: Value(connection.createdAt.millisecondsSinceEpoch),
    );
    await _db.into(_db.requestServiceConnections).insertOnConflictUpdate(row);
    appLogger.d('RequestServiceRegistry: upserted ${connection.kind.id}/${connection.id}');
  }

  /// Remove a stored connection. If the removed row was the default, the
  /// oldest remaining connection (if any) becomes default.
  Future<void> remove(String id) async {
    await (_db.delete(_db.requestServiceConnections)..where((t) => t.id.equals(id))).go();
    final remaining = await (_db.select(
      _db.requestServiceConnections,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
    if (remaining.isNotEmpty && !remaining.any((r) => r.isDefault)) {
      await (_db.update(_db.requestServiceConnections)..where((t) => t.id.equals(remaining.first.id))).write(
        const RequestServiceConnectionsCompanion(isDefault: Value(true)),
      );
    }
    appLogger.d('RequestServiceRegistry: removed $id');
  }

  Future<void> setDefault(String id) async {
    await _db.transaction(() async {
      await _db
          .update(_db.requestServiceConnections)
          .write(const RequestServiceConnectionsCompanion(isDefault: Value(false)));
      await (_db.update(
        _db.requestServiceConnections,
      )..where((t) => t.id.equals(id))).write(const RequestServiceConnectionsCompanion(isDefault: Value(true)));
    });
  }

  Future<void> clear() async {
    await _db.delete(_db.requestServiceConnections).go();
  }

  Future<RequestServiceConnection> _rowToModel(RequestServiceConnectionRow row) async {
    final storedApiKey = row.apiKey;
    return RequestServiceConnection(
      id: row.id,
      kind: RequestServiceKind.fromId(row.kind),
      displayName: row.displayName,
      baseUrl: row.baseUrl,
      apiKey: storedApiKey == null ? null : await CredentialVault.reveal(storedApiKey),
      linkedConnectionId: row.linkedConnectionId,
      isDefault: row.isDefault,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
    );
  }
}
