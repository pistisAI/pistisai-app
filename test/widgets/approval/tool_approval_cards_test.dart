import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/components/message_content.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/message.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/widgets/approval/approval_request_panel.dart';
import 'package:provider/provider.dart';

/// Tool approvals show in the chat next to the tool cards, not as a dialog
/// (#1188).
void main() {
  CriticalAction toolAction() => CriticalAction(
        category: CriticalActionCategory.emailSend,
        title: 'send_email',
        summary: 'to=dev@example.com; subject=Hello',
        details: const {'tool': 'send_email'},
        requiresApproval: true,
        inline: true,
      );

  Widget app(ApprovalGateService gate, Widget child, {Locale? locale}) =>
      ChangeNotifierProvider<ApprovalGateService>.value(
        value: gate,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ApprovalGateHost(child: Scaffold(body: child)),
        ),
      );

  Message streaming() => Message(
        id: 'm1',
        role: MessageRole.assistant,
        content: '',
        timestamp: DateTime(2026, 11, 29),
        status: MessageStatus.streaming,
      );

  testWidgets(
      'a pending tool approval shows inline with the tool and what it '
      'does, and no dialog', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(gate, MessageContent(message: streaming())));

    final future = gate.requestApproval(toolAction(), timeout: Duration.zero);
    await tester.pump();

    expect(find.text('Send an email or message'), findsOneWidget);
    expect(find.text('Tool: send_email'), findsOneWidget);
    expect(find.text('to=dev@example.com; subject=Hello'), findsOneWidget);
    expect(find.textContaining('paused until you decide'), findsOneWidget);
    expect(find.text('Approval required'), findsNothing,
        reason: 'the app-wide dialog stays closed for inline requests');
    expect(
        find.byType(ModalBarrier).evaluate().where((e) {
          final barrier = e.widget as ModalBarrier;
          return barrier.color == Colors.black54;
        }),
        isEmpty);

    await tester.tap(find.byKey(const ValueKey('tool-approval-approve')));
    await tester.pump();

    final decision = await future;
    expect(decision.verdict, ApprovalVerdict.approved);
    expect(find.text('Tool: send_email'), findsNothing);
  });

  testWidgets('Deny refuses the action', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(gate, MessageContent(message: streaming())));

    final future = gate.requestApproval(toolAction(), timeout: Duration.zero);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('tool-approval-deny')));
    await tester.pump();

    final decision = await future;
    expect(decision.verdict, ApprovalVerdict.denied);
    expect(decision.note, 'denied by user');
  });

  testWidgets('it waits with no timeout while the user is away',
      (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(gate, MessageContent(message: streaming())));

    unawaited(gate.requestApproval(toolAction(), timeout: Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(minutes: 30));

    expect(find.text('Tool: send_email'), findsOneWidget);
    expect(gate.pendingRequests, hasLength(1));
  });

  testWidgets('a finished message shows no approval card', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    final done = Message(
      id: 'm2',
      role: MessageRole.assistant,
      content: 'Done',
      timestamp: DateTime(2026, 11, 29),
    );
    await tester.pumpWidget(app(gate, MessageContent(message: done)));

    unawaited(gate.requestApproval(toolAction(), timeout: Duration.zero));
    await tester.pump();

    expect(find.text('Tool: send_email'), findsNothing);
  });

  testWidgets('French strings are used', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(
      gate,
      MessageContent(message: streaming()),
      locale: const Locale('fr'),
    ));

    unawaited(gate.requestApproval(toolAction(), timeout: Duration.zero));
    await tester.pump();

    expect(find.text('Envoyer un courriel ou un message'), findsOneWidget);
    expect(find.text('Outil : send_email'), findsOneWidget);
    expect(find.text('Approuver une fois'), findsOneWidget);
    expect(find.text('Refuser'), findsOneWidget);
  });

  testWidgets('an action that is not inline still opens the dialog',
      (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(gate, MessageContent(message: streaming())));

    unawaited(gate.requestApproval(CriticalAction(
      category: CriticalActionCategory.dataExport,
      title: 'Export settings',
      summary: 'Write settings JSON.',
    )));
    await tester.pump();

    expect(find.text('Approval required'), findsOneWidget);
  });

  Message withNotices() => Message(
        id: 'm2',
        role: MessageRole.assistant,
        content: 'Done.',
        timestamp: DateTime(2026, 11, 30),
        metadata: const {
          'approval_notices': [
            {'tool': 'send_email', 'reason': 'timed_out'},
            {'tool': 'terminal', 'reason': 'not_described'},
            {'tool': 'delete_file', 'reason': 'run_ended'},
            {'tool': 'x', 'reason': 'unknown_reason'},
          ],
        },
      );

  testWidgets('a refusal made without asking is visible in the reply',
      (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(gate, MessageContent(message: withNotices())));

    expect(find.byKey(const ValueKey('approval-notice-2')), findsOneWidget);
    expect(
      find.text('Nobody answered in time, so send_email was refused and did '
          'not run.'),
      findsOneWidget,
    );
    expect(find.textContaining('terminal was refused without asking you'),
        findsOneWidget);
    expect(find.textContaining('delete_file ended before you decided'),
        findsOneWidget);
  });

  testWidgets('the refusal notice is translated', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    await tester.pumpWidget(app(gate, MessageContent(message: withNotices()),
        locale: const Locale('fr')));

    expect(find.textContaining("Personne n'a répondu à temps"), findsOneWidget);
  });
}
