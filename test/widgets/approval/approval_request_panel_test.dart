import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/desktop_control/desktop_control_models.dart';
import 'package:pistisai/widgets/approval/approval_request_panel.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('shows action summary and resolves approve/deny', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<ApprovalGateService>.value(
        value: gate,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ApprovalGateHost(child: Scaffold(body: Text('content'))),
        ),
      ),
    );

    final future = gate.requestApproval(
      CriticalAction(
        category: CriticalActionCategory.dataExport,
        title: 'Export settings',
        summary: 'Write settings JSON to a local file.',
        details: const {'filename': 'settings.json'},
        workflowId: 'settings.export',
      ),
    );
    await tester.pump();

    expect(find.text('Approval required'), findsOneWidget);
    expect(find.text('Export settings'), findsOneWidget);
    expect(find.text('Write settings JSON to a local file.'), findsOneWidget);
    expect(find.text('filename: settings.json'), findsOneWidget);
    expect(find.text('Workflow: settings.export'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.pump();

    final decision = await future;
    expect(decision.verdict, ApprovalVerdict.approved);
    expect(find.text('Approval required'), findsNothing);
    expect(gate.auditTrail, hasLength(1));
  });

  testWidgets('deny button records denied decision', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<ApprovalGateService>.value(
        value: gate,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ApprovalGateHost(child: Scaffold(body: Text('content'))),
        ),
      ),
    );

    final future = gate.requestApproval(
      CriticalAction(
        category: CriticalActionCategory.integrationCall,
        title: 'Revoke device',
        summary: 'Revoke cloud connector access.',
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Deny'));
    await tester.pump();

    final decision = await future;
    expect(decision.verdict, ApprovalVerdict.denied);
    expect(gate.auditTrail.single.verdict, ApprovalVerdict.denied);
  });

  testWidgets('host dispose denies pending requests', (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<ApprovalGateService>.value(
        value: gate,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ApprovalGateHost(child: Scaffold(body: Text('content'))),
        ),
      ),
    );

    final future = gate.requestApproval(
      CriticalAction(
        category: CriticalActionCategory.dataExport,
        title: 'Export settings',
        summary: 'Write settings JSON to a local file.',
      ),
    );
    await tester.pump();
    expect(gate.pendingRequests, hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());

    final decision = await future;
    expect(decision.verdict, ApprovalVerdict.denied);
    expect(decision.note, contains('host disposed'));
    expect(gate.pendingRequests, isEmpty);
  });

  testWidgets('desktop input card shows app, window, target, full text, keys', (
    tester,
  ) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    final longText = 'Line one\n${'x' * 600}END';

    await tester.pumpWidget(
      ChangeNotifierProvider<ApprovalGateService>.value(
        value: gate,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ApprovalGateHost(child: Scaffold(body: Text('content'))),
        ),
      ),
    );

    final future = gate.requestApproval(
      CriticalAction(
        category: CriticalActionCategory.desktopInput,
        title: 'Desktop control: typeText',
        summary: 'Requested by hermes.',
        requiresApproval: true,
        details: <String, dynamic>{
          DesktopInputApprovalKeys.requester: 'hermes',
          DesktopInputApprovalKeys.app: 'editor',
          DesktopInputApprovalKeys.window: 'notes.txt',
          DesktopInputApprovalKeys.actKind: 'typeText',
          DesktopInputApprovalKeys.targetRole: 'text',
          DesktopInputApprovalKeys.targetName: 'body',
          DesktopInputApprovalKeys.text: longText,
          DesktopInputApprovalKeys.keys: 'ctrl+s',
        },
      ),
    );
    await tester.pump();

    expect(
      find.text('hermes wants to do this on your desktop'),
      findsOneWidget,
    );
    expect(find.text('editor'), findsOneWidget);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('Type text'), findsOneWidget);
    expect(find.text('text: body'), findsOneWidget);
    expect(find.text('ctrl+s'), findsOneWidget);
    // The typed text is shown whole.
    expect(find.text(longText), findsOneWidget);
    expect(find.text('Approve once'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);

    await tester.tap(find.text('Deny'));
    await tester.pump();
    expect((await future).verdict, ApprovalVerdict.denied);
  });
}
