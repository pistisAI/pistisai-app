import 'deployment_profile.dart';

/// Policy for optional third-party cloud LLM and speech outbound calls.
///
/// Default product behaviour is local-only. Cloud adapters (Zhipu/GLM,
/// Moonshot/Kimi, Google Gemini, and any OpenAI or Anthropic id in the
/// model registry) stay in the codebase but must not run until Cloud
/// services and the cloud-LLM switch are both on.
class CloudOutboundPolicy {
  CloudOutboundPolicy._();

  static const Set<String> cloudLlmProviderNames = {
    'zhipu',
    'moonshot',
    'google',
    'openai',
    'anthropic',
  };

  /// Cloud providers backed by a Data Processing Agreement (enterprise
  /// terms). A sealed deployment profile may use only these.
  ///
  /// EMPTY ON PURPOSE: this code does not assert that any provider has a DPA.
  /// The project owner must add a provider id here once its agreement is in
  /// place. Until then a sealed setup is offered no cloud provider.
  static const Set<String> dpaBackedProviders = <String>{};

  static bool isDpaBacked(String name) => dpaBackedProviders.contains(name);

  static bool isCloudLlmProvider(String name) =>
      cloudLlmProviderNames.contains(name);

  /// Returns provider id → API key for cloud adapters that may be registered.
  ///
  /// Empty when [consentGranted] is false, even if compile-time keys exist.
  /// Under [DeploymentProfile.sealed] only [dpaBackedProviders] are kept.
  static Map<String, String> selectCloudProviders({
    required bool consentGranted,
    required String glmKey,
    required String geminiKey,
    required String kimiKey,
    DeploymentProfile profile = DeploymentProfile.personal,
  }) {
    if (!consentGranted) {
      return const <String, String>{};
    }
    final keys = <String, String>{
      if (glmKey.isNotEmpty) 'zhipu': glmKey,
      if (geminiKey.isNotEmpty) 'google': geminiKey,
      if (kimiKey.isNotEmpty) 'moonshot': kimiKey,
    };
    if (profile == DeploymentProfile.sealed) {
      keys.removeWhere((name, _) => !isDpaBacked(name));
    }
    return keys;
  }
}
