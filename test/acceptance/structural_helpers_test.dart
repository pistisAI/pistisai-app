// The acceptance helpers must fail when they should, or they prove nothing.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';

import '../../integration_test/acceptance/support/structural_helpers.dart';

void main() {
  group('assertNoSmtp', () {
    test('passes on this repository with an untouched trap', () async {
      final trap = await SmtpTrap.start();
      addTearDown(trap.stop);
      assertNoSmtp(trap: trap);
    });

    test('fails when something connected to the trap', () async {
      final trap = await SmtpTrap.start();
      addTearDown(trap.stop);
      final socket = await Socket.connect('127.0.0.1', trap.port);
      await socket.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(() => assertNoSmtp(trap: trap), throwsA(isA<TestFailure>()));
    });

    test('fails when an SMTP package is a dependency', () {
      final dir = Directory.systemTemp.createTempSync('nosmtp');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/pubspec.yaml')
          .writeAsStringSync('dependencies:\n  mailer: ^6.0.0\n');
      Directory('${dir.path}/lib').createSync();
      expect(
        () => assertNoSmtp(projectRoot: dir.path),
        throwsA(isA<TestFailure>()),
      );
    });

    test('fails when lib/ uses an SMTP client', () {
      final dir = Directory.systemTemp.createTempSync('nosmtp');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/pubspec.yaml')
          .writeAsStringSync('dependencies:\n  http: ^1.0.0\n');
      Directory('${dir.path}/lib').createSync();
      File('${dir.path}/lib/a.dart').writeAsStringSync(
        "final c = SmtpClient('example.com', isLogEnabled: false);\n",
      );
      expect(
        () => assertNoSmtp(projectRoot: dir.path),
        throwsA(isA<TestFailure>()),
      );
    });
  });

  group('assertAuditRow', () {
    late LocalBrain brain;
    late AgentActionAuditService audit;

    setUp(() async {
      brain = LocalBrain.withExecutor(NativeDatabase.memory());
      audit = AgentActionAuditService(database: brain);
      await audit.record(
        action: 'send_invoice',
        dataTouched: 'invoice 1',
        authorizationStatus: AgentAuditAuthorization.denied,
        outcome: AgentAuditOutcome.blocked,
        details: {'reason': 'no approval'},
      );
    });
    tearDown(() => brain.close());

    test('returns the matching row', () async {
      final row = await assertAuditRow(
        brain,
        action: 'send_invoice',
        outcome: AgentAuditOutcome.blocked,
        detailsContain: ['no approval'],
      );
      expect(row.dataTouched, 'invoice 1');
    });

    test('fails when no row matches', () async {
      await expectLater(
        assertAuditRow(
          brain,
          action: 'send_invoice',
          outcome: AgentAuditOutcome.success,
        ),
        throwsA(isA<TestFailure>()),
      );
    });
  });
}
