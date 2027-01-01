import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_bot_install_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('hermesHomeFromProcessText', () {
    test('returns the home from the real launcher command text', () {
      const text =
          "python3 -I -c \"import sys; sys.path.insert(0, '/root/j1home53/"
          ".local/share/app.pistisai.pistisai/hermes-agent')\"";
      expect(
        hermesHomeFromProcessText(text),
        '/root/j1home53/.local/share/app.pistisai.pistisai',
      );
    });

    test('returns the home when the path is followed by a closing paren', () {
      // A common pattern: the agent path is the last argument of a parenthesised
      // launch line, e.g. `.../hermes-agent')`. The terminator must accept `)`.
      const text =
          "exec '/srv/agents/pistisai/local/share/app.pistisai.pistisai/"
          "hermes-agent')";
      expect(
        hermesHomeFromProcessText(text),
        '/srv/agents/pistisai/local/share/app.pistisai.pistisai',
      );
    });

    test('returns the dot-hermes home when no hermes-agent segment is present',
        () {
      expect(
        hermesHomeFromProcessText('/Users/someone/.hermes/bin/hermes'),
        '/Users/someone/.hermes',
      );
    });

    test('returns null when no recognisable home appears', () {
      expect(hermesHomeFromProcessText('/usr/bin/python3 -c "pass"'), isNull);
    });
  });

  group('homeFromLinuxPid', () {
    late Directory procRoot;

    setUp(() {
      procRoot =
          Directory.systemTemp.createTempSync('pistisai-hermes-procroot');
    });

    tearDown(() {
      if (procRoot.existsSync()) {
        procRoot.deleteSync(recursive: true);
      }
    });

    test('reads HERMES_HOME from a fake /proc/<pid>/environ file', () async {
      const pid = 4242;
      const expectedHome = '/var/lib/pistisai/agents/home42';
      final pidDir = Directory('${procRoot.path}/$pid')..createSync();
      File('${pidDir.path}/environ').writeAsBytesSync(
        <int>[
          ...utf8.encode('PATH=/usr/bin'),
          0,
          ...utf8.encode('HOME=/root'),
          0,
          ...utf8.encode('HERMES_HOME=$expectedHome'),
          0,
          ...utf8.encode('LANG=C'),
          0,
        ],
      );

      final home = await homeFromLinuxPid(
        pid,
        runner: _silentRunner,
        procRoot: procRoot.path,
      );

      expect(home, expectedHome);
    });

    test('returns null when neither environ nor ps yields a home', () async {
      const pid = 7777;
      final pidDir = Directory('${procRoot.path}/$pid')..createSync();
      // No environ, no ps output.
      final home = await homeFromLinuxPid(
        pid,
        runner: _emptyPsRunner,
        procRoot: procRoot.path,
      );
      expect(home, isNull);
      expect(pidDir.existsSync(), isTrue);
    });
  });

  group('listeningHermesHome (Linux /proc fallback)', () {
    late Directory procRoot;
    const port = 8642;
    final portHex = port.toRadixString(16).toUpperCase().padLeft(4, '0');
    const inode = '987654';
    const agentPid = 31337;
    const expectedHome = '/srv/pistisai/home-j1';

    setUp(() {
      procRoot =
          Directory.systemTemp.createTempSync('pistisai-hermes-listen');
      // /proc/net/tcp: one LISTEN row on the requested port. The `net`
      // directory must exist before we can create the file underneath it.
      Directory('${procRoot.path}/net').createSync();
      File('${procRoot.path}/net/tcp').writeAsStringSync(
        // Mirrors a real /proc/net/tcp row: 17+ whitespace-separated columns
        // with the inode at column index 9 (0-based) and state 0A == LISTEN.
        '   0: 00000000:$portHex 00000000:0000 0A '
        '00000000:00000000 00:00000000 00000000 0 0 $inode 1 '
        '0000000000000000 100 0 0 10 0',
      );
      // Agent pid with fd → socket:[inode] and an environ carrying HERMES_HOME.
      final pidDir = Directory('${procRoot.path}/$agentPid')..createSync();
      final fdDir = Directory('${pidDir.path}/fd')..createSync();
      Link('${fdDir.path}/3').createSync('socket:[$inode]');
      File('${pidDir.path}/environ').writeAsBytesSync(
        <int>[
          ...utf8.encode('HERMES_HOME=$expectedHome'),
          0,
        ],
      );
    });

    tearDown(() {
      if (procRoot.existsSync()) {
        procRoot.deleteSync(recursive: true);
      }
    });

    test(
        'resolves the home from /proc when lsof raises ProcessException',
        () async {
      final home = await listeningHermesHome(
        port,
        runner: _throwingLsofRunner,
        procRoot: procRoot.path,
      );
      expect(home, expectedHome);
    });

    test('returns null when neither lsof nor /proc knows the listener',
        () async {
      // Empty /proc root: no listening sockets, no agent pid.
      procRoot.deleteSync(recursive: true);
      procRoot.createSync();
      final home = await listeningHermesHome(
        port,
        runner: _throwingLsofRunner,
        procRoot: procRoot.path,
      );
      expect(home, isNull);
    });
  });
}

/// Runner that throws ProcessException for every lsof invocation but
/// succeeds for anything else (the Linux leg only shells out to lsof/ps,
/// and we are not exercising the ps fallback here).
Future<HermesCommandResult> _throwingLsofRunner(
  String executable,
  List<String> args,
) async {
  if (executable == 'lsof') {
    throw const ProcessException('lsof', <String>[], 'No such file or directory');
  }
  if (executable == 'ps') {
    return const HermesCommandResult(exitCode: 0, stdout: '');
  }
  return const HermesCommandResult(exitCode: 0);
}

/// Runner that never throws and never returns useful output — for the
/// "no env, no listener" null case.
Future<HermesCommandResult> _silentRunner(
  String executable,
  List<String> args,
) async {
  return const HermesCommandResult(exitCode: 0, stdout: '');
}

Future<HermesCommandResult> _emptyPsRunner(
  String executable,
  List<String> args,
) async {
  return const HermesCommandResult(exitCode: 0, stdout: '');
}
