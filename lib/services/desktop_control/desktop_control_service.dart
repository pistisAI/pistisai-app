import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:uuid/uuid.dart';

import 'desktop_control_backend.dart';
import 'desktop_control_consent_store.dart';
import 'desktop_control_models.dart';

/// Audit actions written by [DesktopControlService].
abstract final class DesktopAuditAction {
  static const String consent = 'desktop.consent';
  static const String read = 'desktop.read';
  static const String blocked = 'desktop.blocked';

  /// Written before the approval card opens.
  static const String actRequested = 'desktop.act.requested';

  /// A person approved this one act. Written before the backend runs.
  static const String actApproved = 'desktop.act.approved';

  /// A person denied the act, nobody answered in time, or the approval was
  /// cancelled by a revocation or stop.
  static const String actDenied = 'desktop.act.denied';

  /// The backend ran the act (the landing says whether it was verified).
  static const String act = 'desktop.act';
}

/// The only `details` keys the service ever writes (design section 4).
/// Never logged: pixels, image paths, UI-tree text, typed text (length only),
/// window titles, clipboard contents.
const Set<String> desktopAuditDetailKeys = <String>{
  'capability',
  'backend',
  'requester',
  'act_kind',
  'target_app',
  'target_role',
  'text_length',
  'landing',
  'approval_id',
  'reason',
};

/// A switch the person can change.
enum DesktopConsentKey {
  screenRead('screen_read'),
  uiTreeRead('ui_tree_read'),
  inputControl('input_control'),
  harnessShare('harness_share');

  const DesktopConsentKey(this.wireName);
  final String wireName;
}

class ConsentChangeResult {
  const ConsentChangeResult({required this.applied, this.reason});

  /// True when the change is in effect now.
  final bool applied;

  /// Why a grant was refused, or what went wrong beside an applied
  /// revocation (for example `persist_failed`).
  final String? reason;
}

/// App-owned desktop control. The single holder of the backend.
///
/// Every call runs consent, then policy, then the backend, then the audit log.
/// There is no agent loop here: nothing calls this service on its own, and
/// with no harness nothing autonomous happens.
///
/// Public API for a caller (the app UI now, the harness bridge later):
/// [capabilities], [consent], [setConsent], [stop], [read] and [act]. Reads and
/// acts take a [Requester]. Every act needs a person's approval through the
/// [ApprovalGateService], one act per approval; there is no auto-approved act.
class DesktopControlService {
  DesktopControlService({
    required this._backend,
    required DesktopControlConsentStore consentStore,
    required this._audit,
    required ApprovalGateService approvalGate,
    Uuid? uuid,
  }) : _store = consentStore,
       _gate = approvalGate,
       _uuid = uuid ?? const Uuid();

  final DesktopControlBackend _backend;
  final DesktopControlConsentStore _store;
  final AgentActionAuditService _audit;
  final ApprovalGateService _gate;
  final Uuid _uuid;

  /// Approval requests of acts that wait for a person, with the reason a
  /// revocation, stop or dispose cancelled them (null while still open).
  final Map<String, String?> _pendingApprovals = <String, String?>{};
  bool _disposed = false;

  /// Keys whose revocation could not be written. They stay off in memory so
  /// a revocation always takes effect.
  final Set<DesktopConsentKey> _forcedOff = <DesktopConsentKey>{};

  Future<void> _tail = Future<void>.value();

