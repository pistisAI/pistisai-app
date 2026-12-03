// Acceptance, per deployment profile (plan WP-03, issue #1345).
//
// The job runs this file once for each DeploymentProfile (personal, sealed;
// lib/services/deployment_profile.dart) against a REAL Hermes with a real
// model behind it: the pinned local model, or the hosted model when the job
// has a key. Nothing here is a fake and no model output is invented.
//
//  - The profile is named by the job (ACCEPTANCE_PROFILE). An unset or unknown
//    profile FAILS; it never falls back to personal.
//  - The profile's cloud policy holds: personal may use the cloud providers
//    that have a key, sealed keeps only DPA-backed providers.
//  - A sealed run must use the local model route, never a hosted one.
//  - A real answer: the model is asked a question with one correct answer and
//    the app's Hermes client must return it. The model is pinned and its
//    temperature is 0 (the local route), so the assertion is stable; it is
//    the only place a test looks at model wording.
//
// Run: bash scripts/run_acceptance_real_hermes.sh --profile personal|sealed ...
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pistisai/services/cloud_outbound_policy.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';

import 'support/acceptance_env.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late HermesStreamingService hermes;

  setUp(() {
    requireRuntime();
    requireProfile();
    hermes = HermesStreamingService(baseUrl: hermesUrl, apiKey: hermesApiKey);
  });

  tearDown(() => hermes.dispose());

  test('the profile is the one the job named', () {
    final profile = DeploymentProfile.fromStorage(acceptanceProfile);
    expect(profile.name, acceptanceProfile);
  });

  test('the cloud policy matches the profile', () {
    final profile = DeploymentProfile.fromStorage(acceptanceProfile);
    // Dummy keys only: this checks which providers the policy would keep.
    final kept = CloudOutboundPolicy.selectCloudProviders(
      consentGranted: true,
      glmKey: 'dummy',
      geminiKey: 'dummy',
      kimiKey: 'dummy',
      profile: profile,
    );
    switch (profile) {
      case DeploymentProfile.personal:
        expect(kept.keys, unorderedEquals(['zhipu', 'google', 'moonshot']));
      case DeploymentProfile.sealed:
        expect(
          kept.keys.every(CloudOutboundPolicy.isDpaBacked),
          isTrue,
          reason: 'sealed kept a provider without a DPA: ${kept.keys}',
        );
    }
    // Consent off keeps nothing, in either profile.
    expect(
      CloudOutboundPolicy.selectCloudProviders(
        consentGranted: false,
        glmKey: 'dummy',
        geminiKey: 'dummy',
        kimiKey: 'dummy',
        profile: profile,
      ),
      isEmpty,
    );
  });

  test('a real model answers through Hermes under this profile', () async {
    // A missing model route is a failure here: both profiles always have one
    // (hosted when the job has a key, otherwise the pinned local model).
    expect(
      modelConfigured,
      isTrue,
      reason:
          'no model route: the job must start the pinned local model or '
          'have a hosted model key',
    );
    expect(['hosted', 'local'], contains(modelPath));
    if (acceptanceProfile == 'sealed') {
      expect(
        modelPath,
        'local',
        reason: 'a sealed profile must not use a hosted model route',
      );
    }

    expect(
      await hermes.testConnection(),
      isTrue,
      reason: hermes.connection.error ?? 'the app client could not connect',
    );

    final messages = await hermes
        .streamResponse(
          prompt:
              'What is 17 plus 25? Reply with only the number, no other text.',
          model: 'default',
          conversationId: 'acceptance-j2-$acceptanceProfile',
        )
        .toList();

    final errors = messages.where((m) => m.hasError).map((m) => m.error);
    expect(errors, isEmpty, reason: 'the turn reported an error');
    expect(
      messages.any((m) => m.isComplete),
      isTrue,
      reason: 'the turn did not complete',
    );
    final text = messages
        .where((m) => m.isDataChunk)
        .map((m) => m.chunk)
        .join()
        .trim();
    // ignore: avoid_print
    print('ACCEPTANCE model answer ($acceptanceProfile, $modelPath): "$text"');
    expect(
      text,
      contains('42'),
      reason: 'the model did not answer 17 + 25 correctly: "$text"',
    );
  }, timeout: const Timeout(Duration(minutes: 25)));
}
