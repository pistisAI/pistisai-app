import 'package:flutter/foundation.dart';

import 'package:pistisai/services/hermes/self_improvement_consent_store.dart';

/// Records that the user allowed or withdrew agent self-improvement.
typedef SelfImprovementAudit = Future<void> Function({required bool granted});

/// Owns the self-improvement consent (#1205).
///
/// Consent is enforced, not just remembered: [setConsent] writes the state the
/// Pistisai Hermes plugin reads before every tool call, reads it back, and
/// only then writes the audit entry. [granted] is true only when that state
/// says so. Every failure leaves it off.
class SelfImprovementConsentService extends ChangeNotifier {
  SelfImprovementConsentService({
    SelfImprovementConsentStore? stateStore,
    SelfImprovementAudit? recordAudit,
  })  : _stateStore = stateStore ?? FileSelfImprovementConsentStore(),
        _recordAudit = recordAudit;

  final SelfImprovementConsentStore _stateStore;
  final SelfImprovementAudit? _recordAudit;

  bool _granted = false;
  bool _stateFailed = false;
  bool _auditFailed = false;
  int _revision = 0;

  /// True when the state can be written where the plugin reads it.
  bool get available => _stateStore.available;

  /// True only while the state the plugin reads says allowed.
  bool get granted => available && _granted;

  /// The state could not be written, or did not read back as written.
  bool get stateFailed => _stateFailed;

  bool get auditFailed => _auditFailed;

  /// Reads the state the plugin enforces. The value shown never comes from
  /// anywhere else.
  Future<void> load() async {
    final revision = _revision;
    final allowed = available && await _stateStore.readAllowed();
    if (revision != _revision) return;
    _granted = allowed;
    notifyListeners();
  }

  /// Returns false, with the state as before (and off when it cannot be
  /// restored), when there is nowhere to write it, the write fails, the state
  /// does not read back as written, or granting cannot be audited. Withdrawing
  /// always takes effect.
  Future<bool> setConsent(bool allowed) async {
    _revision++;
    _stateFailed = false;
    _auditFailed = false;
    if (!available) {
      _granted = false;
      notifyListeners();
      return false;
    }
    final audit = _recordAudit;
    if (audit == null) {
      _auditFailed = true;
      await _settle();
      return false;
    }

    final previous = await _stateStore.readAllowed();
    try {
      await _stateStore.writeAllowed(allowed);
    } catch (_) {
      _stateFailed = true;
      await _settle();
      return false;
    }
    if (await _stateStore.readAllowed() != allowed) {
      await _restore(previous);
      _stateFailed = true;
      await _settle();
      return false;
    }
    try {
      await audit(granted: allowed);
    } catch (_) {
      if (allowed) await _restore(previous);
      _auditFailed = true;
      await _settle();
      return false;
    }
    _granted = allowed;
    notifyListeners();
    return true;
  }

  Future<void> _restore(bool previous) async {
    try {
      await _stateStore.writeAllowed(previous);
    } catch (_) {
      try {
        await _stateStore.writeAllowed(false);
      } catch (_) {
        // Nothing more to do; the reload below shows what is on disk.
      }
    }
  }

  Future<void> _settle() async {
    _granted = await _stateStore.readAllowed();
    notifyListeners();
  }
}
