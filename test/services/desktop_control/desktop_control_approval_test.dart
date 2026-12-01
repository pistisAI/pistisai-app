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

/// Audit service whose writes can be made to fail for chosen actions.
class _Audit extends AgentActionAuditService {
  _Audit(LocalBrain db) : super(database: db);
  final Set<String> failActions = <String>{};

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
    if (failActions.contains(action)) throw StateError('audit write failed');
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

void main() {
  late Directory dir;
  late LocalBrain db;
  late _Audit audit;
  late FakeDesktopBackend backend;
  late ApprovalGateService gate;
  late DesktopControlService service;

  const typeAct = DesktopAct(
    kind: DesktopActKind.typeText,
    targetApp: 'editor',
    targetRole: 'text',
    targetName: 'body',
    text:
        'SECRET TYPED TEXT, all of it, including a very long tail '
        'that must reach the person unshortened',
  );
  const hermes = Requester.harness('hermes');

  DesktopControlService build({
    DesktopControlBackend? useBackend,
    ApprovalGateService? useGate,
  }) => DesktopControlService(
    backend: useBackend ?? backend,
    consentStore: FileDesktopControlConsentStore(
      supportDir: () async => dir.path,
    ),
    audit: audit,
    approvalGate: useGate ?? gate,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('desktop_control_approval');
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = _Audit(db);
    backend = FakeDesktopBackend();
    gate = ApprovalGateService(approvalTimeout: const Duration(seconds: 30));
    service = build();
  });

