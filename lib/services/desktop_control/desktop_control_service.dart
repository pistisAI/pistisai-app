import 'package:pistisai/services/agent_action_audit_service.dart';

import 'desktop_control_backend.dart';
import 'desktop_control_consent_store.dart';
import 'desktop_control_models.dart';

/// Audit actions written by [DesktopControlService].
abstract final class DesktopAuditAction {
  static const String consent = 'desktop.consent';
  static const String read = 'desktop.read';
  static const String blocked = 'desktop.blocked';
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
/// In this slice acts are always refused (`approval_not_wired`): the approval
/// gate is wired in a later slice.
class DesktopControlService {
  DesktopControlService({
    required DesktopControlBackend backend,
    required DesktopControlConsentStore consentStore,
    required AgentActionAuditService audit,
  })  : _backend = backend,
        _store = consentStore,
        _audit = audit;

  final DesktopControlBackend _backend;
  final DesktopControlConsentStore _store;
  final AgentActionAuditService _audit;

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
      DesktopConsent c, DesktopConsentKey key, bool value) {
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
  Future<ConsentChangeResult> setConsent(
    DesktopConsentKey key,
    bool granted,
  ) =>
      _locked(() async {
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
              applied: false, reason: 'requires_screen_read');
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
                applied: true, reason: 'persist_failed');
          }
          // A failed write may leave the new state behind; put it back.
          try {
            await _store.write(current);
          } catch (_) {
            _forcedOff.add(key);
          }
          return const ConsentChangeResult(
              applied: false, reason: 'persist_failed');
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
          return const ConsentChangeResult(
              applied: false, reason: 'audit_failed');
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
  ) =>
      <DesktopConsentKey>{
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
              reason: 'consent_required');
          return const ReadResult.denied(
              ReadStatus.consentRequired, 'consent_required');
        }
        if (by.isHarness && !consent.harnessShare) {
          await _auditBlocked(
              capability: capability.wireName,
              requester: by,
              reason: 'harness_share_required');
          return const ReadResult.denied(
              ReadStatus.consentRequired, 'harness_share_required');
        }

        // Policy: reads are allowed once consent is on. Ask the backend
        // whether the capability can work at all.
        final CapabilityStatus? status;
        try {
          status = (await _backend.probe())[capability];
        } catch (_) {
          await _auditRead(capability, by, outcome: AgentAuditOutcome.failure,
              reason: 'backend_error');
          return const ReadResult.denied(ReadStatus.failed, 'backend_error');
        }
        if (status != CapabilityStatus.available) {
          final reason = status == CapabilityStatus.needsOsPermission
              ? 'needs_os_permission'
              : 'unsupported';
          await _auditBlocked(
              capability: capability.wireName, requester: by, reason: reason);
          return ReadResult.denied(
              status == CapabilityStatus.needsOsPermission
                  ? ReadStatus.blocked
                  : ReadStatus.unsupported,
              reason);
        }

        ReadResult result;
        try {
          switch (capability) {
            case DesktopCapability.screenRead:
              result = ReadResult.ok(
                  frame: await _backend.capture(
                      request.target ?? const CaptureTarget.screen()));
            case DesktopCapability.uiTreeRead:
              final window = request.window;
              if (window == null) {
                result = const ReadResult.denied(
                    ReadStatus.failed, 'missing_window');
              } else {
                result = ReadResult.ok(tree: await _backend.uiTree(window));
              }
            case DesktopCapability.windowList:
              result = ReadResult.ok(windows: await _backend.windows());
            case DesktopCapability.inputControl:
              result =
                  const ReadResult.denied(ReadStatus.failed, 'not_a_read');
          }
        } catch (_) {
          await _auditRead(capability, by, outcome: AgentAuditOutcome.failure,
              reason: 'backend_error');
          return const ReadResult.denied(ReadStatus.failed, 'backend_error');
        }

        if (!result.isOk) {
          await _auditRead(capability, by, outcome: AgentAuditOutcome.failure,
              reason: result.reason);
          return result;
        }
        final audited = await _auditRead(capability, by,
            outcome: AgentAuditOutcome.success);
        if (!audited) {
          // Every read is audited; without the row the data is dropped.
          return const ReadResult.denied(ReadStatus.failed, 'audit_failed');
        }
        return result;
      });

  /// Acts are always refused in this slice: the approval gate is not wired.
  /// Nothing reaches the backend, and the refusal is audited.
  Future<ActLanding> act(DesktopAct act, {required Requester by}) =>
      _locked(() async {
        final consent = await _effective();
        final reason =
            consent.inputControl ? 'approval_not_wired' : 'read_only';
        await _auditBlocked(
          capability: DesktopCapability.inputControl.wireName,
          requester: by,
          reason: reason,
          act: act,
        );
        return ActLanding.refused;
      });

  // ---- audit helpers ----

  Future<bool> _auditConsent(DesktopConsentKey key,
      {required bool granted}) async {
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
            capability: capability.wireName, requester: by, reason: reason),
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
  }) {
    final details = <String, dynamic>{
      'capability': capability,
      'backend': _backend.name,
      'requester': requester.name,
      if (reason != null) 'reason': reason,
      if (landing != null) 'landing': landing,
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
