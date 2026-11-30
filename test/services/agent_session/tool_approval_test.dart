import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/agent_session/harness_event.dart';
import 'package:pistisai/services/agent_session/hermes_owned_session.dart';
import 'package:pistisai/services/agent_session/tool_approval_coordinator.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';

/// A person approves agent-initiated critical actions (#1188).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  HarnessApprovalRequested request({
    String runId = 'run_1',
    String requestId = 'req_1',
    String command = '<terminal> (plugin approval rule)',
    String description = '[shell] rm -rf build',
    List<String> choices = const ['once', 'deny'],
    bool attended = true,
  }) =>
      HarnessApprovalRequested(
        channelId: 'chan',
        runId: runId,
        requestId: requestId,
        command: command,
        description: description,
        choices: choices,
        attended: attended,
      );

  group('approval.request event', () {
    test('is mapped from the SSE payload with its run and request ids', () {
      final event = harnessEventForSse(
        channelId: 'chan',
        event: const HermesSseEvent(name: 'approval.request', data: {
          'event': 'approval.request',
          'run_id': 'run_9',
          'request_id': 'abc',
          'command': '<send_email> (plugin approval rule)',
          'description': '[email_send] to=dev@example.com; subject=Hi',
          'choices': ['once', 'session', 'always', 'deny'],
        }),
      );

      final approval = event as HarnessApprovalRequested;
      expect(approval.runId, 'run_9');
      expect(approval.requestId, 'abc');
      expect(approval.toolName, 'send_email');
      expect(approval.categorySlug, 'email_send');
      expect(approval.preview, 'to=dev@example.com; subject=Hi');
      expect(approval.describesAction, isTrue);
      expect(approval.canApproveOnce, isTrue);
      expect(approval.attended, isTrue);
    });

    test('without ids it becomes an error, never a silent drop', () {
      final event = harnessEventForSse(
        channelId: 'chan',
        event: const HermesSseEvent(
          name: 'approval.request',
          data: {'command': '<terminal> (plugin approval rule)'},
        ),
      );
      expect(event, isA<HarnessError>());
      expect(
        (event as HarnessError).code,
        HarnessErrorCode.approvalUnreadable,
      );
    });

    test('without a request id it reports approvalUnreadable', () {
      final event = harnessEventForSse(
        channelId: 'chan',
        event: const HermesSseEvent(
          name: 'approval.request',
          data: {'run_id': 'run_1', 'command': '<terminal> (rule)'},
        ),
      );
      expect(event, isA<HarnessError>());
      expect(
        (event as HarnessError).code,
        HarnessErrorCode.approvalUnreadable,
      );
    });

    test('a payload without a tool name is not described', () {
      expect(
        request(command: '', description: 'something').describesAction,
        isFalse,
      );
      expect(
        request(command: '<x> (plugin approval rule)', description: 'no tag')
            .describesAction,
        isFalse,
      );
      // A plain command Hermes flagged itself is described by the command.
      expect(
        request(command: 'rm -rf /', description: 'dangerous').describesAction,
        isTrue,
      );
    });
  });

  group('respondApproval', () {
    test('posts once or deny to the run, never session or always', () async {
      final bodies = <Map<String, Object?>>[];
      final paths = <String>[];
      final client = MockClient((req) async {
        paths.add('${req.method} ${req.url.path}');
        bodies.add(jsonDecode(req.body) as Map<String, Object?>);
        return http.Response('{"resolved":true}', 200);
      });
      final api = HermesOwnedSessionApi(
        baseUrl: 'http://127.0.0.1:8642',
        headers: () => const {'Content-Type': 'application/json'},
        client: client,
      );

      expect(
        await api.respondApproval(
            runId: 'run_1', requestId: 'r1', approve: true),
        isTrue,
      );
      expect(
        await api.respondApproval(
            runId: 'run_1', requestId: 'r2', approve: false),
        isTrue,
      );

      expect(paths, everyElement('POST /v1/runs/run_1/approval'));
      expect(bodies[0], {'choice': 'once', 'request_id': 'r1'});
      expect(bodies[1], {'choice': 'deny', 'request_id': 'r2'});
    });

    test('is false when Hermes is not waiting any more', () async {
      for (final response in [
        http.Response('{"error":"approval_not_pending"}', 409),
        http.Response('{"resolved":false}', 200),
        http.Response('not json', 200),
      ]) {
        final api = HermesOwnedSessionApi(
          baseUrl: 'http://127.0.0.1:8642',
          headers: () => const {},
          client: MockClient((_) async => response),
        );
        expect(
          await api.respondApproval(
              runId: 'run_1', requestId: 'r1', approve: true),
          isFalse,
        );
      }
    });
  });

  group('ToolApprovalCoordinator', () {
    late ApprovalGateService gate;
    late LocalBrain db;
    late AgentActionAuditService audit;
    late List<({String runId, String requestId, bool approve})> responses;
    var delivered = true;
    late List<ToolApprovalNotice> notices;

    ToolApprovalCoordinator build({Duration? unattended}) =>
        ToolApprovalCoordinator(
          gate: gate,
          respond: ({
            required String runId,
            required String requestId,
            required bool approve,
          }) async {
            responses.add((
              runId: runId,
              requestId: requestId,
              approve: approve,
            ));
            return delivered;
          },
          audit: () => audit,
          agentName: () => 'agent',
          onNotice: notices.add,
          unattendedTimeout: unattended ?? const Duration(minutes: 5),
        );

    setUp(() {
      gate = ApprovalGateService();
      db = LocalBrain.withExecutor(NativeDatabase.memory());
      audit = AgentActionAuditService(database: db);
      responses = [];
      notices = [];
      delivered = true;
    });

    tearDown(() async {
      gate.dispose();
      await db.close();
    });

    test('an interactive request waits with no timeout until the user decides',
        () {
      fakeAsync((async) {
        final coordinator = build();
        unawaited(coordinator.onApprovalRequested(request()));
        async.flushMicrotasks();

        expect(gate.pendingRequests, hasLength(1));
        expect(gate.pendingRequests.single.inline, isTrue);
        // Far beyond the gate's 5 minute default and the unattended limit.
        async.elapse(const Duration(hours: 3));
        expect(gate.pendingRequests, hasLength(1));
        expect(responses, isEmpty);

        gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
        async.flushMicrotasks();

        expect(responses, hasLength(1));
        expect(responses.single.approve, isTrue);
        expect(responses.single.runId, 'run_1');
        expect(responses.single.requestId, 'req_1');
      });
    });

    test('approve answers once and records authorizedBy user', () async {
      final coordinator = build();
      final done = coordinator.onApprovalRequested(request());
      await Future<void>.delayed(Duration.zero);
      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
      await done;

      expect(responses.single.approve, isTrue);
      final row = (await audit.list()).single;
      expect(row.action, 'tool.approval');
      expect(row.dataTouched, 'tool:terminal');
      expect(row.authorizationStatus, AgentAuditAuthorization.authorized);
      expect(row.authorizedBy, 'user');
      expect(row.outcome, AgentAuditOutcome.success);
      final details = jsonDecode(row.detailsJson!) as Map<String, dynamic>;
      expect(details['mode'], 'interactive');
      expect(details['category'], 'shell');
      expect(details['delivered'], isTrue);
    });

    test('deny reaches the harness as a refusal and is audited as denied',
        () async {
      final coordinator = build();
      final done = coordinator.onApprovalRequested(request());
      await Future<void>.delayed(Duration.zero);
      gate.resolve(
        gate.pendingRequests.single.id,
        ApprovalVerdict.denied,
        note: 'denied by user',
      );
      await done;

      expect(responses.single.approve, isFalse);
      final row = (await audit.list()).single;
      expect(row.authorizationStatus, AgentAuditAuthorization.denied);
      expect(row.authorizedBy, 'user');
      expect(row.outcome, AgentAuditOutcome.blocked);
    });

    test('several requests queue and are answered by their own id', () async {
      final coordinator = build();
      final first = coordinator.onApprovalRequested(request(requestId: 'a'));
      final second = coordinator.onApprovalRequested(request(requestId: 'b'));
      await Future<void>.delayed(Duration.zero);
      expect(gate.pendingRequests, hasLength(2));

      final ids = gate.pendingRequests.map((a) => a.id).toList();
      gate.resolve(ids[1], ApprovalVerdict.denied, note: 'denied by user');
      gate.resolve(ids[0], ApprovalVerdict.approved);
      await Future.wait([first, second]);

      final byRequest = {for (final r in responses) r.requestId: r.approve};
      expect(byRequest, {'a': true, 'b': false});
    });

    test('a request that does not say what it is is refused without asking',
        () async {
      final coordinator = build();
      await coordinator.onApprovalRequested(
        request(command: '', description: 'unknown'),
      );

      expect(gate.pendingRequests, isEmpty);
      expect(responses.single.approve, isFalse);
      final row = (await audit.list()).single;
      expect(row.authorizationStatus, AgentAuditAuthorization.denied);
      expect(row.authorizedBy, 'none');
    });

    test('a request that cannot be approved once is refused without asking',
        () async {
      final coordinator = build();
      await coordinator.onApprovalRequested(request(choices: const ['deny']));

      expect(gate.pendingRequests, isEmpty);
      expect(responses.single.approve, isFalse);
      expect(notices.single.reason, ToolApprovalNoticeReason.notDescribed);
    });

    test('a person pressing Deny or Approve raises no notice', () async {
      final coordinator = build();
      final deny = coordinator.onApprovalRequested(request());
      await Future<void>.delayed(Duration.zero);
      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.denied,
          note: 'denied by user');
      await deny;
      final ok = coordinator.onApprovalRequested(request(requestId: 'req_2'));
      await Future<void>.delayed(Duration.zero);
      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
      await ok;
      expect(notices, isEmpty);
    });

    test('an unattended request auto-denies after five minutes and says so',
        () {
      fakeAsync((async) {
        final coordinator = build();
        unawaited(coordinator.onApprovalRequested(request(attended: false)));
        async.flushMicrotasks();
        expect(gate.pendingRequests, hasLength(1));

        async.elapse(const Duration(minutes: 4, seconds: 59));
        expect(gate.pendingRequests, hasLength(1));
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        expect(gate.pendingRequests, isEmpty);
        expect(responses.single.approve, isFalse);
        expect(gate.auditTrail.single.note, 'denied (timed out)');
        expect(notices.single.reason, ToolApprovalNoticeReason.timedOut);
        expect(notices.single.tool, 'terminal');
        expect(notices.single.channelId, 'chan');
      });
    });

    test('the timeout notice follows the gate flag, not the note wording', () {
      fakeAsync((async) {
        final coordinator = build();
        unawaited(coordinator.onApprovalRequested(request(attended: false)));
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 5, seconds: 1));
        async.flushMicrotasks();
        expect(notices.single.reason, ToolApprovalNoticeReason.timedOut);

        // Same wording without the flag is not a timeout.
        notices.clear();
        unawaited(coordinator
            .onApprovalRequested(request(requestId: 'req_2', attended: false)));
        async.flushMicrotasks();
        gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.denied,
            note: 'denied (timed out)');
        async.flushMicrotasks();
        expect(notices, isEmpty);
      });
    });

    test('a request whose run ended is dropped and not answered', () async {
      final coordinator = build();
      final done = coordinator.onApprovalRequested(request());
      await Future<void>.delayed(Duration.zero);
      expect(gate.pendingRequests, hasLength(1));

      coordinator.onRunEnded('chan');
      await done;

      expect(gate.pendingRequests, isEmpty);
      expect(responses, isEmpty);
      expect(notices.single.reason, ToolApprovalNoticeReason.runEnded);
      final row = (await audit.list()).single;
      expect(row.authorizationStatus, AgentAuditAuthorization.denied);
      expect(row.authorizedBy, 'none');
    });

    test('an approval Hermes no longer waits for is not recorded as run',
        () async {
      delivered = false;
      final coordinator = build();
      final done = coordinator.onApprovalRequested(request());
      await Future<void>.delayed(Duration.zero);
      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
      await done;

      final row = (await audit.list()).single;
      expect(row.outcome, AgentAuditOutcome.failure);
      final details = jsonDecode(row.detailsJson!) as Map<String, dynamic>;
      expect(details['delivered'], isFalse);
    });

    test('the decision is kept for the tool\'s own audit row, once', () async {
      final coordinator = build();
      final done = coordinator.onApprovalRequested(request());
      await Future<void>.delayed(Duration.zero);
      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
      await done;

      expect(coordinator.takeRecord('terminal')?.approved, isTrue);
      expect(coordinator.takeRecord('terminal'), isNull);
    });

    test('nothing is ever recorded as auto_allowed', () async {
      final coordinator = build();
      for (final decision in [
        ApprovalVerdict.approved,
        ApprovalVerdict.denied
      ]) {
        final done = coordinator.onApprovalRequested(request());
        await Future<void>.delayed(Duration.zero);
        gate.resolve(gate.pendingRequests.single.id, decision,
            note: decision == ApprovalVerdict.denied ? 'denied by user' : null);
        await done;
      }
      await coordinator
          .onApprovalRequested(request(command: '', description: ''));

      for (final row in await audit.list()) {
        expect(row.authorizationStatus,
            isNot(AgentAuditAuthorization.autoAllowed));
      }
    });
  });

  group('stream to a person', () {
    String sse(String event, Map<String, Object?> data) =>
        'event: $event\ndata: ${jsonEncode(data)}\n\n';

    test(
        'a paused tool call blocks the stream consumer\'s answer until the '
        'user decides, then posts once', () async {
      final body = StreamController<List<int>>();
      final posts = <Map<String, Object?>>[];
      final client = MockClient.streaming((req, bodyStream) async {
        if (req.url.path == '/api/sessions/s1/chat/stream') {
          return http.StreamedResponse(body.stream, 200);
        }
        if (req.url.path == '/v1/runs/run_1/approval') {
          posts.add(jsonDecode(await bodyStream.bytesToString())
              as Map<String, Object?>);
          return http.StreamedResponse(
              Stream.value(utf8.encode('{"resolved":true}')), 200);
        }
        return http.StreamedResponse(const Stream.empty(), 500);
      });
      final service = HermesStreamingService(client: client);
      final gate = ApprovalGateService();
      final coordinator = ToolApprovalCoordinator(
        gate: gate,
        respond: service.respondApproval,
      );
      service.approvalSink = coordinator;
      addTearDown(() {
        service.dispose();
        gate.dispose();
      });

      final events = <HarnessEvent>[];
      final sub = service
          .streamOwnedSessionChat(
              channelId: 'chan', sessionId: 's1', message: 'send it')
          .listen(events.add);
      body.add(utf8.encode(sse('run.started', {'run_id': 'run_1'})));
      body.add(utf8.encode(sse('approval.request', {
        'run_id': 'run_1',
        'request_id': 'r1',
        'command': '<send_email> (plugin approval rule)',
        'description': '[email_send] to=dev@example.com',
        'choices': ['once', 'deny'],
      })));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Waiting: shown to the user, nothing sent to Hermes yet.
      expect(events.whereType<HarnessApprovalRequested>(), hasLength(1));
      expect(gate.pendingRequests, hasLength(1));
      expect(gate.pendingRequests.single.title, 'send_email');
      expect(gate.pendingRequests.single.category,
          CriticalActionCategory.emailSend);
      expect(posts, isEmpty);

      gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(posts, [
        {'choice': 'once', 'request_id': 'r1'},
      ]);

      await body.close();
      await sub.cancel();
    });

    test('without a sink every request is denied at once', () async {
      final posts = <Map<String, Object?>>[];
      final client = MockClient.streaming((req, bodyStream) async {
        if (req.url.path == '/api/sessions/s1/chat/stream') {
          return http.StreamedResponse(
            Stream.value(utf8.encode(sse('approval.request', {
              'run_id': 'run_1',
              'request_id': 'r1',
              'command': '<terminal> (plugin approval rule)',
              'description': '[shell] ls',
              'choices': ['once', 'deny'],
            }))),
            200,
          );
        }
        posts.add(jsonDecode(await bodyStream.bytesToString())
            as Map<String, Object?>);
        return http.StreamedResponse(
            Stream.value(utf8.encode('{"resolved":true}')), 200);
      });
      final service = HermesStreamingService(client: client);
      addTearDown(service.dispose);

      await service
          .streamOwnedSessionChat(
              channelId: 'chan', sessionId: 's1', message: 'x')
          .drain<void>();
      await Future<void>.delayed(Duration.zero);

      expect(posts, [
        {'choice': 'deny', 'request_id': 'r1'},
      ]);
    });
  });

  group('CriticalTools', () {
    test('names the plugin sends to a person map to a category', () {
      const expected = {
        'terminal': 'shell',
        'execute_code': 'shell',
        'write_file': 'file_write',
        'patch': 'file_write',
        'send_email': 'email_send',
        'mcp_gmail_send_message': 'email_send',
        'mcp_mail_reply_email': 'email_send',
        'mcp_billing_send_invoice': 'email_send',
        'mcp_bank_create_payment': 'payment',
        'mcp_shop_refund_order': 'payment',
        'delete_file': 'delete',
        'mcp_drive_trash_file': 'delete',
      };
      expected.forEach((tool, slug) {
        expect(CriticalTools.categorySlug(tool), slug, reason: tool);
      });
    });

    test('read-only tools are not critical by name', () {
      for (final tool in [
        'read_file',
        'search_files',
        'web_search',
        'session_search',
        'memory',
        'mcp_gmail_search_emails',
        'mcp_drive_list_files',
        'browser_snapshot',
        'vision_analyze',
      ]) {
        expect(CriticalTools.needsApproval(tool), isFalse, reason: tool);
      }
    });
  });
}
