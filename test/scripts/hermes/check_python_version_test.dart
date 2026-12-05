import 'dart:io';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;

void main() {
  group('check_python_version.py', () {
    late String scriptPath;
    late String manifestPath;

    setUpAll(() {
      // Use absolute paths to avoid path resolution issues
      scriptPath = '/run/media/rightguy/DATA/dev/worktrees/issue-1464/scripts/hermes/check_python_version.py';
      manifestPath = '/run/media/rightguy/DATA/dev/worktrees/issue-1464/assets/pistisai/hermes/supported-hermes.json';
    });

    test('passes with compliant Python version', () async {
      // This test assumes the system Python is compliant.
      // It's a basic smoke test that the script runs without error.
      var result = await Process.run('python3', [scriptPath, manifestPath]);
      expect(result.exitCode, 0, reason: 'Script should exit 0 with compliant Python version. '
          'Stderr: ${result.stderr}');
      expect(result.stdout, contains('OK:'));
    });

    test('fails with non-compliant Python version', () async {
      // Create a temporary manifest with a restrictive Python range
      var tempDir = Directory.systemTemp.createTempSync('hermes_test_');
      var tempManifest = File(path.join(tempDir.path, 'manifest.json'));
      tempManifest.writeAsStringSync('''
{
  "schema": 1,
  "package": "hermes-agent",
  "version": "0.0.0",
  "tag": "v0.0.0",
  "channel": "test",
  "python": {
    "min": "2.7",
    "maxExclusive": "2.8"
  },
  "extraRequirements": [],
  "apiHost": "127.0.0.1",
  "apiPort": 8642
}
''');

      var result = await Process.run('python3', [scriptPath, tempManifest.path]);
      expect(result.exitCode, 1, reason: 'Script should exit 1 with non-compliant Python version. '
          'Stdout: ${result.stdout}, Stderr: ${result.stderr}');
      expect(result.stderr, contains('FAIL:'));
    });
  });
}