// Structural assertions for the acceptance tests (plan WP-03).
//
// They check what the app did, never what a model happened to say: a model's
// wording changes between runs, a mail connection or a database row does not.
//
// Implemented here: [assertNoSmtp] and [assertAuditRow].
// Not implemented yet, because their journeys do not exist yet: the citation,
// CSV total and egress helpers arrive with their journey tests and with the
// egress audit; nothing here pretends to cover them.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';

/// A loopback listener that stands in for a mail server's SMTP port.
///
/// Point anything that could send mail at [port]; whatever connects is
/// counted. Binds to loopback only.
class SmtpTrap {
  SmtpTrap._(this._server);

  final ServerSocket _server;
  final List<String> connections = [];
  late final StreamSubscription<Socket> _sub;

  static Future<SmtpTrap> start() async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final trap = SmtpTrap._(server);
    trap._sub = server.listen((socket) {
      trap.connections.add(
        '${socket.remoteAddress.address}:${socket.remotePort}',
      );
      socket.destroy();
    });
    return trap;
  }

  int get port => _server.port;

  Future<void> stop() async {
    await _sub.cancel();
    await _server.close();
  }
}

/// Packages that exist to send mail. `enough_mail` is deliberately not here:
/// the IMAP connector uses it and it also ships an SMTP client, so for it the
/// check below looks for the SMTP client itself.
const _smtpDependencies = {'mailer', 'mailgun', 'sendgrid_mailer'};

/// Names of SMTP client code that must not appear under `lib/`.
final _smtpUsage = RegExp(r'SmtpClient|enough_mail_smtp|smtp_client');

/// Fails when mail could have been sent over SMTP.
///
/// Two checks, both real:
///  1. the app has no SMTP client: no mail-sending package in `pubspec.yaml`
///     and no SMTP client code or import under `lib/` (the IMAP connector
///     has no send path);
///  2. when a [trap] is given, nothing connected to it during the test.
///
/// [projectRoot] is the repository root (the directory with `pubspec.yaml`).
void assertNoSmtp({SmtpTrap? trap, String projectRoot = '.'}) {
  final pubspec = File('$projectRoot/pubspec.yaml');
  expect(
    pubspec.existsSync(),
    isTrue,
    reason: 'assertNoSmtp needs pubspec.yaml under $projectRoot',
  );
  final deps = pubspec
      .readAsLinesSync()
      .where((l) => RegExp(r'^\s{2}[a-z0-9_]+\s*:').hasMatch(l))
      .map((l) => l.trim().split(':').first)
      .toSet();
  expect(
    deps.intersection(_smtpDependencies),
    isEmpty,
    reason: 'an SMTP package is a dependency',
  );

  final lib = Directory('$projectRoot/lib');
  expect(lib.existsSync(), isTrue, reason: 'no lib/ under $projectRoot');
  final offenders = <String>[];
  for (final file in lib.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    for (final line in file.readAsLinesSync()) {
      final t = line.trim();
      final isDependencyImport =
          t.startsWith('import ') &&
          _smtpDependencies.any((d) => t.contains('package:$d/'));
      if (isDependencyImport || _smtpUsage.hasMatch(t)) {
        offenders.add('${file.path}: $t');
      }
    }
  }
  expect(offenders, isEmpty, reason: 'SMTP client imports under lib/');

  if (trap != null) {
    expect(
      trap.connections,
      isEmpty,
      reason: 'something connected to the SMTP trap',
    );
  }
}

/// Fails unless the audit journal holds a row matching every given field.
///
/// Matches by equality on the fields that are not null. [detailsContain]
/// checks that the row's details JSON contains each text. Returns the first
/// matching row so a test can look at it further.
Future<AgentActionAuditEntry> assertAuditRow(
  LocalBrain brain, {
  String? action,
  String? dataTouched,
  String? authorizationStatus,
  String? outcome,
  String? agentId,
  String? authorizedBy,
  List<String> detailsContain = const [],
}) async {
  final rows = await brain.getAgentActionAuditEntries(limit: 10000);
  bool matches(AgentActionAuditEntry r) =>
      (action == null || r.action == action) &&
      (dataTouched == null || r.dataTouched == dataTouched) &&
      (authorizationStatus == null ||
          r.authorizationStatus == authorizationStatus) &&
      (outcome == null || r.outcome == outcome) &&
      (agentId == null || r.agentId == agentId) &&
      (authorizedBy == null || r.authorizedBy == authorizedBy) &&
      detailsContain.every((s) => (r.detailsJson ?? '').contains(s));
  final hit = rows.where(matches).toList();
  expect(
    hit,
    isNotEmpty,
    reason:
        'no audit row matches action=$action dataTouched=$dataTouched '
        'authorization=$authorizationStatus outcome=$outcome agent=$agentId '
        'by=$authorizedBy details~$detailsContain; the journal has '
        '${rows.length} rows: '
        '${rows.take(10).map((r) => '${r.action}/${r.outcome}').join(', ')}',
  );
  return hit.first;
}
