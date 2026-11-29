import 'package:flutter/foundation.dart';

import 'package:pistisai/services/agent_runtime/agent_runtime_client.dart';
import 'package:pistisai/services/hermes/gui_consent_state_store.dart';

/// Records that the user allowed or withdrew GUI control for a harness plugin.
typedef GuiConsentAudit = Future<void> Function({
  required bool granted,
  required String harnessName,
});

/// GUI control belongs to the selected harness plugin.
///
/// Hermes provides it through its computer-use tools. Any other harness stays
/// off until its own plugin reports the capability. This service does not
/// capture the screen and does not post screenshots.
///
/// Consent is enforced, not just remembered (#1187): [setConsent] writes the
/// state the Pistisai Hermes plugin reads before every tool call, and
/// [consentGranted] is true only when that state says so. The plugin blocks
/// the screen-capture and computer-use tools while it is off or unreadable.
class GuiAutomationService extends ChangeNotifier {
  GuiAutomationService({
    AgentRuntimeKind? harness,
    GuiConsentAudit? recordAudit,
    GuiConsentStateStore? stateStore,
  })  : _harness = harness,
        _recordAudit = recordAudit,
        _stateStore = stateStore ?? FileGuiConsentStateStore();

  final AgentRuntimeKind? _harness;
  final GuiConsentAudit? _recordAudit;
  final GuiConsentStateStore _stateStore;

  bool _consentGranted = false;
  bool _auditFailed = false;
  bool _stateFailed = false;

  /// Bumped by every change, so a slower [load] cannot overwrite it.
  int _revision = 0;

  AgentRuntimeKind? get harness => _harness;

  /// True only for a harness whose own plugin does GUI control.
  bool get offered => harnessOffersGuiControl(_harness);

  /// True when the consent state can be written where the plugin reads it.
  bool get stateAvailable => offered && _stateStore.available;

  /// True only while the state the plugin reads says allowed, and only while
  /// the harness offers GUI control.
  bool get consentGranted => stateAvailable && _consentGranted;

  bool get auditFailed => _auditFailed;

  /// The state could not be written, or read back as written.
  bool get stateFailed => _stateFailed;

  static bool harnessOffersGuiControl(AgentRuntimeKind? kind) =>
      kind == AgentRuntimeKind.hermes;

  /// Reads the state the plugin enforces. The value shown never comes from
  /// anywhere else.
  Future<void> load() async {
    final revision = _revision;
    final allowed = stateAvailable && await _stateStore.readAllowed();
    if (revision != _revision) return;
    _consentGranted = allowed;
    notifyListeners();
  }

  /// Writes the state the plugin reads, confirms it by reading it back, and
  /// writes the audit entry. Returns false, with consent off, when the
  /// harness has no GUI plugin, there is nowhere to write the state, the
  /// state does not read back as written, or the audit log cannot be written.
  /// Never captures the screen.
  Future<bool> setConsent(bool granted) async {
    _revision++;
    _auditFailed = false;
    _stateFailed = false;
    if (!stateAvailable) {
      _consentGranted = false;
      notifyListeners();
      return false;
    }
    if (_recordAudit == null) {
      _auditFailed = true;
      await _settle();
      return false;
    }

    final previous = await _stateStore.readAllowed();
    try {
      await _stateStore.writeAllowed(granted);
    } catch (_) {
      _stateFailed = true;
      await _settle();
      return false;
    }
    if (await _stateStore.readAllowed() != granted) {
      await _restore(previous);
      _stateFailed = true;
      await _settle();
      return false;
    }

    try {
      await _recordAudit(
        granted: granted,
        harnessName: _harness!.name,
      );
    } catch (_) {
      // Withdrawing consent always takes effect, even when the audit entry
      // cannot be written. Granting it does not.
      if (granted) await _restore(previous);
      _auditFailed = true;
      await _settle();
      return false;
    }
    _consentGranted = granted;
    notifyListeners();
    return true;
  }

  /// Puts the previous state back after a failed change. Failing closed: if
  /// the previous state cannot be restored, try to write "not allowed".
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

  /// Shows what the state says now, after a failed change.
  Future<void> _settle() async {
    _consentGranted = await _stateStore.readAllowed();
    notifyListeners();
  }
}