  /// Serializes consent changes and calls, so no call sees a grant whose
  /// audit row is still being written.
  Future<T> _locked<T>(Future<T> Function() body) {
    final previous = _tail;
    final done = Future<T>(() async {
      try {
        await previous;
      } catch (_) {}
      return body();
    });
    _tail = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  Future<DesktopConsent> _effective() async {
    var consent = await _store.read();
    for (final key in _forcedOff) {
      consent = _set(consent, key, false);
    }
    return consent.isValid ? consent : DesktopConsent.off;
  }

  /// What is in effect now.
  Future<DesktopConsent> consent() => _locked(_effective);

  /// What the backend reports. Only the probe; no consent needed to ask.
  Future<Map<DesktopCapability, CapabilityStatus>> capabilities() async {
    try {
      return await _backend.probe();
    } catch (_) {
      return <DesktopCapability, CapabilityStatus>{
        for (final c in DesktopCapability.values)
          c: CapabilityStatus.unsupported,
      };
    }
  }

  static DesktopConsent _set(
    DesktopConsent c,
    DesktopConsentKey key,
    bool value,
  ) {
    switch (key) {
      case DesktopConsentKey.screenRead:
        return c.copyWith(
          screenRead: value,
          // Input control requires screen read.
          inputControl: value ? c.inputControl : false,
        );
      case DesktopConsentKey.uiTreeRead:
        return c.copyWith(uiTreeRead: value);
      case DesktopConsentKey.inputControl:
        return c.copyWith(inputControl: value);
      case DesktopConsentKey.harnessShare:
        return c.copyWith(harnessShare: value);
    }
  }

  /// Changes one switch for the person. Order: write, read back, audit, then
  /// it takes effect. A grant whose audit write fails is reverted; a
  /// revocation always takes effect.
  Future<ConsentChangeResult> setConsent(DesktopConsentKey key, bool granted) {
    if (!granted &&
        (key == DesktopConsentKey.inputControl ||
            key == DesktopConsentKey.screenRead)) {
      // Not behind the lock: a revocation must not wait for a card, and the
      // act that waits on it must not outlive the consent it relies on.
      _cancelPendingApprovals('consent_revoked');
    }
    return _setConsent(key, granted);
  }

  /// The "Stop desktop control" path: denies every pending approval, then
  /// revokes input control. A revocation always takes effect.
  ///
  /// An act the backend is already running is not interrupted: the backend
  /// interface has no abort yet.
  Future<ConsentChangeResult> stop() {
    _cancelPendingApprovals('stopped');
    return _setConsent(DesktopConsentKey.inputControl, false);
  }

  /// Writes the `desktop.blocked` row for a bridge call that carried no
  /// token or a wrong one. Nothing else happens: no consent read, no backend
  /// call, no approval. Best effort, like every refusal row.
  Future<void> auditBridgeRejected() => _auditBlocked(
    capability: 'bridge',
    requester: const Requester.harness('unauthenticated'),
    reason: 'bad_token',
  );

  /// Denies every pending approval and refuses later acts.
  void dispose() {
    _disposed = true;
    _cancelPendingApprovals('disposed');
  }

  void _cancelPendingApprovals(String reason) {
    for (final id in _pendingApprovals.keys.toList(growable: false)) {
      _pendingApprovals[id] ??= reason;
      _gate.resolve(id, ApprovalVerdict.denied, note: 'denied ($reason)');
    }
  }

  Future<ConsentChangeResult> _setConsent(
    DesktopConsentKey key,
    bool granted,
  ) => _locked(() async {
    final current = await _effective();
    if (granted &&
        key == DesktopConsentKey.inputControl &&
        !current.screenRead) {
      await _auditBlocked(
        capability: key.wireName,
        requester: const Requester.user(),
        reason: 'requires_screen_read',
      );
      return const ConsentChangeResult(
        applied: false,
        reason: 'requires_screen_read',
      );
    }
    final next = _set(current, key, granted);

    try {
      await _store.write(next);
    } catch (_) {
      if (!granted) {
        // The file may not say off, so keep it off in memory.
        _forcedOff.addAll(_revokedKeys(current, next, key));
        await _auditConsent(key, granted: false);
        return const ConsentChangeResult(
          applied: true,
          reason: 'persist_failed',
        );
      }
      // A failed write may leave the new state behind; put it back.
      try {
        await _store.write(current);
      } catch (_) {
        _forcedOff.add(key);
      }
      return const ConsentChangeResult(
        applied: false,
        reason: 'persist_failed',
      );
    }
    // The file now holds the effective state.
    _forcedOff.clear();

    final audited = await _auditConsent(key, granted: granted);
    if (!audited && granted) {
      try {
        await _store.write(current);
        _forcedOff.clear();
      } catch (_) {
        // The revert failed: keep the grant off in memory.
        _forcedOff.add(key);
      }
      return const ConsentChangeResult(applied: false, reason: 'audit_failed');
    }
    return const ConsentChangeResult(applied: true);
  });

  static bool _isOn(DesktopConsent c, DesktopConsentKey key) {
    switch (key) {
      case DesktopConsentKey.screenRead:
        return c.screenRead;
      case DesktopConsentKey.uiTreeRead:
        return c.uiTreeRead;
      case DesktopConsentKey.inputControl:
        return c.inputControl;
      case DesktopConsentKey.harnessShare:
        return c.harnessShare;
    }
  }

  /// Keys that a revocation of [key] turns off, including the cascade.
  static Set<DesktopConsentKey> _revokedKeys(
    DesktopConsent before,
    DesktopConsent after,
    DesktopConsentKey key,
  ) => <DesktopConsentKey>{
    for (final k in DesktopConsentKey.values)
      if (_isOn(before, k) && !_isOn(after, k)) k,
    key,
  };

  /// Reads one capability. Pipeline: consent, policy, backend, audit.
  Future<ReadResult> read(ReadRequest request, {required Requester by}) =>
      _locked(() async {
        final capability = request.capability;
        final consent = await _effective();

        final needed = capability == DesktopCapability.uiTreeRead
            ? consent.uiTreeRead
            : consent.screenRead;
        if (!needed) {
          await _auditBlocked(
            capability: capability.wireName,
            requester: by,
            reason: 'consent_required',
          );
          return const ReadResult.denied(
            ReadStatus.consentRequired,
            'consent_required',
          );
        }
        if (by.isHarness && !consent.harnessShare) {
          await _auditBlocked(
            capability: capability.wireName,
            requester: by,
            reason: 'harness_share_required',
          );
          return const ReadResult.denied(
            ReadStatus.consentRequired,
            'harness_share_required',
          );
        }

        // Policy: reads are allowed once consent is on. Ask the backend
        // whether the capability can work at all.
        final CapabilityStatus? status;
        try {
          status = (await _backend.probe())[capability];
        } catch (_) {
          await _auditRead(
            capability,
            by,
            outcome: AgentAuditOutcome.failure,
            reason: 'backend_error',
          );
          return const ReadResult.denied(ReadStatus.failed, 'backend_error');
        }
        if (status != CapabilityStatus.available) {
          final reason = status == CapabilityStatus.needsOsPermission
              ? 'needs_os_permission'
              : 'unsupported';
          await _auditBlocked(
            capability: capability.wireName,
            requester: by,
            reason: reason,
          );
          return ReadResult.denied(
            status == CapabilityStatus.needsOsPermission
                ? ReadStatus.blocked
                : ReadStatus.unsupported,
            reason,
          );
        }

        ReadResult result;
        try {
          switch (capability) {
            case DesktopCapability.screenRead:
              result = ReadResult.ok(
                frame: await _backend.capture(
                  request.target ?? const CaptureTarget.screen(),
                ),
              );
            case DesktopCapability.uiTreeRead:
              final window = request.window;
              if (window == null) {
                result = const ReadResult.denied(
                  ReadStatus.failed,
                  'missing_window',
                );
              } else {
                result = ReadResult.ok(tree: await _backend.uiTree(window));
              }
            case DesktopCapability.windowList:
              result = ReadResult.ok(windows: await _backend.windows());
            case DesktopCapability.inputControl:
              result = const ReadResult.denied(ReadStatus.failed, 'not_a_read');
          }
        } catch (_) {
          await _auditRead(
            capability,
            by,
            outcome: AgentAuditOutcome.failure,
            reason: 'backend_error',
          );
          return const ReadResult.denied(ReadStatus.failed, 'backend_error');
        }

        if (!result.isOk) {
          await _auditRead(
            capability,
            by,
            outcome: AgentAuditOutcome.failure,
            reason: result.reason,
          );
          return result;
        }
        final audited = await _auditRead(
          capability,
          by,
          outcome: AgentAuditOutcome.success,
        );
        if (!audited) {
          // Every read is audited; without the row the data is dropped.
          return const ReadResult.denied(ReadStatus.failed, 'audit_failed');
        }
        return result;
      });

  /// Runs one act. Pipeline: consent, policy, the target is described, the
  /// request is audited, a person approves this one act, consent and target
  /// are checked again, the backend runs it once, the result is audited.
  ///
  /// The approval wait is outside the service lock so a revocation or stop
  /// can deny it. The backend is called only after an approval for this act.
  Future<ActResult> act(DesktopAct act, {required Requester by}) async {
    final prepared = await _locked(() => _prepareAct(act, by));
    final refusal = prepared.refusal;
    if (refusal != null) return refusal;
    final approvalId = prepared.approvalId!;
    final target = prepared.target!;

    ApprovalDecision? decision;
    try {
      final pending = _gate.requestApproval(
        _approvalAction(approvalId, act, target, by),
      );
      // The request is registered by now. A stop or revocation that came
      // between the two locks found nothing to deny, so deny it here.
      final cancelled = _pendingApprovals[approvalId];
      if (cancelled != null) {
        _gate.resolve(
          approvalId,
          ApprovalVerdict.denied,
          note: 'denied ($cancelled)',
        );
      }
      decision = await pending;
    } catch (_) {
      // No decision means no approval.
      decision = null;
    }
    return _locked(() => _finishAct(act, by, approvalId, target, decision));
  }

  Future<_PreparedAct> _prepareAct(DesktopAct act, Requester by) async {
    Future<_PreparedAct> refuse(String reason) async {
      await _auditBlocked(
        capability: DesktopCapability.inputControl.wireName,
        requester: by,
        reason: reason,
        act: act,
      );
      return _PreparedAct.refused(ActResult.refused(reason));
    }

    if (_disposed) return refuse('disposed');
    final consent = await _effective();
    if (!consent.inputControl) return refuse('read_only');
    if (!_isValidAct(act)) return refuse('invalid_act');

    final CapabilityStatus? status;
    try {
      status = (await _backend.probe())[DesktopCapability.inputControl];
    } catch (_) {
      return refuse('backend_error');
    }
    if (status != CapabilityStatus.available) {
      return refuse(
        status == CapabilityStatus.needsOsPermission
            ? 'needs_os_permission'
            : 'unsupported',
      );
    }

    final ResolvedTarget? target;
    try {
      target = await _backend.resolve(act);
    } catch (_) {
      return refuse('backend_error');
    }
    // An act the card cannot describe is denied without asking.
    if (target == null || !target.isDescribed) {
      return refuse('target_not_described');
    }

    final approvalId = _uuid.v4();
    final requested = await _auditAct(
      DesktopAuditAction.actRequested,
      act,
      by,
      approvalId: approvalId,
      authorization: AgentAuditAuthorization.pending,
      outcome: AgentAuditOutcome.success,
      authorizedBy: 'none',
    );
    if (!requested) {
      await _auditBlocked(
        capability: DesktopCapability.inputControl.wireName,
        requester: by,
        reason: 'audit_failed',
        act: act,
        approvalId: approvalId,
      );
      return _PreparedAct.refused(
        ActResult.refused('audit_failed', approvalId: approvalId),
      );
    }
    _pendingApprovals[approvalId] = null;
    return _PreparedAct.ready(approvalId, target);
  }

  Future<ActResult> _finishAct(
    DesktopAct act,
    Requester by,
    String approvalId,
    ResolvedTarget target,
    ApprovalDecision? decision,
  ) async {
    final cancelledBy = _pendingApprovals.remove(approvalId);

    Future<ActResult> blocked(String reason) async {
      await _auditBlocked(
        capability: DesktopCapability.inputControl.wireName,
        requester: by,
        reason: reason,
        act: act,
        approvalId: approvalId,
      );
      return ActResult.refused(reason, approvalId: approvalId);
    }

    final approved =
        decision != null &&
        decision.verdict == ApprovalVerdict.approved &&
        decision.requestId == approvalId;
    if (!approved) {
      final String reason;
      if (cancelledBy != null) {
        reason = cancelledBy;
      } else if (decision != null && decision.timedOut) {
        reason = 'approval_timeout';
      } else {
        reason = 'approval_denied';
      }
      final personDenied =
          cancelledBy == null &&
          decision != null &&
          !decision.timedOut &&
          decision.verdict == ApprovalVerdict.denied;
      await _auditAct(
        DesktopAuditAction.actDenied,
        act,
        by,
        approvalId: approvalId,
        authorization: AgentAuditAuthorization.denied,
        outcome: AgentAuditOutcome.blocked,
        authorizedBy: personDenied ? 'user' : 'none',
        reason: reason,
      );
      return ActResult.refused(reason, approvalId: approvalId);
    }

    // Consent may have been revoked while the card was open.
    if (_disposed) return blocked('disposed');
    if (cancelledBy != null) return blocked(cancelledBy);
    final consent = await _effective();
    if (!consent.inputControl) return blocked('consent_revoked');

    // The target is read again just before dispatch. If it changed, the
    // approved act no longer is the act the person saw.
    String? changed;
    try {
      final status = (await _backend.probe())[DesktopCapability.inputControl];
      if (status != CapabilityStatus.available) {
        changed = status == CapabilityStatus.needsOsPermission
            ? 'needs_os_permission'
            : 'unsupported';
      } else {
        final again = await _backend.resolve(act);
        if (again == null || again != target) changed = 'target_changed';
      }
    } catch (_) {
      changed = 'backend_error';
    }
    if (changed != null) return blocked(changed);

    final recorded = await _auditAct(
      DesktopAuditAction.actApproved,
      act,
      by,
      approvalId: approvalId,
      authorization: AgentAuditAuthorization.authorized,
      outcome: AgentAuditOutcome.success,
      authorizedBy: 'user',
    );
    // No row, no act: an approved act is on record before it runs.
    if (!recorded) return blocked('audit_failed');

    ActLanding landing;
    try {
      landing = await _backend.act(act);
    } catch (_) {
      landing = ActLanding.failed;
    }
    final dispatched =
        landing == ActLanding.verified ||
        landing == ActLanding.dispatchedUnverified;
    final failureReason = landing == ActLanding.failed
        ? 'backend_error'
        : landing == ActLanding.refused
        ? 'backend_refused'
        : null;
    final audited = await _auditAct(
      DesktopAuditAction.act,
      act,
      by,
      approvalId: approvalId,
      authorization: AgentAuditAuthorization.authorized,
      outcome: dispatched
          ? AgentAuditOutcome.success
          : AgentAuditOutcome.failure,
      authorizedBy: 'user',
      landing: landing,
      reason: failureReason,
    );
    return ActResult(
      landing,
      approvalId: approvalId,
      // The act already ran; report the row that is missing.
      reason: audited ? failureReason : 'audit_failed',
    );
  }

  static bool _isValidAct(DesktopAct act) {
    bool filled(String? v) => v != null && v.isNotEmpty;
    switch (act.kind) {
      case DesktopActKind.typeText:
        return filled(act.text);
      case DesktopActKind.keyChord:
        return filled(act.keys);
      case DesktopActKind.click:
      case DesktopActKind.scroll:
        return true;
    }
  }

  /// The card's content, kept in memory by the gate for the card. The title
  /// and summary (which the gate's own audit log keeps) name no typed text
  /// and no window title.
  CriticalAction _approvalAction(
    String id,
    DesktopAct act,
    ResolvedTarget target,
    Requester by,
  ) => CriticalAction(
    id: id,
    category: CriticalActionCategory.desktopInput,
    title: 'Desktop control: ${act.kind.name}',
    summary: 'Requested by ${by.name}.',
    requiresApproval: true,
    details: <String, dynamic>{
      DesktopInputApprovalKeys.requester: by.name,
      DesktopInputApprovalKeys.app: target.app,
      DesktopInputApprovalKeys.window: target.window,
      DesktopInputApprovalKeys.actKind: act.kind.name,
      DesktopInputApprovalKeys.targetRole: target.role,
      DesktopInputApprovalKeys.targetName: target.name,
      if (act.text != null) DesktopInputApprovalKeys.text: act.text,
      if (act.keys != null) DesktopInputApprovalKeys.keys: act.keys,
    },
  );

  // ---- audit helpers ----

  Future<bool> _auditConsent(
    DesktopConsentKey key, {
    required bool granted,
  }) async {
    try {
      await _audit.record(
        action: DesktopAuditAction.consent,
        dataTouched: 'desktop:${key.wireName}',
        authorizationStatus: AgentAuditAuthorization.authorized,
        outcome: AgentAuditOutcome.success,
        agentId: 'app',
        authorizedBy: 'user',
        details: _details(
          capability: key.wireName,
          requester: const Requester.user(),
          reason: granted ? 'granted' : 'revoked',
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _auditRead(
    DesktopCapability capability,
    Requester by, {
    required String outcome,
    String? reason,
  }) async {
    try {
      await _audit.record(
        action: DesktopAuditAction.read,
        dataTouched: 'desktop:${capability.wireName}',
        authorizationStatus: AgentAuditOutcome.success == outcome
            ? AgentAuditAuthorization.authorized
            : AgentAuditAuthorization.denied,
        outcome: outcome,
        agentId: by.name,
        authorizedBy: by.isHarness ? 'policy' : 'user',
        details: _details(
          capability: capability.wireName,
          requester: by,
          reason: reason,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _auditAct(
    String action,
    DesktopAct act,
    Requester by, {
    required String approvalId,
    required String authorization,
    required String outcome,
    required String authorizedBy,
    ActLanding? landing,
    String? reason,
  }) async {
    try {
      await _audit.record(
        action: action,
        dataTouched: 'desktop:${DesktopCapability.inputControl.wireName}',
        authorizationStatus: authorization,
        outcome: outcome,
        agentId: by.name,
        authorizedBy: authorizedBy,
        details: _details(
          capability: DesktopCapability.inputControl.wireName,
          requester: by,
          reason: reason,
          act: act,
          landing: landing?.name,
          approvalId: approvalId,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Best effort: a refusal stays a refusal when its audit row fails.
  Future<void> _auditBlocked({
    required String capability,
    required Requester requester,
    required String reason,
    DesktopAct? act,
    String? approvalId,
  }) async {
    try {
      await _audit.record(
        action: DesktopAuditAction.blocked,
        dataTouched: 'desktop:$capability',
        authorizationStatus: AgentAuditAuthorization.denied,
        outcome: AgentAuditOutcome.blocked,
        agentId: requester.name,
        authorizedBy: 'none',
        details: _details(
          capability: capability,
          requester: requester,
          reason: reason,
          act: act,
          landing: act == null ? null : ActLanding.refused.name,
          approvalId: approvalId,
        ),
      );
    } catch (_) {
      // Nothing more to do: the call is refused either way.
    }
  }

  static String _cap(String? value) {
    if (value == null) return '';
    return value.length <= 64 ? value : value.substring(0, 64);
  }

  Map<String, dynamic> _details({
    required String capability,
    required Requester requester,
    String? reason,
    DesktopAct? act,
    String? landing,
    String? approvalId,
  }) {
    final details = <String, dynamic>{
      'capability': capability,
      'backend': _backend.name,
      'requester': requester.name,
      'reason': ?reason,
      'landing': ?landing,
      'approval_id': ?approvalId,
      if (act != null) ...<String, dynamic>{
        'act_kind': act.kind.name,
        if (act.targetApp != null) 'target_app': _cap(act.targetApp),
        if (act.targetRole != null) 'target_role': _cap(act.targetRole),
        if (act.text != null) 'text_length': act.text!.length,
      },
    };
    assert(desktopAuditDetailKeys.containsAll(details.keys));
    return details;
  }
}

/// What phase one of an act decided: refuse now, or wait for a person.
class _PreparedAct {
  const _PreparedAct.refused(ActResult this.refusal)
    : approvalId = null,
      target = null;
  const _PreparedAct.ready(String this.approvalId, ResolvedTarget this.target)
    : refusal = null;

  final ActResult? refusal;
  final String? approvalId;
  final ResolvedTarget? target;
}
