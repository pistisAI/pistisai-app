import 'dart:async';

import 'package:drift/drift.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/egress_guard.dart';

/// On-device ledger of egress decisions (#1347).
///
/// Receives each [EgressDecision] from [EgressGuard.onDecision] and stores the
/// host, the reason name, whether it was allowed and a timestamp. Nothing
/// else is available to it: a decision carries no path, query string, header
/// or body, so none can be stored. Rows stay in the local database.
///
/// Retention: the newest [maxRows] rows are kept; older rows are deleted
/// after every [pruneEvery] inserts.
///
/// Recording never blocks or fails a request: it is fire-and-forget and all
/// errors are swallowed.
class EgressLedgerService {
  EgressLedgerService({
    required LocalBrain database,
    this.maxRows = 5000,
    this.pruneEvery = 200,
  }) : _db = database;

  final LocalBrain _db;
  final int maxRows;
  final int pruneEvery;
  int _sincePrune = 0;
  Future<void> _tail = Future<void>.value();

  /// Queues [decision] for storage and returns immediately.
  void record(EgressDecision decision, {DateTime? at}) {
    _tail = _tail.then((_) => _write(decision, at)).catchError((Object _) {});
  }

  /// Completes when every queued write has finished (for tests and exports).
  Future<void> flush() => _tail;

  Future<void> _write(EgressDecision decision, DateTime? at) async {
    await _db.into(_db.egressLedger).insert(
          EgressLedgerCompanion.insert(
            host: decision.host,
            reason: decision.reason.name,
            allowed: decision.allowed,
            timestamp: Value(at ?? DateTime.now().toUtc()),
          ),
        );
    if (++_sincePrune >= pruneEvery) {
      _sincePrune = 0;
      await prune();
    }
  }

  /// Deletes all but the newest [maxRows] rows.
  Future<void> prune() async {
    await _db.customStatement(
      'DELETE FROM egress_ledger WHERE id NOT IN '
      '(SELECT id FROM egress_ledger ORDER BY id DESC LIMIT $maxRows)',
    );
  }

  /// Newest-first rows.
  Future<List<EgressLedgerData>> list({int limit = 500}) {
    final q = _db.select(_db.egressLedger)
      ..orderBy([(t) => OrderingTerm.desc(t.id)])
      ..limit(limit);
    return q.get();
  }
}
