import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/cloud_outbound_policy.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const int _gib = LocalModelThresholds.bytesPerGiB;

LocalModelCapabilityResult _eval(
  int? memoryGiB, {
  LocalModelHarnessKind harness = LocalModelHarnessKind.unknown,
  HermesLocalModelEvidence? hermes,
  List<LocalProviderReading> providers = const [],
}) =>
    evaluateLocalModelCapability(
      harness: harness,
      hermes: hermes,
      providers: providers,
      snapshot: HardwareSnapshot(
        architecture: 'x86_64',
        totalMemoryBytes: memoryGiB == null ? null : memoryGiB * _gib,
      ),
    );

Map<String, String> _select({
  required bool consent,
  required DeploymentProfile profile,
}) =>
    CloudOutboundPolicy.selectCloudProviders(
      consentGranted: consent,
      glmKey: 'glm',
      geminiKey: 'gemini',
      kimiKey: 'kimi',
      profile: profile,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('stored profile', () {
    test('defaults to personal', () async {
      expect(
        await SettingsPreferenceService().getDeploymentProfile(),
        DeploymentProfile.personal,
      );
    });

    test('round-trips sealed and back', () async {
      final prefs = SettingsPreferenceService();
      await prefs.setDeploymentProfile(DeploymentProfile.sealed);
      expect(await prefs.getDeploymentProfile(), DeploymentProfile.sealed);
      await prefs.setDeploymentProfile(DeploymentProfile.personal);
      expect(await prefs.getDeploymentProfile(), DeploymentProfile.personal);
    });

    test('unknown stored value reads as personal', () {
      expect(DeploymentProfile.fromStorage('nonsense'),
          DeploymentProfile.personal);
      expect(DeploymentProfile.fromStorage(null), DeploymentProfile.personal);
    });
  });

  group('cloud provider selection', () {
    test('no provider is marked DPA-backed yet', () {
      expect(CloudOutboundPolicy.dpaBackedProviders, isEmpty);
      for (final name in CloudOutboundPolicy.cloudLlmProviderNames) {
        expect(CloudOutboundPolicy.isDpaBacked(name), isFalse);
      }
    });

    test('personal is unchanged: every keyed provider with consent', () {
      expect(
        _select(consent: true, profile: DeploymentProfile.personal)
            .keys
            .toSet(),
        {'zhipu', 'google', 'moonshot'},
      );
      expect(
        CloudOutboundPolicy.selectCloudProviders(
          consentGranted: true,
          glmKey: 'glm',
          geminiKey: 'gemini',
          kimiKey: 'kimi',
        ).keys.toSet(),
        {'zhipu', 'google', 'moonshot'},
      );
    });

    test('sealed filters out every non-DPA provider (all, today)', () {
      expect(
          _select(consent: true, profile: DeploymentProfile.sealed), isEmpty);
    });

    test('sealed with consent off offers none', () {
      expect(
          _select(consent: false, profile: DeploymentProfile.sealed), isEmpty);
    });

    test('personal with consent off offers none', () {
      expect(_select(consent: false, profile: DeploymentProfile.personal),
          isEmpty);
    });
  });

  group('sealedLocalModelReadiness', () {
    test('sufficient tier is ready', () {
      final result = _eval(
        64,
        harness: LocalModelHarnessKind.hermesManaged,
        hermes: const HermesLocalModelEvidence(
          loadedModelIds: ['qwen'],
          catalog: [],
        ),
      );
      expect(result.capability, LocalModelCapability.sufficient);
      expect(
          sealedLocalModelReadiness(result), SealedLocalModelReadiness.ready);
    });

    test('insufficient tier is not ready', () {
      final result = _eval(
        64,
        harness: LocalModelHarnessKind.hermesManaged,
        hermes: const HermesLocalModelEvidence(
          loadedModelIds: [],
          catalog: [HermesCatalogFit(id: 'big', fits: true, spilled: true)],
        ),
      );
      expect(result.capability, LocalModelCapability.insufficient);
      expect(
        sealedLocalModelReadiness(result),
        SealedLocalModelReadiness.notReady,
      );
    });

    test('unknown tier is unknown', () {
      final result = _eval(null);
      expect(result.capability, LocalModelCapability.unknown);
      expect(
        sealedLocalModelReadiness(result),
        SealedLocalModelReadiness.unknown,
      );
      expect(
        sealedLocalModelReadiness(
            LocalModelCapabilityResult.unsupportedPlatform),
        SealedLocalModelReadiness.unknown,
      );
    });
  });
}
