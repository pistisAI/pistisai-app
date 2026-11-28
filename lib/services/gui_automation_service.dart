import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pistisai/services/agent_runtime/agent_runtime_client.dart';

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
class GuiAutomationService extends ChangeNotifier {
  GuiAutomationService({
    AgentRuntimeKind? harness,
    GuiConsentAudit? recordAudit,
    SharedPreferences? preferences,
  })  : _harness = harness,
        _recordAudit = recordAudit,
        _preferences = preferences;

  static const String consentKey = 'gui_harness_consent';

  final AgentRuntimeKind? _harness;
  final GuiConsentAudit? _recordAudit;
  SharedPreferences? _preferences;

  bool _consentGranted = false;
  bool _auditFailed = false;

  AgentRuntimeKind? get harness => _harness;

  /// True only for a harness whose own plugin does GUI control.
  bool get offered => harnessOffersGuiControl(_harness);

  /// True only after the user allows it, and only while the harness offers it.
  bool get consentGranted => offered && _consentGranted;

  bool get auditFailed => _auditFailed;

  static bool harnessOffersGuiControl(AgentRuntimeKind? kind) =>
      kind == AgentRuntimeKind.hermes;

  Future<void> load() async {
    if (!offered) {
      _consentGranted = false;
      notifyListeners();
      return;
    }
    final prefs = await _prefs();
    _consentGranted = prefs.getBool(consentKey) ?? false;
    notifyListeners();
  }

  /// Stores consent and writes the audit log. Returns false when the harness
  /// has no GUI plugin or the audit log cannot be written. Never captures
  /// the screen.
  Future<bool> setConsent(bool granted) async {
    _auditFailed = false;
    if (!offered) {
      _consentGranted = false;
      notifyListeners();
      return false;
    }
    if (_recordAudit == null) {
      _auditFailed = true;
      notifyListeners();
      return false;
    }

    final prefs = await _prefs();
    final previous = prefs.getBool(consentKey) ?? false;
    await prefs.setBool(consentKey, granted);
    try {
      await _recordAudit(
        granted: granted,
        harnessName: _harness!.name,
      );
    } catch (_) {
      await prefs.setBool(consentKey, previous);
      _consentGranted = previous;
      _auditFailed = true;
      notifyListeners();
      return false;
    }
    _consentGranted = granted;
    notifyListeners();
    return true;
  }

  Future<SharedPreferences> _prefs() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }
}
