// Tests the runtime-only patch that hermes_install_platform_io.dart applies
// to a freshly cloned `setup-hermes.sh`. The patch is hermes-version-specific
// (it matches v0.23.6's L21); these tests guard both the success path and the
// "Hermes renamed the variable" failure path so a future Hermes release fails
// the install loudly instead of silently reinstalling the test closure.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_install_platform_io.dart';

void main() {
  group('HermesInstallPlatformIO.patchRuntimeSetupScript', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('hermes-runtime-patch-test-');
    });

    tearDown(() async {
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    test('rewrites v0.23.6 default to skip the test toolchain', () async {
      // Verbatim v0.23.6 L21, copied from the pinned tag.
      const original =
          '#!/usr/bin/env bash\n'
          'set -euo pipefail\n'
          '\n'
          'runtime_only=false\n'
          'test_environment="--test-environment"\n'
          '\n'
          'for option in "\$@"; do\n'
          '    case "\$option" in\n'
          '        --runtime-only) runtime_only=true ;;\n'
          '    esac\n'
          'done\n';
      await File('${tmp.path}/setup-hermes.sh').writeAsString(original);

      final ok = await createHermesInstallPlatform()
          .patchRuntimeSetupScript(tmp.path);

      expect(ok, isTrue);
      final patched =
          await File('${tmp.path}/setup-hermes.sh').readAsString();
      expect(
        patched,
        contains('test_environment="--without agent-browser"'),
        reason: 'L21 default should be rewritten to --without agent-browser',
      );
      expect(
        patched.contains('test_environment="--test-environment"'),
        isFalse,
        reason: 'old default must not survive the patch',
      );
    });

    test('returns false when the expected line is absent', () async {
      // Future Hermes renamed the variable: the patch must fail loudly.
      const original =
          '#!/usr/bin/env bash\n'
          'runtime_only=false\n'
          'test_env_flag="--test-environment"\n';
      final script = File('${tmp.path}/setup-hermes.sh');
      await script.writeAsString(original);

      final ok = await createHermesInstallPlatform()
          .patchRuntimeSetupScript(tmp.path);

      expect(ok, isFalse);
      // The original file must not be modified.
      expect(await script.readAsString(), equals(original));
    });

    test('returns false when setup-hermes.sh is missing', () async {
      final ok = await createHermesInstallPlatform()
          .patchRuntimeSetupScript(tmp.path);
      expect(ok, isFalse);
    });
  });
}
