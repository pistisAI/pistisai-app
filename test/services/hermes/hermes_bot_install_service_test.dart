import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_bot_install_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HermesBotInstallService', () {
    late Directory home;
    late List<_HermesCall> calls;

    setUp(() {
      home = Directory.systemTemp.createTempSync('pistisai-hermes-home');
      calls = <_HermesCall>[];
    });

    tearDown(() {
      if (home.existsSync()) {
        home.deleteSync(recursive: true);
      }
    });

    test('installs pistisai paths, enables the plugin, and creates one routine',
        () async {
      final service = _service(home: home, calls: calls);

      final report = await service.install();

      expect(report.succeeded, isTrue);
      expect(report.hasFailures, isFalse);
      expect(
        report.stepNamed(HermesBotInstallService.agentStep)!.status,
        HermesBotInstallStatus.installed,
      );
      expect(
        report.stepNamed(HermesBotInstallService.desktopStep)!.status,
        HermesBotInstallStatus.installed,
      );
      expect(
        report.stepNamed(HermesBotInstallService.skillsStep)!.status,
        HermesBotInstallStatus.installed,
      );
      expect(
        report.stepNamed(HermesBotInstallService.profileStep)!.status,
        HermesBotInstallStatus.installed,
      );
      expect(
        report.stepNamed(HermesBotInstallService.routineStep)!.status,
        HermesBotInstallStatus.installed,
      );

      final plugin = File(_join(home.path, 'plugins/pistisai/plugin.yaml'));
      final hook = File(_join(home.path, 'plugins/pistisai/__init__.py'));
      final soul = File(_join(home.path, 'profiles/aigent-watch/SOUL.md'));
      final scanner = File(_join(
        home.path,
        'profiles/aigent-watch/scripts/drift_scanner.py',
      ));
      final skill = File(_join(
        home.path,
        'profiles/aigent-watch/skills/drift-scan/SKILL.md',
      ));
      expect(plugin.existsSync(), isTrue);
      expect(hook.existsSync(), isTrue);
      expect(soul.existsSync(), isTrue);
      expect(scanner.existsSync(), isTrue);
      expect(skill.existsSync(), isTrue);
      expect(
        File(_join(home.path, 'profiles/aigent-watch/drift_scanner.py'))
            .existsSync(),
        isFalse,
      );
      for (final relative in HermesBotInstallService.skillFiles) {
        final installed = File(_join(home.path, relative));
        expect(installed.existsSync(), isTrue, reason: relative);
        expect(
          installed.readAsBytesSync(),
          HermesBotInstallService.brandInstallBytes(
            relative,
            File('assets/pistisai/hermes/$relative').readAsBytesSync(),
          ),
          reason: relative,
        );
      }
      expect(plugin.readAsStringSync(), contains('name: pistisai'));
      expect(
        File(_join(home.path, 'skills/pistisai-pillars/SKILL.md'))
            .readAsStringSync(),
        contains('Pistisai Pillars'),
      );
      expect(
        File(_join(home.path, 'skills/pistisai-pillars/SKILL.md'))
            .readAsStringSync(),
        isNot(contains('{{product_name}}')),
      );
      expect(
        File(_join(home.path, 'plugins/pistisai/desktop/plugin.js')).existsSync(),
        isTrue,
      );

      for (final file in <File>[plugin, hook, soul, scanner, skill]) {
        file.readAsStringSync();
      }

      expect(calls, isNotEmpty);
      for (final call in calls) {
        expect(call.home, home.path);
      }
      final enable = calls.singleWhere((call) => call.args.first == 'plugins');
      expect(enable.args, <String>[
        'plugins',
        'enable',
        'pistisai',
        '--no-allow-tool-override',
      ]);
      final listed = calls.singleWhere((call) => _cronVerb(call.args) == 'list');
      expect(listed.args, <String>[
        '--profile',
        HermesBotInstallService.driftScanProfile,
        'cron',
        'list',
      ]);
      final created = calls.singleWhere(
        (call) => _cronVerb(call.args) == 'create',
      );
      expect(created.args, isNot(contains('--schedule')));
      expect(created.args, isNot(contains('origin')));
      expect(created.args, <String>[
        '--profile',
        HermesBotInstallService.driftScanProfile,
        'cron',
        'create',
        '--name',
        HermesBotInstallService.driftScanCronName,
        '--deliver',
        HermesBotInstallService.driftScanDeliver,
        '--no-agent',
        '--script',
        HermesBotInstallService.driftScanScript,
        HermesBotInstallService.driftScanSchedule,
      ]);
      expect(HermesBotInstallService.driftScanCronName, 'drift-scan');
      expect(HermesBotInstallService.driftScanSchedule, 'every 6h');
      expect(HermesBotInstallService.driftScanDeliver, 'bot-chat');
    });

    test('a plugin older than the bundled one is upgraded, old copy kept',
        () async {
      final service = _service(home: home, calls: calls);
      await service.install();
      final hook = File(_join(home.path, 'plugins/pistisai/__init__.py'));
      pluginFile(home).writeAsStringSync('name: pistisai\nversion: 1.3.0\n');
      hook.writeAsStringSync('# old plugin without the tool gate\n');

      final again = await service.install();

      final step = again.stepNamed(HermesBotInstallService.agentStep)!;
      expect(step.status, HermesBotInstallStatus.installed);
      expect(step.detail, contains('upgraded'));
      expect(hook.readAsStringSync(), contains('_on_pre_tool_call'));
      expect(
        File('${hook.path}.bak').readAsStringSync(),
        '# old plugin without the tool gate\n',
      );
    });

    test('a plugin at the same or a newer version is left in place', () async {
      final service = _service(home: home, calls: calls);
      await service.install();
      for (final version in ['999.0.0', '1.5.1']) {
        pluginFile(home).writeAsStringSync('name: pistisai\nversion: $version\n');

        final again = await service.install();

        expect(
          again.stepNamed(HermesBotInstallService.agentStep)!.status,
          HermesBotInstallStatus.skipped,
          reason: version,
        );
        expect(pluginFile(home).readAsStringSync(), contains(version));
      }
    });

    test('a second install skips unchanged files and an existing routine',
        () async {
      final service = _service(home: home, calls: calls);
      await service.install();
      pluginFile(home).writeAsStringSync('name: local-edit\n');
      final pillar = File(_join(home.path, 'skills/pistisai-pillars/SKILL.md'));
      pillar.writeAsStringSync('name: local-edit\n');

      final again = await service.install();

      expect(
        again.stepNamed(HermesBotInstallService.agentStep)!.status,
        HermesBotInstallStatus.skipped,
      );
      expect(
        again.stepNamed(HermesBotInstallService.agentStep)!.detail,
        contains('left in place'),
      );
      expect(
        again.stepNamed(HermesBotInstallService.skillsStep)!.status,
        HermesBotInstallStatus.skipped,
      );
      expect(
        again.stepNamed(HermesBotInstallService.skillsStep)!.detail,
        contains('skills/pistisai-pillars/SKILL.md left in place'),
      );
      expect(
        again.stepNamed(HermesBotInstallService.profileStep)!.status,
        HermesBotInstallStatus.skipped,
      );
      expect(
        again.stepNamed(HermesBotInstallService.desktopStep)!.status,
        HermesBotInstallStatus.skipped,
      );
      expect(
        again.stepNamed(HermesBotInstallService.routineStep)!.status,
        HermesBotInstallStatus.skipped,
      );
      expect(pluginFile(home).readAsStringSync(), 'name: local-edit\n');
      expect(
        File(_join(home.path, 'skills/pistisai-pillars/SKILL.md'))
            .readAsStringSync(),
        'name: local-edit\n',
      );
      expect(
        calls.where((call) => _cronVerb(call.args) == 'create'),
        hasLength(1),
      );
      expect(
        calls.where((call) => _cronVerb(call.args) == 'list'),
        hasLength(2),
      );
    });

    test(
        'an existing install with the retired split pillar dirs is pruned '
        'and the next run is idempotent', () async {
      // Simulate a home that was installed by an older version of the bundle.
      for (final dir in HermesBotInstallService.retiredSkillDirs) {
        final retired = Directory(_join(home.path, dir))
          ..createSync(recursive: true);
        File(_join(retired.path, 'SKILL.md'))
            .writeAsStringSync('name: retired\n');
      }
      expect(
        Directory(_join(home.path, 'skills/aiman-face')).existsSync(),
        isTrue,
      );

      final service = _service(home: home, calls: calls);
      final first = await service.install();

      expect(first.succeeded, isTrue);
      for (final dir in HermesBotInstallService.retiredSkillDirs) {
        expect(
          Directory(_join(home.path, dir)).existsSync(),
          isFalse,
          reason: '$dir should have been pruned',
        );
      }
      expect(
        first.stepNamed(HermesBotInstallService.skillsStep)!.status,
        HermesBotInstallStatus.installed,
      );
      expect(
        first.stepNamed(HermesBotInstallService.skillsStep)!.detail,
        contains('pruned 4 retired dir(s)'),
      );

      final again = await service.install();

      expect(again.succeeded, isTrue);
      for (final dir in HermesBotInstallService.retiredSkillDirs) {
        expect(
          Directory(_join(home.path, dir)).existsSync(),
          isFalse,
          reason: '$dir should not be recreated',
        );
      }
      expect(
        again.stepNamed(HermesBotInstallService.skillsStep)!.status,
        HermesBotInstallStatus.skipped,
      );
    });

    test('a missing hermes binary is a failed step and does not throw',
        () async {
      final service = HermesBotInstallService(
        readHome: () => home.path,
        loadAsset: _loadAsset,
        runHermes: (List<String> args, {required String hermesHome}) async {
          throw const ProcessException('hermes', <String>[]);
        },
      );

      final report = await service.install();

      expect(report.hasFailures, isTrue);
      expect(report.succeeded, isFalse);
      expect(
        report.stepNamed(HermesBotInstallService.enableStep)!.status,
        HermesBotInstallStatus.failed,
      );
      expect(pluginFile(home).existsSync(), isTrue);
    });

    test('web returns an all-skipped report', () async {
      var ran = false;
      final service = HermesBotInstallService(
        readHome: () {
          throw StateError('home should not be read on web');
        },
        loadAsset: (String relativePath) async {
          throw StateError('assets should not load on web');
        },
        runHermes: (List<String> args, {required String hermesHome}) async {
          ran = true;
          throw StateError('hermes should not run on web');
        },
        isWeb: () => true,
      );

      final report = await service.install();

      expect(ran, isFalse);
      expect(report.succeeded, isTrue);
      expect(report.hasFailures, isFalse);
      expect(report.steps, hasLength(6));
      expect(
        report.steps.every(
          (step) => step.status == HermesBotInstallStatus.skipped,
        ),
        isTrue,
      );
    });

    test('the connected Hermes home is used, including outside a Windows default directory',
        () async {
      expect(
        hermesHomeFromProcessText(
          r'C:\tools\custom-hermes\hermes-agent\.hermes\bin\hermes.exe',
        ),
        r'C:\tools\custom-hermes',
      );
      expect(
        hermesHomeFromProcessText(
          r'C:\Users\someone\AppData\Local\hermes\hermes-agent\.hermes\bin\hermes.exe',
        ),
        r'C:\Users\someone\AppData\Local\hermes',
      );
      expect(
        hermesHomeFromProcessText('/Users/someone/.hermes/bin/hermes'),
        '/Users/someone/.hermes',
      );
      expect(
        listeningPidFromNetstat(
          '  TCP    127.0.0.1:8642    0.0.0.0:0    LISTENING    4242\r\n'
          '  TCP    127.0.0.1:18642   0.0.0.0:0    LISTENING    9999\r\n',
          8642,
        ),
        '4242',
      );
      expect(
        listeningPidFromNetstat(
          '  TCP    127.0.0.1:18642   0.0.0.0:0    LISTENING    9999\r\n',
          8642,
        ),
        isNull,
      );

      final connected = Directory.systemTemp.createTempSync('connected-hermes');
      addTearDown(() {
        if (connected.existsSync()) {
          connected.deleteSync(recursive: true);
        }
      });
      final service = HermesBotInstallService(
        loadAsset: _loadAsset,
        processHome: (int port) async {
          expect(port, 8642);
          return connected.path;
        },
        runHermes: (List<String> args, {required String hermesHome}) async {
          expect(hermesHome, connected.path);
          return const HermesCommandResult(exitCode: 0);
        },
      );

      final report = await service.install(agentPort: 8642);

      expect(report.succeeded, isTrue);
      expect(
        File(_join(connected.path, 'plugins/pistisai/plugin.yaml')).existsSync(),
        isTrue,
      );
    });

    test('a missing home fails without searching another directory', () async {
      var ran = false;
      final service = HermesBotInstallService(
        readHome: () => null,
        loadAsset: _loadAsset,
        runHermes: (List<String> args, {required String hermesHome}) async {
          ran = true;
          return const HermesCommandResult(exitCode: 0);
        },
      );

      final report = await service.install();

      expect(ran, isFalse);
      expect(report.hasFailures, isTrue);
      expect(
        report.stepNamed(HermesBotInstallService.agentStep)!.detail,
        'Hermes home was not found.',
      );
      expect(
        report.stepNamed(HermesBotInstallService.desktopStep)!.status,
        HermesBotInstallStatus.failed,
      );
    });

    test(
        'a missing home on a known port names the port in the failure detail',
        () async {
      var ran = false;
      final service = HermesBotInstallService(
        readHome: () => null,
        loadAsset: _loadAsset,
        runHermes: (List<String> args, {required String hermesHome}) async {
          ran = true;
          return const HermesCommandResult(exitCode: 0);
        },
      );

      final report = await service.install(agentPort: 8642);

      expect(ran, isFalse);
      expect(report.hasFailures, isTrue);
      expect(
        report.stepNamed(HermesBotInstallService.agentStep)!.detail,
        'Hermes home was not found (port 8642).',
      );
      expect(
        report.stepNamed(HermesBotInstallService.desktopStep)!.detail,
        'Hermes home was not found (port 8642).',
      );
    });

    test(
        'hermesHomeFromProcessText accepts a trailing paren after a '
        'quoted python -c command (j1 hermes)', () {
      // Real cmdline captured from the wizard on the AppImage rig (issue
      // #1623): the gateway is launched as `python3 -I -c "<script>"` and the
      // path appears inside the quoted script, followed by `')`. The previous
      // regex required `/` or `"` or whitespace or end after `hermes-agent`,
      // so `')` failed to terminate the match and the function returned null.
      expect(
        hermesHomeFromProcessText(
          'python3 -I -c "import sys; sys.path.insert(0, '
          "'/root/.local/share/app.pistisai.pistisai/home/bin/hermes-agent')\" "
          '/root/.local/share/app.pistisai.pistisai/home/bin/hermes',
        ),
        // The cmdline parse returns the parent of `hermes-agent` — i.e. the
        // `bin/` dir next to the binary. The authoritative home (`home/`
        // itself) comes from `/proc/<pid>/environ` and is exercised below.
        '/root/.local/share/app.pistisai.pistisai/home/bin',
      );
      expect(
        hermesHomeFromProcessText(
          '/Users/someone/.hermes/bin/hermes',
        ),
        '/Users/someone/.hermes',
      );
      expect(
        hermesHomeFromProcessText(
          '/Users/someone/.hermes/bin/hermes; rm -rf /',
        ),
        '/Users/someone/.hermes',
      );
    });

    test('listeningInodeInProcNetText returns the inode for the listening port',
        () {
      // Two TCP entries: one ESTABLISHED (state 01) on 8642 and one LISTEN
      // (state 0A) on 8642. Only the LISTEN one should match.
      expect(
        listeningInodeInProcNetText(
          '  sl  local_address rem_address   st tx_queue rx_queue tr tm->when '
              'retrnsmt uid  timeout inode\n'
              '  0:  0100007F:21C2 0100007F:1F90 01 00000000:00000000 '
              '00:00000000 00000000 1000        0 12345\n'
              '  1:  00000000:21C2 00000000:0000 0A 00000000:00000000 '
              '00:00000000 00000000 1000        0 67890\n',
          8642,
        ),
        '67890',
      );
      expect(
        listeningInodeInProcNetText(
          '  sl  local_address rem_address   st tx_queue rx_queue tr tm->when '
              'retrnsmt uid  timeout inode\n'
              '  0:  00000000:21C2 00000000:0000 0A 00000000:00000000 '
              '00:00000000 00000000 1000        0 67890\n',
          18642,
        ),
        isNull,
      );
    });

    test('hermesHomeFromEnvironText reads HERMES_HOME from NUL-separated env',
        () {
      expect(
        hermesHomeFromEnvironText(
          'PATH=/usr/bin\u0000'
          'HERMES_HOME=/root/.local/share/app.pistisai.pistisai/home\u0000'
          'USER=root\u0000',
        ),
        '/root/.local/share/app.pistisai.pistisai/home',
      );
      expect(
        hermesHomeFromEnvironText('PATH=/usr/bin\u0000USER=root\u0000'),
        isNull,
      );
      expect(hermesHomeFromEnvironText(''), isNull);
      // Empty value is treated as unset.
      expect(hermesHomeFromEnvironText('HERMES_HOME=\u0000'), isNull);
    });
  });
}

