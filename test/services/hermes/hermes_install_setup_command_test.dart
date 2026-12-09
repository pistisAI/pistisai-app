// Regression for #1543: the wizard's Install step failed on a fresh machine
// because the patched setup-hermes.sh handed pm one argv element
// "--without agent-browser" next to --trust-recorded, and pm rejects names
// beside --trust-recorded. CI never saw it (it installs through the vendor
// install.sh). This runs the exact command the app runs, with the app's
// environment, against an empty store, on a fixture that keeps the pinned
// script's argument handling verbatim and a pm stub that keeps pm's
// argparse + _install_flag_error rules. No network.
@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_install_platform_io.dart';

// setup-hermes.sh (v1.0.0) lines 17-31 and 177-185, verbatim apart from the
// boot interpreter (the host's python3) and the `cd` the real script does.
const _setupScript = r'''#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
runtime_only=false
test_environment="--test-environment"
for option in "$@"; do
    case "$option" in
        --runtime-only) runtime_only=true ;;
        --test-environment|--test-environment=*) test_environment="$option" ;;
        *) printf 'Unknown setup option: %s\n' "$option" >&2; exit 2 ;;
    esac
done
boot_py=python3
pm_args=("$test_environment")
[ "$runtime_only" = true ] && pm_args+=(--trust-recorded)
if ! "$boot_py" -m pm.cli install "${pm_args[@]}"; then
    echo "pm install failed"
    exit 1
fi
if [ "$runtime_only" = true ]; then
    exit 0
fi
''';

// pm/cli.py: the flags involved and the rule that rejected the install.
const _pmCli = r'''
import argparse, os, sys
p = argparse.ArgumentParser(prog="pm")
sub = p.add_subparsers(dest="cmd", required=True)
i = sub.add_parser("install")
i.add_argument("names", nargs="*")
i.add_argument("--without", action="append", default=[])
i.add_argument("--trust-recorded", action="store_true")
i.add_argument("--test-environment", nargs="?", const="", default=None)
a = p.parse_args()
if a.trust_recorded and a.names:
    print("x --trust-recorded installs the default closure and then stops;"
          " it does not take names, --extra, or --target")
    sys.exit(1)
if a.without and a.names:
    print("x --without shapes the default closure; it does not take names")
    sys.exit(1)
if a.test_environment is not None:
    print("x test environment would be built")
    sys.exit(1)
store = os.environ["HERMES_RUNTIME_DIR"]
os.makedirs(store, exist_ok=True)
open(os.path.join(store, "installed"), "w").write(" ".join(a.without))
''';

bool _hasPython() {
  try {
    return Process.runSync('python3', ['--version']).exitCode == 0;
  } catch (_) {
    return false;
  }
}

void main() {
  late Directory tmp;
  final havePython = _hasPython();

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('hermes-setup-cmd-test-');
  });

  tearDown(() async {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  });

  test(
    'the patched --runtime-only command succeeds on an empty store',
    () async {
      final platform = createHermesInstallPlatform();
      final installDir = '${tmp.path}/hermes-agent';
      await Directory('$installDir/pm').create(recursive: true);
      await File('$installDir/pm/__init__.py').writeAsString('');
      await File('$installDir/pm/cli.py').writeAsString(_pmCli);
      await File('$installDir/setup-hermes.sh').writeAsString(_setupScript);

      expect(await platform.patchRuntimeSetupScript(installDir), isTrue);

      final (exe, args) = platform.setupCommand(installDir);
      final store = '${tmp.path}/tools';
      final result = await platform.run(
        exe,
        args,
        timeout: const Duration(seconds: 30),
        environment: <String, String>{
          'HERMES_HOME': '${tmp.path}/home',
          'HERMES_RUNTIME_DIR': store,
        },
      );

      expect(
        result.succeeded,
        isTrue,
        reason: 'exit ${result.exitCode}: ${result.stdout}${result.stderr}',
      );
      expect(File('$store/installed').readAsStringSync(), 'agent-browser');
    },
    skip: Platform.isWindows || !havePython ? 'needs bash and python3' : false,
  );
}
