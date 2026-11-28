import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The project-state scanner ships with the aigent-watch profile. These tests
/// run that script and are skipped where Python or git is missing.
const _scanner =
    'assets/pistisai/hermes/profiles/aigent-watch/scripts/drift_scanner.py';

String? _tool(String name) {
  try {
    if (Process.runSync(name, <String>['--version']).exitCode == 0) {
      return name;
    }
  } on ProcessException {
    return null;
  }
  return null;
}

String? _python() {
  for (final name in <String>['python3', 'python']) {
    final found = _tool(name);
    if (found != null) {
      return found;
    }
  }
  return null;
}

void _git(String root, List<String> args) {
  final result = Process.runSync(
    'git',
    <String>['-C', root, ...args],
    environment: <String, String>{
      ...Platform.environment,
      'GIT_AUTHOR_NAME': 'Test User',
      'GIT_AUTHOR_EMAIL': 'dev@example.com',
      'GIT_COMMITTER_NAME': 'Test User',
      'GIT_COMMITTER_EMAIL': 'dev@example.com',
    },
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
}

Directory _repo(String name) {
  final root = Directory.systemTemp.createTempSync(name);
  _git(root.path, <String>['init']);
  File(_join(root.path, 'README.md')).writeAsStringSync('project\n');
  _git(root.path, <String>['add', 'README.md']);
  _git(root.path, <String>['commit', '-m', 'initial']);
  return root;
}

ProcessResult _scan(String python, {String? projectRoot, String? home}) {
  final env = Map<String, String>.from(Platform.environment);
  env.remove('AIGENT_PROJECT_ROOT');
  if (projectRoot != null) {
    env['AIGENT_PROJECT_ROOT'] = projectRoot;
  }
  if (home != null) {
    env['HOME'] = home;
  }
  return Process.runSync(
    python,
    <String>[_scanner],
    environment: env,
  );
}

String _join(String root, String relative) {
  return <String>[root, ...relative.split('/')].join(Platform.pathSeparator);
}

void main() {
  final python = _python();
  final git = _tool('git');
  final skip = python == null
      ? 'no Python interpreter on this machine'
      : git == null
          ? 'no git on this machine'
          : null;

  test('a clear project prints no routine report', () {
    final root = _repo('clear-project');
    addTearDown(() => root.deleteSync(recursive: true));

    final result = _scan(python!, projectRoot: root.path);

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect((result.stdout as String).trim(), isEmpty);
  }, skip: skip);

  test('tracked drift names the relative path and not the file contents', () {
    final root = _repo('dirty-project');
    addTearDown(() => root.deleteSync(recursive: true));
    File(_join(root.path, 'README.md')).writeAsStringSync('secret-marker-line\n');

    final result = _scan(python!, projectRoot: root.path);
    final stdout = result.stdout as String;

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(stdout, contains('README.md'));
    expect(stdout, isNot(contains('secret-marker-line')));
    expect(stdout, isNot(contains(root.path)));
  }, skip: skip);

  test('an unset project root stays silent', () {
    final result = _scan(python!);

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect((result.stdout as String).trim(), isEmpty);
  }, skip: skip);

  test('a vault path and a personal notes path are not scanned', () {
    final vault = Directory.systemTemp.createTempSync('outside');
    final notesParent = Directory.systemTemp.createTempSync('outside-notes');
    addTearDown(() {
      vault.deleteSync(recursive: true);
      notesParent.deleteSync(recursive: true);
    });
    final vaultRoot = Directory(_join(vault.path, 'vault'))..createSync();
    final notes = Directory(_join(notesParent.path, 'docs/personal'))
      ..createSync(recursive: true);
    for (final dir in <Directory>[vaultRoot, notes]) {
      _git(dir.path, <String>['init']);
      File(_join(dir.path, 'README.md')).writeAsStringSync('project\n');
      _git(dir.path, <String>['add', 'README.md']);
      _git(dir.path, <String>['commit', '-m', 'note']);
      File(_join(dir.path, 'README.md')).writeAsStringSync('drifted\n');
    }

    final py = python;
    if (py == null) {
      return;
    }
    final vaultScan = _scan(py, projectRoot: vaultRoot.path);
    final notesScan = _scan(py, projectRoot: notes.path);

    expect((vaultScan.stdout as String).trim(), isEmpty);
    expect((notesScan.stdout as String).trim(), isEmpty);
  }, skip: skip);

  test('the user home is not scanned', () {
    final home = _repo('home-project');
    addTearDown(() => home.deleteSync(recursive: true));
    File(_join(home.path, 'README.md')).writeAsStringSync('drifted\n');

    final result = _scan(python!, projectRoot: home.path, home: home.path);

    expect((result.stdout as String).trim(), isEmpty);
  }, skip: skip);
}
