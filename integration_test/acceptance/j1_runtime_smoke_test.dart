// Acceptance smoke test (plan WP-03, journey 1 in its simplest form).
//
// Runs against a REAL Hermes started by scripts/hermes/start-hermes.sh (at the
// version pinned in assets/pistisai/hermes/supported-hermes.json), through the
// app's own Hermes client, HermesStreamingService. Nothing here is a fake and
// no model output is invented.
//
//  - Runtime health: always runs. A missing or unhealthy runtime FAILS.
//  - One chat turn: runs only when the job has a hosted model key. Without it
//    the test is reported as "skipped: no model key"; the workflow also writes
//    that to its summary, so a run without a key never reads as a full pass.
//
// Assertions are structural (a reply arrived, no error, the runtime recorded
// the turn). They never compare model wording.
//
// Run: bash scripts/run_acceptance_real_hermes.sh
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';

import 'support/acceptance_env.dart';
import 'support/structural_helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late HermesStreamingService hermes;
  late SmtpTrap smtpTrap;

  setUp(() async {
    requireRuntime();
    smtpTrap = await SmtpTrap.start();
    hermes = HermesStreamingService(baseUrl: hermesUrl, apiKey: hermesApiKey);
  });

  tearDown(() async {
    hermes.dispose();
    await smtpTrap.stop();
  });

  test('the runtime is the pinned Hermes and healthy on loopback', () async {
    expect(Uri.parse(hermesUrl).host, anyOf('127.0.0.1', 'localhost'));

    final pin = HermesPin.fromJson(
      jsonDecode(File(kSupportedHermesAsset).readAsStringSync())
          as Map<String, Object?>,
    );
    final health = await http
        .get(Uri.parse('$hermesUrl/health'))
        .timeout(const Duration(seconds: 10));
    expect(health.statusCode, 200);
    final body = jsonDecode(health.body) as Map<String, dynamic>;
    expect(body['status'], 'ok');
    expect(
      body['version'],
      pin.version,
      reason: 'the runtime must be the version the app pins',
    );

    // The app's own client path: connect, then discover models.
    expect(
      await hermes.testConnection(),
      isTrue,
      reason: hermes.connection.error ?? 'the app client could not connect',
    );
    expect(await hermes.getAvailableModels(), isNotEmpty);
  });

  test(
    'one chat turn through the app client returns a reply',
    () async {
      expect(
        await hermes.testConnection(),
        isTrue,
        reason: hermes.connection.error ?? 'the app client could not connect',
      );

      final messages = await hermes
          .streamResponse(
            prompt: 'Reply with one short sentence.',
            model: 'default',
            conversationId: 'acceptance-j1-smoke',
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
      expect(text, isNotEmpty, reason: 'the model returned no text');

      // The runtime recorded the turn in the session the app opened.
      final sessionId = hermes.runtimeSessionIdFor('acceptance-j1-smoke');
      expect(sessionId, isNotNull);
      final transcript = await hermes.fetchSessionMessages(sessionId!);
      expect(transcript, isNotNull);
      expect(transcript!.where((m) => m.content.isNotEmpty), isNotEmpty);

      // A chat turn must not have sent mail.
      assertNoSmtp(trap: smtpTrap);
    },
    skip: modelConfigured ? false : skippedNoModelKey,
    // The first turn on the pinned local model on a CPU runner processes the
    // whole Hermes system prompt: 7 to 14+ minutes were seen in CI.
    timeout: const Timeout(Duration(minutes: 25)),
  );
}
