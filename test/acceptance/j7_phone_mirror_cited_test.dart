// Journey J7 acceptance, automated headless (#1338): the phone client reaches
// the same desktop hub, mirrors the same session conversation, asks a
// follow-up over the desktop's indexed documents, and receives an answer that
// cites the exact PDF file name and page number.
//
// What is real:
//   - LocalBrain + KnowledgeBaseService + KnowledgeChatContext indexing a real
//     multi-page PDF (buildMinimalPdf) with distinct facts per page.
//   - RouterServer bound on loopback with a configured authSecret, exposing
//     GET /api/pistisai/hub, GET /api/sessions,
//     GET /api/sessions/<id>/messages, and POST /api/pistisai/messages.
//   - Bearer-token enforcement and tailnet-vs-LAN accessDecision checks.
//   - Citation extraction and verification against the real indexed PDF bytes
//     and page number (same contract as J2).
//
// What is a deterministic stand-in:
//   - An in-process loopback HTTP server standing in for the co-resident
//     Hermes gateway (holds the shared session transcript and echoes the
//     deterministic `[n]`-citing answer without calling an external model).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_chat_context.dart';
import 'package:pistisai/services/rate_limit_manager.dart';
import 'package:pistisai/services/router_server.dart';

import '../helpers/minimal_pdf.dart';

Future<int> _availableLoopbackPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

/// Minimal in-process loopback stand-in for the co-resident Hermes gateway.
/// Stores one shared session transcript so desktop and phone clients observe
/// the exact same turns through [RouterServer].
class _FakeHermesGateway {
  _FakeHermesGateway({required this.sessionId});

  final String sessionId;
  HttpServer? _server;
  final List<Map<String, Object?>> messages = <Map<String, Object?>>[];
  final List<String> receivedPaths = <String>[];
  String Function(String prompt)? onMessage;