  tearDown(() async {
    service.dispose();
    gate.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<void> grantInput() async {
    await service.setConsent(DesktopConsentKey.screenRead, true);
    await service.setConsent(DesktopConsentKey.inputControl, true);
  }

  /// Waits until a card is pending, then returns it.
  Future<CriticalAction> nextCard([ApprovalGateService? g]) async {
    final target = g ?? gate;
    for (var i = 0; i < 200; i++) {
      if (target.pendingRequests.isNotEmpty) {
        return target.pendingRequests.first;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('no approval card appeared');
  }

  Future<List<AgentActionAuditEntry>> rowsOldestFirst() async =>
      (await audit.list()).reversed.toList();

  Map<String, dynamic> detailsOf(AgentActionAuditEntry row) =>
      jsonDecode(row.detailsJson!) as Map<String, dynamic>;

  group('default policy', () {
    test('read-only by default: acts are refused without a card', () async {
      final result = await service.act(typeAct, by: const Requester.user());
      expect(result.landing, ActLanding.refused);
      expect(result.reason, 'read_only');
      expect(gate.pendingRequests, isEmpty);
      expect(gate.auditTrail, isEmpty);
      expect(backend.totalCalls, 0);
      final row = (await audit.list()).single;
      expect(row.action, 'desktop.blocked');
      expect(detailsOf(row)['reason'], 'read_only');
    });

    test('screen read alone is still read-only', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final result = await service.act(typeAct, by: hermes);
      expect(result.reason, 'read_only');
      expect(gate.pendingRequests, isEmpty);
      expect(backend.actCalls, 0);
    });

    test('reads pass with consent and need no approval card', () async {
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final shot = await service.read(
        const ReadRequest.screen(),
        by: const Requester.user(),
      );
      final windows = await service.read(
        const ReadRequest.windows(),
        by: const Requester.user(),
      );
      expect(shot.isOk, isTrue);
      expect(windows.isOk, isTrue);
      expect(gate.pendingRequests, isEmpty);
      expect(gate.auditTrail, isEmpty);
      expect(backend.actCalls, 0);
    });

    test('an invalid act is refused without a card', () async {
      await grantInput();
      final result = await service.act(
        const DesktopAct(kind: DesktopActKind.typeText, text: ''),
        by: hermes,
      );
      expect(result.reason, 'invalid_act');
      final chord = await service.act(
        const DesktopAct(kind: DesktopActKind.keyChord),
        by: hermes,
      );
      expect(chord.reason, 'invalid_act');
      expect(gate.pendingRequests, isEmpty);
      expect(backend.actCalls, 0);
    });

    test(
      'an unsupported or blocked backend is refused without a card',
      () async {
        final unsupported = build(
          useBackend: const UnsupportedDesktopBackend(),
        );
        await unsupported.setConsent(DesktopConsentKey.screenRead, true);
        await unsupported.setConsent(DesktopConsentKey.inputControl, true);
        final result = await unsupported.act(typeAct, by: hermes);
        expect(result.reason, 'unsupported');
        expect(gate.pendingRequests, isEmpty);

        backend.status = <DesktopCapability, CapabilityStatus>{
          for (final c in DesktopCapability.values)
            c: c == DesktopCapability.inputControl
                ? CapabilityStatus.needsOsPermission
                : CapabilityStatus.available,
        };
        await grantInput();
        final blocked = await service.act(typeAct, by: hermes);
        expect(blocked.reason, 'needs_os_permission');
        expect(backend.actCalls, 0);
      },
    );
  });

  group('approval', () {
    test('approve executes once, with audit rows and a full card', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      final card = await nextCard();

      // The card is the gate's, one act, never auto-approved.
      expect(card.category, CriticalActionCategory.desktopInput);
      expect(card.requiresApproval, isTrue);
      expect(card.inline, isFalse);
      expect(gate.requiresApproval(card), isTrue);
      expect(card.details[DesktopInputApprovalKeys.app], 'editor');
      expect(card.details[DesktopInputApprovalKeys.window], 'notes.txt');
      expect(card.details[DesktopInputApprovalKeys.actKind], 'typeText');
      expect(card.details[DesktopInputApprovalKeys.targetRole], 'text');
      expect(card.details[DesktopInputApprovalKeys.targetName], 'body');
      expect(card.details[DesktopInputApprovalKeys.requester], 'hermes');
      // The full text, not shortened.
      expect(card.details[DesktopInputApprovalKeys.text], typeAct.text);
      // Nothing ran while the card is open.
      expect(backend.actCalls, 0);

      gate.resolve(card.id, ApprovalVerdict.approved);
      final result = await future;

      expect(result.landing, ActLanding.verified);
      expect(result.executed, isTrue);
      expect(result.reason, isNull);
      expect(result.approvalId, card.id);
      expect(backend.actCalls, 1);
      expect(backend.acted.single, same(typeAct));

      final rows = await rowsOldestFirst();
      final acts = rows.where((r) => r.action.startsWith('desktop.act'));
      expect(acts.map((r) => r.action).toList(), <String>[
        'desktop.act.requested',
        'desktop.act.approved',
        'desktop.act',
      ]);
      for (final row in acts) {
        expect(row.agentId, 'hermes');
        expect(detailsOf(row)['approval_id'], card.id);
        expect(detailsOf(row)['text_length'], typeAct.text!.length);
      }
      final requested = acts.first;
      expect(requested.authorizationStatus, AgentAuditAuthorization.pending);
      expect(requested.authorizedBy, 'none');
      expect(acts.elementAt(1).authorizedBy, 'user');
      final executed = acts.last;
      expect(executed.outcome, AgentAuditOutcome.success);
      expect(executed.authorizedBy, 'user');
      expect(detailsOf(executed)['landing'], 'verified');
    });

    test('a key chord card shows the chord', () async {
      await grantInput();
      final future = service.act(
        const DesktopAct(kind: DesktopActKind.keyChord, keys: 'ctrl+shift+s'),
        by: const Requester.user(),
      );
      final card = await nextCard();
      expect(card.details[DesktopInputApprovalKeys.keys], 'ctrl+shift+s');
      expect(card.details.containsKey(DesktopInputApprovalKeys.text), isFalse);
      gate.resolve(card.id, ApprovalVerdict.approved);
      expect((await future).executed, isTrue);
    });

    test('one approval covers one act, the next act asks again', () async {
      await grantInput();
      final first = service.act(typeAct, by: hermes);
      final card1 = await nextCard();
      gate.resolve(card1.id, ApprovalVerdict.approved);
      await first;

      final second = service.act(typeAct, by: hermes);
      final card2 = await nextCard();
      expect(card2.id, isNot(card1.id));
      expect(backend.actCalls, 1);
      gate.resolve(card2.id, ApprovalVerdict.denied);
      expect((await second).reason, 'approval_denied');
      expect(backend.actCalls, 1);
    });

    test(
      'there is no auto-approve path: nothing runs until a person answers',
      () async {
        await grantInput();
        // Even an action that claims it needs no approval is held by the gate.
        expect(
          gate.requiresApproval(
            CriticalAction(
              category: CriticalActionCategory.desktopInput,
              title: 't',
              summary: 's',
            ),
          ),
          isTrue,
        );
        final future = service.act(typeAct, by: hermes);
        final card = await nextCard();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(backend.actCalls, 0);
        expect(gate.pendingRequests, hasLength(1));
        expect(gate.auditTrail, isEmpty);
        gate.resolve(card.id, ApprovalVerdict.denied);
        await future;
        expect(backend.actCalls, 0);
      },
    );

    test('deny refuses, never calls the backend, and is audited', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      final card = await nextCard();
      gate.resolve(card.id, ApprovalVerdict.denied, note: 'denied by user');
      final result = await future;

      expect(result.landing, ActLanding.refused);
      expect(result.reason, 'approval_denied');
      expect(backend.actCalls, 0);
      final rows = (await rowsOldestFirst())
          .where((r) => r.action.startsWith('desktop.act'))
          .toList();
      expect(rows.map((r) => r.action).toList(), <String>[
        'desktop.act.requested',
        'desktop.act.denied',
      ]);
      expect(rows.last.authorizedBy, 'user');
      expect(rows.last.authorizationStatus, AgentAuditAuthorization.denied);
      expect(detailsOf(rows.last)['reason'], 'approval_denied');
    });

    test('a timeout denies', () async {
      final quick = ApprovalGateService(
        approvalTimeout: const Duration(milliseconds: 50),
      );
      addTearDown(quick.dispose);
      final s = build(useGate: quick);
      addTearDown(s.dispose);
      await s.setConsent(DesktopConsentKey.screenRead, true);
      await s.setConsent(DesktopConsentKey.inputControl, true);

      final result = await s.act(typeAct, by: hermes);
      expect(result.landing, ActLanding.refused);
      expect(result.reason, 'approval_timeout');
      expect(backend.actCalls, 0);
      final denied = (await audit.list()).first;
      expect(denied.action, 'desktop.act.denied');
      expect(denied.authorizedBy, 'none');
      expect(detailsOf(denied)['reason'], 'approval_timeout');
    });

    test('a disposed gate denies a pending act', () async {
      final other = ApprovalGateService();
      final s = build(useGate: other);
      addTearDown(s.dispose);
      await s.setConsent(DesktopConsentKey.screenRead, true);
      await s.setConsent(DesktopConsentKey.inputControl, true);
      final future = s.act(typeAct, by: hermes);
      await nextCard(other);
      other.dispose();
      final result = await future;
      expect(result.reason, 'approval_denied');
      expect(backend.actCalls, 0);
    });

    test('an undescribable target is refused without asking', () async {
      await grantInput();
      for (final target in <ResolvedTarget?>[
        null,
        const ResolvedTarget(app: 'editor', window: 'w'),
        const ResolvedTarget(app: 'editor', role: 'text', name: 'body'),
        const ResolvedTarget(window: 'w', role: 'text'),
      ]) {
        backend.target = target;
        final result = await service.act(typeAct, by: hermes);
        expect(result.reason, 'target_not_described');
        expect(gate.pendingRequests, isEmpty);
      }
      expect(backend.actCalls, 0);
      final row = (await audit.list()).first;
      expect(row.action, 'desktop.blocked');
      expect(detailsOf(row)['reason'], 'target_not_described');
    });

    test('a target that changed after approval is refused', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      final card = await nextCard();
      backend.target = const ResolvedTarget(
        app: 'bank',
        window: 'transfer',
        role: 'button',
        name: 'send',
      );
      gate.resolve(card.id, ApprovalVerdict.approved);
      final result = await future;
      expect(result.reason, 'target_changed');
      expect(backend.actCalls, 0);
      final row = (await audit.list()).first;
      expect(row.action, 'desktop.blocked');
      expect(detailsOf(row)['approval_id'], card.id);
    });

    test('a failed landing is a failed act, audited as a failure', () async {
      await grantInput();
      backend.landing = ActLanding.failed;
      final future = service.act(typeAct, by: hermes);
      gate.resolve((await nextCard()).id, ApprovalVerdict.approved);
      final result = await future;
      expect(result.landing, ActLanding.failed);
      expect(result.executed, isFalse);
      final row = (await audit.list()).first;
      expect(row.action, 'desktop.act');
      expect(row.outcome, AgentAuditOutcome.failure);
    });

    test('an unverified landing is reported as such', () async {
      await grantInput();
      backend.landing = ActLanding.dispatchedUnverified;
      final future = service.act(typeAct, by: hermes);
      gate.resolve((await nextCard()).id, ApprovalVerdict.approved);
      final result = await future;
      expect(result.landing, ActLanding.dispatchedUnverified);
      expect(result.executed, isTrue);
      expect(
        detailsOf((await audit.list()).first)['landing'],
        'dispatchedUnverified',
      );
    });
  });