class _HermesCall {
  final List<String> args;
  final String home;

  const _HermesCall(this.args, this.home);
}

HermesBotInstallService _service({
  required Directory home,
  required List<_HermesCall> calls,
}) {
  return HermesBotInstallService(
    readHome: () => home.path,
    loadAsset: _loadAsset,
    runHermes: (List<String> args, {required String hermesHome}) async {
      calls.add(_HermesCall(args, hermesHome));
      if (_cronVerb(args) == 'list') {
        final created = calls.any((call) => _cronVerb(call.args) == 'create');
        return HermesCommandResult(
          exitCode: 0,
          stdout: created ? HermesBotInstallService.driftScanCronName : '',
        );
      }
      return const HermesCommandResult(exitCode: 0);
    },
  );
}

Future<List<int>> _loadAsset(String relativePath) {
  return File('assets/pistisai/hermes/$relativePath').readAsBytes();
}

File pluginFile(Directory home) {
  return File(_join(home.path, 'plugins/pistisai/plugin.yaml'));
}

String _join(String root, String relative) {
  return <String>[root, ...relative.split('/')].join(Platform.pathSeparator);
}

String? _cronVerb(List<String> args) {
  final cron = args.indexOf('cron');
  if (cron < 0 || cron + 1 >= args.length) {
    return null;
  }
  return args[cron + 1];
}
