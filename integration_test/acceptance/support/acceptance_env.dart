// What the acceptance job tells the tests about the runtime it started.
//
// All values arrive as --dart-define from scripts/run_acceptance_real_hermes.sh.
// The model key itself is never passed to the tests (Hermes holds it); only
// whether a model route is configured.
import 'package:flutter_test/flutter_test.dart';

const hermesUrl = String.fromEnvironment('ACCEPTANCE_HERMES_URL');
const hermesApiKey = String.fromEnvironment('ACCEPTANCE_HERMES_API_KEY');
const hermesVersion = String.fromEnvironment('ACCEPTANCE_HERMES_VERSION');
const modelRoute = String.fromEnvironment('ACCEPTANCE_MODEL_ROUTE');
const modelId = String.fromEnvironment('ACCEPTANCE_MODEL_ID');

/// True when the job configured a hosted model for Hermes.
bool get modelConfigured => modelRoute == 'configured';

/// Reason printed (and shown as the skip reason) when no hosted model key is
/// available. The chat-turn test is reported as skipped, with this text.
const skippedNoModelKey = 'skipped: no model key';

/// A missing runtime is a failure, never a skip.
void requireRuntime() {
  expect(
    hermesUrl,
    isNotEmpty,
    reason:
        'ACCEPTANCE_HERMES_URL is not set: the acceptance job did not '
        'start a Hermes runtime. Run scripts/run_acceptance_real_hermes.sh.',
  );
  expect(hermesApiKey, isNotEmpty, reason: 'ACCEPTANCE_HERMES_API_KEY not set');
}