  group('revocation', () {
    test('revoking input control while pending denies and refuses', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      await nextCard();
      await service.setConsent(DesktopConsentKey.inputControl, false);
      final result = await future;
      expect(result.reason, 'consent_revoked');
      expect(backend.actCalls, 0);
      expect(gate.pendingRequests, isEmpty);
      expect((await service.consent()).inputControl, isFalse);
      final rows = (await rowsOldestFirst())
          .where((r) => r.action.startsWith('desktop.act'))
          .map((r) => r.action)
          .toList();
      expect(rows, <String>['desktop.act.requested', 'desktop.act.denied']);
    });

    test('revoking screen read while pending denies and refuses', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      await nextCard();
      await service.setConsent(DesktopConsentKey.screenRead, false);
      expect((await future).reason, 'consent_revoked');
      expect(backend.actCalls, 0);
    });

    test(
      'stop denies every pending approval and revokes input control',
      () async {
        await grantInput();
        final a = service.act(typeAct, by: hermes);
        await nextCard();
        final b = service.act(typeAct, by: const Requester.user());
        for (var i = 0; i < 200 && gate.pendingRequests.length < 2; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(gate.pendingRequests, hasLength(2));

        final change = await service.stop();
        expect(change.applied, isTrue);
        expect((await a).reason, 'stopped');
        expect((await b).reason, 'stopped');
        expect(gate.pendingRequests, isEmpty);
        expect(backend.actCalls, 0);
        expect((await service.consent()).inputControl, isFalse);
        // Later acts are read-only again.
        expect((await service.act(typeAct, by: hermes)).reason, 'read_only');
      },
    );

    test('an approval that arrives with a revocation does not run', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      final card = await nextCard();
      // The person approves and, at once, input control is switched off.
      gate.resolve(card.id, ApprovalVerdict.approved);
      final revoke = service.setConsent(DesktopConsentKey.inputControl, false);
      final result = await future;
      await revoke;
      expect(result.landing, ActLanding.refused);
      expect(result.reason, 'consent_revoked');
      expect(backend.actCalls, 0);
    });