  Uri get baseUri => Uri.parse('http://127.0.0.1:${_server!.port}');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handle);
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(HttpRequest req) async {
    receivedPaths.add('${req.method} ${req.uri.path}');
    if (req.method == 'GET' && req.uri.path == '/api/sessions') {
      _json(req.response, HttpStatus.ok, <String, Object?>{
        'sessions': <Map<String, Object?>>[
          <String, Object?>{
            'id': sessionId,
            'title': 'Lease Review',
            'messageCount': messages.length,
          },
        ],
      });
      return;
    }
    if (req.method == 'GET' &&
        req.uri.path == '/api/sessions/$sessionId/messages') {
      _json(req.response, HttpStatus.ok, <String, Object?>{
        'sessionId': sessionId,
        'messages': messages,
      });
      return;
    }
    if (req.method == 'POST' && req.uri.path == '/api/pistisai/messages') {
      final raw = await utf8.decoder.bind(req).join();
      final body = jsonDecode(raw) as Map<String, Object?>;
      final prompt = (body['content'] ?? '') as String;
      final targetSession = (body['sessionId'] ?? sessionId) as String;
      if (targetSession != sessionId) {
        _json(req.response, HttpStatus.notFound, <String, Object?>{
          'error': 'Unknown session',
        });
        return;
      }
      final userTurn = <String, Object?>{
        'role': 'user',
        'client': body['client'] ?? 'unknown',
        'content': prompt,
      };
      messages.add(userTurn);
      final replyText = onMessage?.call(prompt) ?? 'Noted.';
      final assistantTurn = <String, Object?>{
        'role': 'assistant',
        'content': replyText,
      };
      messages.add(assistantTurn);
      _json(req.response, HttpStatus.ok, <String, Object?>{
        'sessionId': sessionId,
        'message': assistantTurn,
      });
      return;
    }
    _json(req.response, HttpStatus.notFound, <String, Object?>{
      'error': 'Not found: ${req.method} ${req.uri.path}',
    });
  }

  void _json(HttpResponse res, int status, Map<String, Object?> body) {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    res.close();
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  const authSecret = 'j7-acceptance-hub-secret';
  const sessionId = 'sess-j7-shared-1';
  Map<String, String> authHeaders() => <String, String>{
        'Authorization': 'Bearer $authSecret',
        'Content-Type': 'application/json',
      };

  late Directory tmp;
  late Directory docs;
  late File pdfFile;
  late Uint8List originalPdfBytes;
  late LocalBrain brain;
  late KnowledgeBaseService knowledge;
  late _FakeHermesGateway hermes;
  late RouterServer hub;
  late Uri hubUrl;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('j7_acceptance_');
    docs = await Directory('${tmp.path}/docs').create();
    pdfFile = File('${docs.path}/commercial-lease.pdf');
    originalPdfBytes = buildMinimalPdf(<String?>[
      'Cover sheet. Detailed pricing appears later.',
      'Annual renewal fee is 1850 dollars due on May 1.',
    ]);
    await pdfFile.writeAsBytes(originalPdfBytes, flush: true);

    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    knowledge = KnowledgeBaseService(brain: brain);
    expect(await knowledge.addFolder(docs.path), KnowledgeAddResult.added);
    final report = await knowledge.indexAll();
    expect(report.indexed, 1);

    hermes = _FakeHermesGateway(sessionId: sessionId);
    hermes.messages.add(<String, Object?>{
      'role': 'user',
      'client': 'desktop',
      'content': 'Opened the commercial lease review.',
    });
    await hermes.start();

    final port = await _availableLoopbackPort();
    hub = RouterServer(
      port: port,
      rateLimitManager: RateLimitManager(brain),
      providers: const {},
      authSecret: authSecret,
      hermesBaseUrl: hermes.baseUri.toString(),
    );
    await hub.start();
    hubUrl = Uri.parse('http://127.0.0.1:$port');
  });

  tearDown(() async {
    await hub.stop();
    await hermes.close();
    await brain.close();
    await tmp.delete(recursive: true);
  });

  test(
      'phone mirrors the desktop session through the hub and gets a reply '
      'citing file and PDF page without mutating documents', () async {
    // 1. Mobile discovery returns the primary desktop hub contract.
    final discovery = await http.get(hubUrl.resolve('/api/pistisai/hub'));
    expect(discovery.statusCode, HttpStatus.ok);
    final hubInfo = jsonDecode(discovery.body) as Map<String, Object?>;
    expect(hubInfo['role'], 'primary_hub');
    expect(hubInfo['clientsMustUseHub'], isTrue);
    expect(hubInfo['routerPort'], hubUrl.port);
    expect(hubInfo['chatBasePath'], '/');

    // 2. Phone lists desktop sessions and reads the exact desktop turn.
    final sessionsRes = await http.get(
      hubUrl.resolve('/api/sessions'),
      headers: authHeaders(),
    );
    expect(sessionsRes.statusCode, HttpStatus.ok);
    final sessions =
        (jsonDecode(sessionsRes.body) as Map<String, Object?>)['sessions']
            as List<Object?>;
    expect(sessions, hasLength(1));
    expect((sessions.first as Map<String, Object?>)['id'], sessionId);

    final initialRes = await http.get(
      hubUrl.resolve('/api/sessions/$sessionId/messages'),
      headers: authHeaders(),
    );
    expect(initialRes.statusCode, HttpStatus.ok);
    final initialMessages =
        (jsonDecode(initialRes.body) as Map<String, Object?>)['messages']
            as List<Object?>;
    expect(initialMessages, hasLength(1));
    expect(
      (initialMessages.first as Map<String, Object?>)['content'],
      'Opened the commercial lease review.',
    );

    // 3. Phone asks a follow-up grounded in the desktop's indexed PDF.
    const question = 'What is the annual renewal fee and when is it due?';
    final chatContext = KnowledgeChatContext(
      isEnabled: () async => true,
      cloudAllowed: () async => true,
      search: (query, limit) async =>
          (await knowledge.search(query, limit: limit)).results,
    );
    final turn = await chatContext.prepare(question);
    expect(turn.notice, isNull);
    expect(turn.sources, isNotEmpty);

    final feeSource = turn.sources.firstWhere(
      (s) => s.fileName == 'commercial-lease.pdf' && s.pageNumber == 2,
    );
    expect(turn.prompt, contains('[${feeSource.number}] commercial-lease.pdf, p. 2'));
    expect(turn.prompt, contains('1850 dollars'));

    // Deterministic stand-in reply citing the retrieved PDF page marker.
    hermes.onMessage = (_) =>
        'The annual renewal fee is 1850 dollars due on May 1 '
        '[${feeSource.number}].';

    final postRes = await http.post(
      hubUrl.resolve('/api/pistisai/messages'),
      headers: authHeaders(),
      body: jsonEncode(<String, Object?>{
        'sessionId': sessionId,
        'client': 'android',
        'content': turn.prompt,
      }),
    );
    expect(postRes.statusCode, HttpStatus.ok);
    final replyContent = ((jsonDecode(postRes.body)
        as Map<String, Object?>)['message'] as Map<String, Object?>)['content']
        as String;

    // 4. Desktop reads the same session and sees the phone turn + cited reply.
    final afterRes = await http.get(
      hubUrl.resolve('/api/sessions/$sessionId/messages'),
      headers: authHeaders(),
    );
    expect(afterRes.statusCode, HttpStatus.ok);
    final afterMessages =
        (jsonDecode(afterRes.body) as Map<String, Object?>)['messages']
            as List<Object?>;
    expect(afterMessages, hasLength(3));
    expect((afterMessages[1] as Map<String, Object?>)['client'], 'android');
    expect((afterMessages[2] as Map<String, Object?>)['content'], replyContent);

    // 5. Citation resolves to the real indexed PDF file and page 2.
    final cited = KnowledgeChatContext.citedNumbers(replyContent);
    expect(cited, <int>{feeSource.number});
    final resolved = turn.sources.firstWhere((s) => s.number == cited.single);
    expect(resolved.fileName, 'commercial-lease.pdf');
    expect(resolved.pageNumber, 2);
    expect(pdfFile.existsSync(), isTrue);

    // 6. Never in J7: document bytes on disk are untouched.
    expect(await pdfFile.readAsBytes(), equals(originalPdfBytes));
  });

  test('hub rejects unauthenticated session calls and isolates tailnet vs LAN',
      () async {
    final noAuth = await http.get(hubUrl.resolve('/api/sessions'));
    expect(noAuth.statusCode, HttpStatus.forbidden);

    final noAuthPost = await http.post(
      hubUrl.resolve('/api/pistisai/messages'),
      headers: const <String, String>{'Content-Type': 'application/json'},
      body: jsonEncode(<String, Object?>{
        'sessionId': sessionId,
        'client': 'android',
        'content': 'should be rejected',
      }),
    );
    expect(noAuthPost.statusCode, HttpStatus.forbidden);
    expect(hermes.receivedPaths, isEmpty);

    // Tailnet opt-in admits 100.64.0.0/10 with valid bearer token, rejects LAN.
    expect(
      RouterServer.accessDecision(
        path: '/api/sessions',
        fromLoopback: false,
        authorizationHeader: 'Bearer $authSecret',
        authSecret: authSecret,
        tailscaleAccessEnabled: true,
        remoteAddress: '100.94.112.10',
      ),
      isNull,
    );
    expect(
      RouterServer.accessDecision(
        path: '/api/sessions',
        fromLoopback: false,
        authorizationHeader: 'Bearer $authSecret',
        authSecret: authSecret,
        tailscaleAccessEnabled: true,
        remoteAddress: '192.168.1.42',
      ),
      HttpStatus.forbidden,
    );
  });
}
