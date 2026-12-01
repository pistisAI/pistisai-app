import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/desktop_control/desktop_control_backend.dart';
import 'package:pistisai/services/desktop_control/desktop_control_consent_store.dart';
import 'package:pistisai/services/desktop_control/desktop_control_models.dart';
import 'package:pistisai/services/desktop_control/desktop_control_service.dart';

import 'fake_desktop_backend.dart';

/// Audit service whose writes can be made to fail.
class _FlakyAudit extends AgentActionAuditService {
  _FlakyAudit(LocalBrain db) : super(database: db);
  bool fail = false;

  @override
  Future<int> record({
    required String action,
    required String dataTouched,
    required String authorizationStatus,
    required String outcome,
    String? agentId,
    String? authorizedBy,
    Map<String, dynamic>? details,
    DateTime? timestamp,
  }) {
    if (fail) throw StateError('audit write failed');
    return super.record(
      action: action,
      dataTouched: dataTouched,
      authorizationStatus: authorizationStatus,
      outcome: outcome,
      agentId: agentId,
      authorizedBy: authorizedBy,
      details: details,
      timestamp: timestamp,
    );
  }
}

/// Store whose writes can be made to fail while reads still work.
class _FailingWrites implements DesktopControlConsentStore {
  _FailingWrites(this._inner);
  final DesktopControlConsentStore _inner;
  bool fail = false;

  @override
  Future<DesktopConsent> read() => _inner.read();

  @override
  Future<void> write(DesktopConsent consent) {
    if (fail) throw const FileSystemException('write failed');
    return _inner.write(consent);
  }
}

