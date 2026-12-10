import 'package:flutter/foundation.dart';

import 'agent_action_consent_store.dart';

/// Holds what the person has allowed for the irreversible agent actions (#1541).
///
/// The value always comes from [AgentActionConsentStore] (the same file the
/// consent resolver reads). Everything is off until loaded, and a failed read or
/// write leaves the value off / unchanged.
class AgentActionConsentService extends ChangeNotifier {
  AgentActionConsentService({required AgentActionConsentStore store})
      : _store = store; // ignore: prefer_initializing_formals

  final AgentActionConsentStore _store;
  AgentActionConsent _current = AgentActionConsent.off;

  AgentActionConsent get current => _current;

  Future<void> load() async {
    try {
      _current = await _store.read();
    } catch (_) {
      _current = AgentActionConsent.off;
    }
    notifyListeners();
  }

  Future<bool> setEmailSend(bool value) =>
      _apply(_current.copyWith(emailSend: value));

  Future<bool> setPayment(bool value) =>
      _apply(_current.copyWith(payment: value));

  Future<bool> setDelete(bool value) =>
      _apply(_current.copyWith(delete_: value));

  /// Returns true only if the store accepted and confirmed the write.
  Future<bool> _apply(AgentActionConsent next) async {
    try {
      await _store.write(next);
    } catch (_) {
      return false;
    }
    _current = next;
    notifyListeners();
    return true;
  }
}
