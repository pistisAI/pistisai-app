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

  static bool isCloudLlmProvider(String name) =>
      cloudLlmProviderNames.contains(name);

  /// Returns provider id → API key for cloud adapters that may be registered.
  ///
  /// Empty when [consentGranted] is false, even if compile-time keys exist.
  static Map<String, String> selectCloudProviders({
    required bool consentGranted,
    required String glmKey,
    required String geminiKey,
    required String kimiKey,
  }) {
    if (!consentGranted) {
      return const <String, String>{};
    }
    return <String, String>{
      if (glmKey.isNotEmpty) 'zhipu': glmKey,
      if (geminiKey.isNotEmpty) 'google': geminiKey,
      if (kimiKey.isNotEmpty) 'moonshot': kimiKey,
    };
  }
}
