import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/egress_guard.dart';
import 'package:pistisai/services/egress_ledger_service.dart';

void main() {
  late LocalBrain db;

  setUp(() => db = LocalBrain.withExecutor(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('inserts a row per decision', () async {
    final ledger = EgressLedgerService(database: db);
    ledger
      ..record(const EgressDecision('api.github.com', EgressReason.registered))
      ..record(const EgressDecision('evil.example', EgressReason.unregistered));
    await ledger.flush();
    final rows = await ledger.list();
    expect(rows, hasLength(2));
    expect(rows.last.host, 'api.github.com');
    expect(rows.last.reason, 'registered');
    expect(rows.last.allowed, isTrue);
    expect(rows.first.host, 'evil.example');
    expect(rows.first.allowed, isFalse);
  });

  test('stores only the host, never path or query', () async {
    final ledger = EgressLedgerService(database: db);
    final guard = EgressGuard(onDecision: ledger.record);
    guard.check(Uri.parse(
        'https://generativelanguage.googleapis.com/v1/models/x:generate?key=secret'));
    await ledger.flush();
    final rows = await ledger.list();
    expect(rows, hasLength(1));
    expect(rows.single.host, 'generativelanguage.googleapis.com');
    final dump = rows.map((r) => r.toJson().toString()).join();
    expect(dump, isNot(contains('secret')));
    expect(dump, isNot(contains('/v1/')));
    expect(dump, isNot(contains('key=')));
  });

  test('prune keeps only the newest maxRows', () async {
    final ledger = EgressLedgerService(database: db, maxRows: 3, pruneEvery: 2);
    for (var i = 0; i < 7; i++) {
      ledger.record(EgressDecision('h$i.example.org', EgressReason.registered));
    }
    await ledger.flush();
    await ledger.prune();
    final rows = await ledger.list();
    expect(rows.map((r) => r.host),
        ['h6.example.org', 'h5.example.org', 'h4.example.org']);
  });

  test('a failing database never throws to the caller', () async {
    final ledger = EgressLedgerService(database: db);
    await db.close();
    expect(
      () =>
          ledger.record(const EgressDecision('x.example', EgressReason.local)),
      returnsNormally,
    );
    await ledger.flush();
  });

  test('migration from schema 13 creates the ledger table', () async {
    final old = LocalBrain.withExecutor(NativeDatabase.memory(setup: (raw) {
      // A real v13 database already carries knowledge_chunks (created in the
      // <13 step) without the page_number column added in v15. Reproduce that
      // shape, or the 14 -> 15 addColumn step runs against a missing table.
      raw.execute('''
        CREATE TABLE "knowledge_chunks" (
          "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          "folder_path" TEXT NOT NULL,
          "file_path" TEXT NOT NULL,
          "chunk_index" INTEGER NOT NULL,
          "start_offset" INTEGER NOT NULL,
          "end_offset" INTEGER NOT NULL,
          "chunk_text" TEXT NOT NULL,
          "embedding" TEXT NULL,
          "embedding_model" TEXT NULL
        )
      ''');
      raw.execute('PRAGMA user_version = 13');
    }));
    // Drift sees user_version 13 < 14 and runs onUpgrade(13, 15).
    expect(await old.select(old.egressLedger).get(), isEmpty);
    await old.into(old.egressLedger).insert(EgressLedgerCompanion.insert(
        host: 'h.example', reason: 'local', allowed: true));
    expect(await old.select(old.egressLedger).get(), hasLength(1));
    await old.close();
  });
}