    test(
      'consent revoked after the card opened but before approval is seen',
      () async {
        await grantInput();
        final future = service.act(typeAct, by: hermes);
        final card = await nextCard();
        // Revoke without the service cancelling the card, as when the store is
        // changed by another path: the recheck after approval still refuses.
        final store = FileDesktopControlConsentStore(
          supportDir: () async => dir.path,
        );
        await store.write(const DesktopConsent(screenRead: true));
        gate.resolve(card.id, ApprovalVerdict.approved);
        final result = await future;
        expect(result.reason, 'consent_revoked');
        expect(backend.actCalls, 0);
      },
    );

    test(
      'a revocation of another switch leaves a pending card alone',
      () async {
        await grantInput();
        final future = service.act(typeAct, by: hermes);
        final card = await nextCard();
        await service.setConsent(DesktopConsentKey.harnessShare, false);
        expect(gate.pendingRequests, hasLength(1));
        gate.resolve(card.id, ApprovalVerdict.approved);
        expect((await future).executed, isTrue);
      },
    );

    test('dispose denies a pending act and refuses later ones', () async {
      await grantInput();
      final future = service.act(typeAct, by: hermes);
      await nextCard();
      service.dispose();
      expect((await future).reason, 'disposed');
      expect(gate.pendingRequests, isEmpty);
      expect((await service.act(typeAct, by: hermes)).reason, 'disposed');
      expect(backend.actCalls, 0);
    });
  });

  group('audit is required', () {
    test('no requested row means no card and no act', () async {
      await grantInput();
      audit.failActions.add('desktop.act.requested');
      final result = await service.act(typeAct, by: hermes);
      expect(result.reason, 'audit_failed');
      expect(gate.pendingRequests, isEmpty);
      expect(backend.actCalls, 0);
    });

    test('no approved row means the approved act does not run', () async {
      await grantInput();
      audit.failActions.add('desktop.act.approved');
      final future = service.act(typeAct, by: hermes);
      gate.resolve((await nextCard()).id, ApprovalVerdict.approved);
      final result = await future;
      expect(result.reason, 'audit_failed');
      expect(backend.actCalls, 0);
    });

    test('a missing result row is reported after the act ran', () async {
      await grantInput();
      audit.failActions.add('desktop.act');
      final future = service.act(typeAct, by: hermes);
      gate.resolve((await nextCard()).id, ApprovalVerdict.approved);
      final result = await future;
      expect(result.landing, ActLanding.verified);
      expect(result.reason, 'audit_failed');
      expect(backend.actCalls, 1);
    });

    test(
      'details keys stay in the allowlist and never carry content',
      () async {
        await grantInput();
        backend.target = const ResolvedTarget(
          app: 'editor',
          window: 'SECRET WINDOW TITLE',
          role: 'text',
          name: 'SECRET TARGET NAME',
        );
        final approved = service.act(typeAct, by: hermes);
        gate.resolve((await nextCard()).id, ApprovalVerdict.approved);
        await approved;
        final denied = service.act(typeAct, by: hermes);
        gate.resolve((await nextCard()).id, ApprovalVerdict.denied);
        await denied;
        final stopped = service.act(typeAct, by: hermes);
        await nextCard();
        await service.stop();
        await stopped;

        final rows = await audit.list();
        expect(
          rows.where((r) => r.action.startsWith('desktop.act')).length,
          greaterThanOrEqualTo(7),
        );
        for (final row in rows) {
          final raw = row.detailsJson!;
          expect(
            desktopAuditDetailKeys.containsAll(detailsOf(row).keys),
            isTrue,
            reason: 'unexpected keys in ${detailsOf(row).keys}',
          );
          for (final secret in <String>[
            'SECRET TYPED TEXT',
            'SECRET WINDOW TITLE',
            'SECRET TARGET NAME',
          ]) {
            expect(raw.contains(secret), isFalse);
            expect(row.dataTouched.contains(secret), isFalse);
          }
          // An act is never recorded as auto allowed.
          expect(
            row.authorizationStatus,
            isNot(AgentAuditAuthorization.autoAllowed),
          );
        }
        // The gate's own trail names no typed text or window title either.
        for (final entry in gate.auditTrail) {
          expect(entry.action.title.contains('SECRET'), isFalse);
          expect(entry.action.summary.contains('SECRET'), isFalse);
        }
      },
    );
  });
}