void main() {
  late Directory dir;
  late File consentFile;
  late FileDesktopControlConsentStore store;
  late LocalBrain db;
  late _FlakyAudit audit;
  late FakeDesktopBackend backend;
  late _FailingWrites failingWrites;
  late ApprovalGateService gate;
  late DesktopControlService service;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('desktop_control_test');
    consentFile = File('${dir.path}/desktop-control/consent.json');
    store = FileDesktopControlConsentStore(supportDir: () async => dir.path);
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = _FlakyAudit(db);
    backend = FakeDesktopBackend();
    gate = ApprovalGateService(approvalTimeout: const Duration(seconds: 5));
    failingWrites = _FailingWrites(store);
    service = DesktopControlService(
      backend: backend,
      consentStore: failingWrites,
      audit: audit,
      approvalGate: gate,
    );
  });

  tearDown(() async {
    service.dispose();
    gate.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<void> writeRaw(String content) async {
    await consentFile.parent.create(recursive: true);
    await consentFile.writeAsString(content);
  }

  Map<String, Object> valid({
    Object? version = 1,
    Object? screen = true,
    Object? tree = false,
    Object? input = false,
    Object? share = false,
  }) => <String, Object>{
    'version': version!,
    'screen_read': screen!,
    'ui_tree_read': tree!,
    'input_control': input!,
    'harness_share': share!,
  };

  group('consent store fails closed', () {
    test('a missing file means everything is off', () async {
      expect(await store.read(), DesktopConsent.off);
    });

    test('no support directory means off, and writing throws', () async {
      final s = FileDesktopControlConsentStore(supportDir: () async => null);
      expect(await s.read(), DesktopConsent.off);
      await expectLater(
        s.write(const DesktopConsent(screenRead: true)),
        throwsA(anything),
      );
    });

    test('a throwing support directory means off', () async {
      final s = FileDesktopControlConsentStore(
        supportDir: () async => throw StateError('x'),
      );
      expect(await s.read(), DesktopConsent.off);
    });

    test('an unreadable file (a directory) means off', () async {
      await Directory(consentFile.path).create(recursive: true);
      expect(await store.read(), DesktopConsent.off);
    });

    test('malformed JSON means off', () async {
      await writeRaw('{not json');
      expect(await store.read(), DesktopConsent.off);
    });

    test('a non-object root means off', () async {
      await writeRaw('[true]');
      expect(await store.read(), DesktopConsent.off);
    });

    test('an unknown version means off', () async {
      await writeRaw(jsonEncode(valid(version: 2)));
      expect(await store.read(), DesktopConsent.off);
      await writeRaw(jsonEncode(valid(version: '1')));
      expect(await store.read(), DesktopConsent.off);
    });

    test('a wrong-typed value turns everything off', () async {
      await writeRaw(jsonEncode(valid(screen: 'true', tree: true)));
      expect(await store.read(), DesktopConsent.off);
      await writeRaw(jsonEncode(valid(tree: 1)));
      expect(await store.read(), DesktopConsent.off);
    });

    test('a missing key turns everything off', () async {
      final m = valid()..remove('harness_share');
      await writeRaw(jsonEncode(m));
      expect(await store.read(), DesktopConsent.off);
    });

    test('input_control without screen_read is off', () async {
      await writeRaw(jsonEncode(valid(screen: false, input: true)));
      expect(await store.read(), DesktopConsent.off);
    });

    test('a valid file is read back', () async {
      await writeRaw(jsonEncode(valid(tree: true, input: true)));
      final c = await store.read();
      expect(c.screenRead, isTrue);
      expect(c.uiTreeRead, isTrue);
      expect(c.inputControl, isTrue);
      expect(c.harnessShare, isFalse);
    });

    test('write is atomic and leaves no temp file', () async {
      await store.write(const DesktopConsent(screenRead: true));
      expect(await store.read(), const DesktopConsent(screenRead: true));
      final names = consentFile.parent
          .listSync()
          .map((e) => e.path.split(Platform.pathSeparator).last)
          .toList();
      expect(names, <String>['consent.json']);
    });
  });

  group('consent changes', () {
    test('a grant is written, audited and in effect', () async {
      final r = await service.setConsent(DesktopConsentKey.screenRead, true);
      expect(r.applied, isTrue);
      expect((await service.consent()).screenRead, isTrue);
      expect((await store.read()).screenRead, isTrue);
      final rows = await audit.list();
      expect(rows.single.action, 'desktop.consent');
    });

    test('input_control requires screen_read', () async {
      final r = await service.setConsent(DesktopConsentKey.inputControl, true);
      expect(r.applied, isFalse);
      expect(r.reason, 'requires_screen_read');
      expect(await store.read(), DesktopConsent.off);
    });

    test('revoking screen_read also revokes input_control', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      await service.setConsent(DesktopConsentKey.inputControl, true);
      await service.setConsent(DesktopConsentKey.screenRead, false);
      final c = await store.read();
      expect(c.screenRead, isFalse);
      expect(c.inputControl, isFalse);
    });

    test('a failed audit write reverts a grant', () async {
      audit.fail = true;
      final r = await service.setConsent(DesktopConsentKey.screenRead, true);
      expect(r.applied, isFalse);
      expect(r.reason, 'audit_failed');
      expect(await store.read(), DesktopConsent.off);
      expect((await service.consent()).screenRead, isFalse);
    });

    test('a failed audit write does not stop a revocation', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      audit.fail = true;
      final r = await service.setConsent(DesktopConsentKey.screenRead, false);
      expect(r.applied, isTrue);
      expect(await store.read(), DesktopConsent.off);
      expect((await service.consent()).screenRead, isFalse);
    });

    test('a revocation takes effect even when it cannot be written', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      failingWrites.fail = true;
      final r = await service.setConsent(DesktopConsentKey.screenRead, false);
      expect(r.applied, isTrue);
      expect(r.reason, 'persist_failed');
      // The file still says on, but the revocation is in effect.
      expect((await store.read()).screenRead, isTrue);
      expect((await service.consent()).screenRead, isFalse);
      expect((await service.consent()).inputControl, isFalse);
    });
  });

  group('reads', () {
    test('no backend call is made without consent', () async {
      final r = await service.read(
        const ReadRequest.screen(),
        by: const Requester.user(),
      );
      expect(r.status, ReadStatus.consentRequired);
      await service.read(
        const ReadRequest.windows(),
        by: const Requester.user(),
      );
      await service.read(
        const ReadRequest.uiTree(WindowRef(id: 'w')),
        by: const Requester.user(),
      );
      await service.act(
        const DesktopAct(kind: DesktopActKind.click),
        by: const Requester.user(),
      );
      expect(backend.totalCalls, 0);
      final rows = await audit.list();
      expect(rows.length, 4);
      expect(rows.every((e) => e.action == 'desktop.blocked'), isTrue);
    });

    test('a harness needs harness_share as well', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final r = await service.read(
        const ReadRequest.screen(),
        by: const Requester.harness('hermes'),
      );
      expect(r.status, ReadStatus.consentRequired);
      expect(r.reason, 'harness_share_required');
      expect(backend.totalCalls, 0);
      await service.setConsent(DesktopConsentKey.harnessShare, true);
      final ok = await service.read(
        const ReadRequest.screen(),
        by: const Requester.harness('hermes'),
      );
      expect(ok.isOk, isTrue);
    });

    test('a consented read reaches the backend and is audited', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final r = await service.read(
        const ReadRequest.screen(),
        by: const Requester.user(),
      );
      expect(r.isOk, isTrue);
      expect(backend.captureCalls, 1);
      final rows = await audit.list();
      expect(rows.first.action, 'desktop.read');
      expect(rows.first.dataTouched, 'desktop:screen_read');
    });

    test('a read whose audit write fails returns no data', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      audit.fail = true;
      final r = await service.read(
        const ReadRequest.screen(),
        by: const Requester.user(),
      );
      expect(r.isOk, isFalse);
      expect(r.frame, isNull);
    });

    test('an unavailable capability is blocked and audited', () async {
      backend.status = <DesktopCapability, CapabilityStatus>{
        for (final c in DesktopCapability.values)
          c: CapabilityStatus.unsupported,
      };
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final r = await service.read(
        const ReadRequest.screen(),
        by: const Requester.user(),
      );
      expect(r.status, ReadStatus.unsupported);
      expect(backend.captureCalls, 0);
      expect((await audit.list()).first.action, 'desktop.blocked');
    });
  });

  group('acts', () {
    const act = DesktopAct(
      kind: DesktopActKind.typeText,
      targetApp: 'editor',
      targetRole: 'text',
      targetName: 'SECRET TARGET NAME',
      text: 'SECRET TYPED TEXT',
    );

    test('are refused and audited when input_control is off', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final result = await service.act(act, by: const Requester.user());
      expect(result.landing, ActLanding.refused);
      expect(result.reason, 'read_only');
      expect(backend.totalCalls, 0);
      expect(gate.pendingRequests, isEmpty);
      final row = (await audit.list()).first;
      expect(row.action, 'desktop.blocked');
      expect(jsonDecode(row.detailsJson!)['reason'], 'read_only');
    });
  });

  group('audit details', () {
    test('keys stay in the allowlist and never carry content', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      await service.setConsent(DesktopConsentKey.uiTreeRead, true);
      await service.setConsent(DesktopConsentKey.inputControl, true);
      await service.setConsent(DesktopConsentKey.harnessShare, true);
      const by = Requester.harness('hermes');
      await service.read(const ReadRequest.screen(), by: by);
      await service.read(const ReadRequest.windows(), by: by);
      await service.read(const ReadRequest.uiTree(WindowRef(id: 'w')), by: by);
      final pending = service.act(
        const DesktopAct(
          kind: DesktopActKind.typeText,
          targetApp: 'editor',
          targetRole: 'text',
          targetName: 'SECRET TARGET NAME',
          text: 'SECRET TYPED TEXT',
        ),
        by: by,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
      expect((await pending).executed, isTrue);
      await service.setConsent(DesktopConsentKey.harnessShare, false);
      await service.read(const ReadRequest.screen(), by: by);

      final rows = await audit.list();
      expect(rows.length, greaterThan(8));
      for (final row in rows) {
        final raw = row.detailsJson;
        expect(raw, isNotNull);
        final details = jsonDecode(raw!) as Map<String, dynamic>;
        expect(
          desktopAuditDetailKeys.containsAll(details.keys),
          isTrue,
          reason: 'unexpected keys in ${details.keys}',
        );
        for (final secret in <String>[
          'SECRET TYPED TEXT',
          'SECRET TARGET NAME',
          'SECRET WINDOW TITLE',
          'SECRET TREE TEXT',
        ]) {
          expect(raw.contains(secret), isFalse);
          expect(row.dataTouched.contains(secret), isFalse);
        }
      }
    });
  });

  group('production backend', () {
    test('reports every capability as unsupported', () async {
      final status = await const UnsupportedDesktopBackend().probe();
      expect(status.keys.toSet(), DesktopCapability.values.toSet());
      expect(
        status.values.every((s) => s == CapabilityStatus.unsupported),
        isTrue,
      );
    });

    test('a service on it never reads, even with consent', () async {
      final s = DesktopControlService(
        backend: const UnsupportedDesktopBackend(),
        consentStore: store,
        audit: audit,
        approvalGate: gate,
      );
      await s.setConsent(DesktopConsentKey.screenRead, true);
      final r = await s.read(
        const ReadRequest.screen(),
        by: const Requester.user(),
      );
      expect(r.status, ReadStatus.unsupported);
      expect(r.frame, isNull);
    });
  });
}
