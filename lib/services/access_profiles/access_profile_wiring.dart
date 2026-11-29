import '../../di/locator.dart' as di;
import '../agent_action_audit_service.dart';
import '../agent_runtime/agent_runtime_client.dart';
import '../gui_automation_service.dart';
import '../self_improvement_consent_service.dart';
import '../settings_preference_service.dart';
import 'access_profile_applier.dart';

/// Writes one consent change to the local audit log. Throws when the log is
/// not available, so a grant that cannot be audited does not stand.
Future<void> _audit({
  required String action,
  required bool granted,
  required String dataTouched,
  Map<String, dynamic>? details,
}) async {
  if (!di.serviceLocator.isRegistered<AgentActionAuditService>()) {
    throw StateError('audit log unavailable');
  }
  await di.serviceLocator<AgentActionAuditService>().record(
        action: action,
        dataTouched: dataTouched,
        authorizationStatus: granted
            ? AgentAuditAuthorization.authorized
            : AgentAuditAuthorization.denied,
        outcome: AgentAuditOutcome.success,
        details: details,
      );
}

/// The self-improvement consent service wired to the local audit log.
SelfImprovementConsentService buildSelfImprovementConsentService() =>
    SelfImprovementConsentService(
      recordAudit: ({required bool granted}) => _audit(
        action: 'self_improvement.consent',
        granted: granted,
        dataTouched: 'agent_skills',
        details: const <String, dynamic>{'owner': 'harness_plugin'},
      ),
    );

/// The applier the first-run wizard uses. Screen control and self-improvement
/// are Hermes plugin features, so they are offered only for Hermes.
AccessProfileApplier buildAccessProfileApplier() => AccessProfileApplier(
      settings: SettingsPreferenceService(),
      screenControl: GuiAutomationService(
        harness: AgentRuntimeKind.hermes,
        recordAudit: ({
          required bool granted,
          required String harnessName,
        }) =>
            _audit(
          action: 'gui.harness_consent',
          granted: granted,
          dataTouched: 'desktop',
          details: <String, dynamic>{
            'harness': harnessName,
            'owner': 'harness_plugin',
          },
        ),
      ),
      selfImprovement: buildSelfImprovementConsentService(),
    );
