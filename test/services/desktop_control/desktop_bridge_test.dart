import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pistisai/database/drift_local_brain.dart' as brain;
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/desktop_control/desktop_bridge.dart';
import 'package:pistisai/services/desktop_control/desktop_bridge_token_store.dart';
import 'package:pistisai/services/desktop_control/desktop_control_consent_store.dart';
import 'package:pistisai/services/desktop_control/desktop_control_models.dart';
import 'package:pistisai/services/desktop_control/desktop_control_service.dart';
import 'package:pistisai/services/rate_limit_manager.dart';
import 'package:pistisai/services/router_server.dart';
import 'package:shelf/shelf.dart' as shelf;

import 'fake_desktop_backend.dart';

/// A token store held in memory.
class _MemoryTokens implements DesktopBridgeTokenStore {
  _MemoryTokens(this._pluginName, this._pluginToken);

  final String _pluginName;
  final String _pluginToken;
  String? url;
  final Map<String, DesktopBridgeClient> _clients =
      <String, DesktopBridgeClient>{};

  @override
  bool get available => true;

  @override
  Future<DesktopBridgeClient?> lookupClient(String presentedToken) async {
    for (final c in _clients.values) {
      if (c.token == presentedToken) return c;
    }
    return null;
  }

  /// The plugin's token, for callers that need the "what's at the top
  /// level of the file" answer (today's [provision] does).
  Future<String?> readPluginToken() async {
    for (final c in _clients.values) {
      if (c.name == _pluginName) return c.token;
    }
    return null;
  }

  @override
  Future<String?> provision({required String url}) async {
    this.url = url;
    for (final c in _clients.values) {
      if (c.name == _pluginName) return c.token;
    }
    final t = _pluginToken;
    _clients[t] = DesktopBridgeClient(token: t, name: _pluginName);
    return t;
  }

  @override
  Future<void> rotate({required String url}) async {
    this.url = url;
    _clients.clear();
    final t = FileDesktopBridgeTokenStore.generateToken();
    _clients[t] = DesktopBridgeClient(token: t, name: _pluginName);
  }

  @override
  Future<DesktopBridgeClient> registerClient({
    required String name,
    required String url,
  }) async {
    this.url = url;
    final t = FileDesktopBridgeTokenStore.generateToken();
    final client = DesktopBridgeClient(token: t, name: name);
    _clients[t] = client;
    return client;
  }

  @override
  Future<void> revokeClient({required String token, required String url}) async {
    this.url = url;
    _clients.remove(token);
  }

  /// Test-only: drop every registered client so a call without a token is
  /// refused by [lookupClient]. The next [provision] re-creates the plugin.
  void clear() {
    _clients.clear();
    url = null;
  }

  /// Test-only: the current plugin token, or null when none is registered.
  String? get pluginToken {
    for (final c in _clients.values) {
      if (c.name == _pluginName) return c.token;
    }
    return null;
  }
}

class _Rate implements RateLimitManager {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('not used by the bridge tests');
}

class _ConnectionInfo implements HttpConnectionInfo {
  _ConnectionInfo(this.remoteAddress);
  @override
  final InternetAddress remoteAddress;
  @override
  int get remotePort => 40000;
  @override
  int get localPort => 1337;
}

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  const token = 'bridge-token-0123456789-0123456789-abcdef';

  late Directory dir;
  late brain.LocalBrain db;
  late AgentActionAuditService audit;
  late FakeDesktopBackend backend;
  late ApprovalGateService gate;
  late DesktopControlService service;
  late _MemoryTokens tokens;
  late DesktopBridge bridge;
  RouterServer? server;
  late Uri base;

  Future<void> start({String? hubSecret, Duration? actTimeout}) async {
    bridge = DesktopBridge(
      service: () => service,
      tokens: tokens,
      actTimeout: actTimeout ?? const Duration(seconds: 20),
    );
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    server = RouterServer(
      port: port,
      rateLimitManager: _Rate(),
      providers: const {},
      authSecret: hubSecret,
      desktopBridge: bridge,
    );
    await server!.start();
    base = Uri.parse('http://127.0.0.1:$port');
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('desktop_bridge_test');
    db = brain.LocalBrain.withExecutor(NativeDatabase.memory());
    audit = AgentActionAuditService(database: db);
    backend = FakeDesktopBackend();
    gate = ApprovalGateService(approvalTimeout: const Duration(seconds: 30));
    service = DesktopControlService(
      backend: backend,
      consentStore: FileDesktopControlConsentStore(
        supportDir: () async => dir.path,
      ),
      audit: audit,
      approvalGate: gate,
    );
    tokens = _MemoryTokens(
      FileDesktopBridgeTokenStore.pluginClientName,
      token,
    );
  });

  tearDown(() async {
    await server?.stop();
    server = null;
    service.dispose();
    gate.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  Map<String, String> auth([String t = token]) => <String, String>{
    'Authorization': 'Bearer $t',
    'Content-Type': 'application/json',
  };

  Future<http.Response> post(
    String path,
    Object? body, {
    Map<String, String>? headers,
  }) => http.post(
    base.replace(path: path),
    headers: headers ?? auth(),
    body: body is String ? body : jsonEncode(body),
  );

  Map<String, dynamic> json(http.Response r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  Future<List<brain.AgentActionAuditEntry>> rows() async =>
      (await audit.list()).reversed.toList();

  Map<String, dynamic> detailsOf(brain.AgentActionAuditEntry row) =>
      jsonDecode(row.detailsJson!) as Map<String, dynamic>;

  Future<CriticalAction> nextCard() async {
    for (var i = 0; i < 400; i++) {
      if (gate.pendingRequests.isNotEmpty) return gate.pendingRequests.first;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    fail('no approval card appeared');
  }

  Future<void> grantRead() async {
    await service.setConsent(DesktopConsentKey.screenRead, true);
    await service.setConsent(DesktopConsentKey.uiTreeRead, true);
    await service.setConsent(DesktopConsentKey.harnessShare, true);
  }

  Future<void> grantInput() async {
    await grantRead();
    await service.setConsent(DesktopConsentKey.inputControl, true);
  }

  Future<int> auditCount(String action) async =>
      (await rows()).where((r) => r.action == action).length;

  group('bridge token', () {
    for (final routeCase in <(String, String)>[
      ('GET', DesktopBridge.capabilitiesPath),
      ('POST', DesktopBridge.readPath),
      ('POST', DesktopBridge.actPath),
    ]) {
      test('${routeCase.$1} ${routeCase.$2}: no token gives 403 and an audit '
          'row, with no other effect', () async {
        await start();
        await grantInput();
        final before = (await rows()).length;
        final uri = base.replace(path: routeCase.$2);
        final http.Response r = routeCase.$1 == 'GET'
            ? await http.get(uri)
            : await http.post(
                uri,
                headers: const {'Content-Type': 'application/json'},
                body: jsonEncode({'kind': 'windows'}),
              );
        expect(r.statusCode, 403);
        final after = await rows();
        expect(after.length, before + 1);
        expect(after.last.action, 'desktop.blocked');
        expect(detailsOf(after.last)['reason'], 'bad_token');
        expect(backend.totalCalls, 0);
        expect(gate.pendingRequests, isEmpty);
        expect(gate.auditTrail, isEmpty);
      });
    }

    test('a wrong token gives 403 and an audit row', () async {
      await start();
      final r = await post(DesktopBridge.readPath, {
        'kind': 'windows',
      }, headers: auth('not-the-token'));
      expect(r.statusCode, 403);
      expect(r.body, isNot(contains(token)));
      final all = await rows();
      expect(all, hasLength(1));
      expect(all.single.action, 'desktop.blocked');
      expect(all.single.outcome, AgentAuditOutcome.blocked);
      expect(detailsOf(all.single)['reason'], 'bad_token');
      expect(backend.totalCalls, 0);
    });

    test('a token that is only a prefix of the real one is rejected', () async {
      await start();
      final r = await post(DesktopBridge.readPath, {
        'kind': 'windows',
      }, headers: auth(token.substring(0, token.length - 1)));
      expect(r.statusCode, 403);
    });

    test('a non-Bearer scheme is rejected', () async {
      await start();
      final r = await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: {
          'Authorization': 'Basic $token',
          'Content-Type': 'application/json',
        },
      );
      expect(r.statusCode, 403);
    });

    test('with no stored token every call is refused', () async {
      tokens.clear();
      await start();
      final r = await post(DesktopBridge.readPath, {
        'kind': 'windows',
      }, headers: auth(''));
      expect(r.statusCode, 403);
      final r2 = await post(DesktopBridge.readPath, {
        'kind': 'windows',
      }, headers: auth('anything'));
      expect(r2.statusCode, 403);
      expect(backend.totalCalls, 0);
    });

    test('the hub token is not the bridge token', () async {
      await start(hubSecret: 'hub-secret');
      final r = await post(DesktopBridge.readPath, {
        'kind': 'windows',
      }, headers: auth('hub-secret'));
      expect(r.statusCode, 403);
      expect((await rows()).single.action, 'desktop.blocked');
    });

    test('the bridge token is required even in loopback-only mode, and '
        'works when the hub has its own secret', () async {
      await start(hubSecret: 'hub-secret');
      final r = await http.get(
        base.replace(path: DesktopBridge.capabilitiesPath),
        headers: auth(),
      );
      expect(r.statusCode, 200);
    });

    test('rotation invalidates the old token at once', () async {
      await start();
      final ok = await http.get(
        base.replace(path: DesktopBridge.capabilitiesPath),
        headers: auth(),
      );
      expect(ok.statusCode, 200);
      await bridge.rotateToken(base.toString());
      final stale = await http.get(
        base.replace(path: DesktopBridge.capabilitiesPath),
        headers: auth(),
      );
      expect(stale.statusCode, 403);
      final fresh = await http.get(
        base.replace(path: DesktopBridge.capabilitiesPath),
        headers: auth(tokens.pluginToken!),
      );
      expect(fresh.statusCode, 200);
    });

    test('the router start provisions the token store with its URL', () async {
      tokens.clear();
      await start();
      expect(tokens.url, base.toString());
      expect(tokens.pluginToken, isNotNull);
    });

    test('constantTimeEquals', () {
      expect(DesktopBridge.constantTimeEquals('abc', 'abc'), isTrue);
      expect(DesktopBridge.constantTimeEquals('abc', 'abd'), isFalse);
      expect(DesktopBridge.constantTimeEquals('abc', 'abcd'), isFalse);
      expect(DesktopBridge.constantTimeEquals('', 'a'), isFalse);
    });
  });

  group('loopback only', () {
    test('the router refuses a non-loopback caller, even with remote '
        'access and the hub token', () {
      for (final path in <String>[
        DesktopBridge.capabilitiesPath,
        DesktopBridge.readPath,
        DesktopBridge.actPath,
      ]) {
        expect(
          RouterServer.accessDecision(
            path: path,
            fromLoopback: false,
            authorizationHeader: 'Bearer $token',
            authSecret: token,
            host: '127.0.0.1:1337',
            method: 'POST',
            contentType: 'application/json',
            allowRemoteAccess: true,
          ),
          HttpStatus.forbidden,
        );
      }
    });

    test('the router refuses a non-loopback Host even with remote access', () {
      expect(
        RouterServer.accessDecision(
          path: DesktopBridge.readPath,
          fromLoopback: true,
          authorizationHeader: null,
          authSecret: 'hub',
          host: 'pc.example.com',
          method: 'POST',
          contentType: 'application/json',
          allowRemoteAccess: true,
        ),
        HttpStatus.forbidden,
      );
    });

    test('a loopback caller passes the router; the handler checks the '
        'bridge token', () {
      expect(
        RouterServer.accessDecision(
          path: DesktopBridge.readPath,
          fromLoopback: true,
          authorizationHeader: null,
          authSecret: 'hub',
          host: '127.0.0.1:1337',
          method: 'POST',
          contentType: 'application/json',
        ),
        isNull,
      );
    });

    test('a non-JSON POST is refused with 415', () async {
      await start();
      final r = await http.post(
        base.replace(path: DesktopBridge.readPath),
        headers: {'Authorization': 'Bearer $token'},
        body: '{"kind":"windows"}',
      );
      expect(r.statusCode, 415);
      expect(backend.totalCalls, 0);
    });

    test('a browser origin from another site is refused', () async {
      await start();
      final r = await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: {...auth(), 'Origin': 'https://evil.example.com'},
      );
      expect(r.statusCode, 403);
    });

    test('the handler itself refuses a caller it cannot show to be on '
        'loopback, and writes no audit row', () async {
      await start();
      await grantRead();
      final before = (await rows()).length;
      final noInfo = shelf.Request(
        'POST',
        Uri.parse('http://127.0.0.1/${DesktopBridge.readPath}'),
        headers: auth(),
        body: '{"kind":"windows"}',
      );
      expect((await bridge.handleRead(noInfo)).statusCode, 403);
      final remote = shelf.Request(
        'POST',
        Uri.parse('http://127.0.0.1/${DesktopBridge.readPath}'),
        headers: auth(),
        body: '{"kind":"windows"}',
        context: {
          'shelf.io.connection_info': _ConnectionInfo(
            InternetAddress('192.0.2.7'),
          ),
        },
      );
      expect((await bridge.handleRead(remote)).statusCode, 403);
      expect((await rows()).length, before);
      expect(backend.totalCalls, 0);
    });

    test('the handler accepts a loopback caller with the token', () async {
      await start();
      await grantRead();
      final local = shelf.Request(
        'POST',
        Uri.parse('http://127.0.0.1/${DesktopBridge.readPath}'),
        headers: auth(),
        body: '{"kind":"windows"}',
        context: {
          'shelf.io.connection_info': _ConnectionInfo(
            InternetAddress.loopbackIPv4,
          ),
        },
      );
      expect((await bridge.handleRead(local)).statusCode, 200);
    });
  });

  group('capabilities', () {
    test('reports the backend probe and the consent in effect', () async {
      await start();
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final r = await http.get(
        base.replace(path: DesktopBridge.capabilitiesPath),
        headers: auth(),
      );
      expect(r.statusCode, 200);
      final body = json(r);
      expect((body['capabilities'] as Map)['screen_read'], 'available');
      final consent = body['consent'] as Map;
      expect(consent['screen_read'], true);
      expect(consent['input_control'], false);
      expect(consent['harness_share'], false);
    });
  });

  group('read', () {
    test('consent off: refused, audited, and the backend untouched', () async {
      await start();
      final r = await post(DesktopBridge.readPath, {'kind': 'screen'});
      expect(r.statusCode, 200);
      final body = json(r);
      expect(body['ok'], false);
      expect(body['status'], 'consent_required');
      expect(body['reason'], 'consent_required');
      expect(body.containsKey('frame'), isFalse);
      expect(backend.totalCalls, 0);
      final all = await rows();
      expect(all.single.action, 'desktop.blocked');
      expect(all.single.agentId, 'hermes');
      expect(detailsOf(all.single)['reason'], 'consent_required');
      expect(detailsOf(all.single)['requester'], 'hermes');
    });

    test('harness_share off: refused even with read consent', () async {
      await start();
      await service.setConsent(DesktopConsentKey.screenRead, true);
      final r = await post(DesktopBridge.readPath, {'kind': 'screen'});
      expect(json(r)['reason'], 'harness_share_required');
      expect(backend.captureCalls, 0);
    });

    test('with consent a screen read passes and is audited', () async {
      await start();
      await grantRead();
      final r = await post(DesktopBridge.readPath, {'kind': 'screen'});
      expect(r.statusCode, 200);
      final body = json(r);
      expect(body['ok'], true);
      final frame = body['frame'] as Map;
      expect(frame['width'], 1);
      expect(frame['format'], 'rgba8888');
      expect(base64.decode(frame['data_base64'] as String), <int>[
        0,
        0,
        0,
        255,
      ]);
      expect(backend.captureCalls, 1);
      final read = (await rows()).where((x) => x.action == 'desktop.read');
      expect(read, hasLength(1));
      expect(read.single.agentId, 'hermes');
      // Nothing from the frame or window text reaches the audit log.
      for (final row in await rows()) {
        expect(row.detailsJson ?? '', isNot(contains('SECRET')));
      }
    });

    test('window list and ui tree pass with consent', () async {
      await start();
      await grantRead();
      final windows = json(
        await post(DesktopBridge.readPath, {'kind': 'windows'}),
      );
      expect(windows['ok'], true);
      expect((windows['windows'] as List).single['id'], 'w1');
      final tree = json(
        await post(DesktopBridge.readPath, {
          'kind': 'ui_tree',
          'window': {'id': 'w1'},
        }),
      );
      expect(tree['ok'], true);
      expect((tree['tree'] as Map)['role'], 'window');
    });

    test('the requester name comes from the registered client, not the '
        'caller-chosen header (#1534)', () async {
      await start();
      await grantRead();
      // Both calls use the same (plugin) token. The header differs: a
      // a forged-looking value and a value that would have been accepted
      // before the fix. Neither changes the audit row.
      await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: {...auth(), DesktopBridge.harnessHeader: 'My Agent!'},
      );
      await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: {...auth(), DesktopBridge.harnessHeader: 'openclaw'},
      );
      final reads = (await rows()).where((r) => r.action == 'desktop.read');
      expect(reads.map((r) => r.agentId), <String?>['hermes', 'hermes']);
    });

    test('two clients with different tokens produce different, stable '
        'requester names regardless of header (#1534)', () async {
      // Pre-register two clients before the bridge starts: the default
      // plugin and an additional client named `openclaw`.
      await start();
      await grantRead();
      final openclaw = await tokens.registerClient(
        name: 'openclaw',
        url: base.toString(),
      );
      // Both calls forge a header that would have set the requester name
      // under the old behaviour. The audit row must reflect the token's
      // client, not the header.
      await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: {
          ...auth(),
          DesktopBridge.harnessHeader: 'pretending-to-be-the-other',
        },
      );
      await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: {
          ...auth(openclaw.token),
          DesktopBridge.harnessHeader: 'also-pretending',
        },
      );
      final reads = (await rows()).where((r) => r.action == 'desktop.read');
      expect(reads.map((r) => r.agentId), <String?>['hermes', 'openclaw']);
    });

    test('revoking a client stops its token from being honoured', () async {
      await start();
      await grantRead();
      final rogue = await tokens.registerClient(
        name: 'rogue',
        url: base.toString(),
      );
      final before = (await rows()).length;
      final ok = await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: auth(rogue.token),
      );
      expect(ok.statusCode, 200);
      await tokens.revokeClient(token: rogue.token, url: base.toString());
      final refused = await post(
        DesktopBridge.readPath,
        {'kind': 'windows'},
        headers: auth(rogue.token),
      );
      expect(refused.statusCode, 403);
      // The successful call wrote one audit row, the refused one another.
      expect((await rows()).length, before + 2);
    });
  });

  group('act', () {
    final typeBody = <String, dynamic>{
      'kind': 'type_text',
      'target_app': 'editor',
      'target_role': 'text',
      'target_name': 'body',
      'text': 'hello from the harness',
    };

    test('consent off: refused as read-only and audited, no card', () async {
      await start();
      final r = await post(DesktopBridge.actPath, typeBody);
      expect(r.statusCode, 200);
      final body = json(r);
      expect(body['ok'], false);
      expect(body['landing'], 'refused');
      expect(body['reason'], 'read_only');
      expect(gate.pendingRequests, isEmpty);
      expect(backend.totalCalls, 0);
      final all = await rows();
      expect(all.single.action, 'desktop.blocked');
      expect(detailsOf(all.single)['requester'], 'hermes');
    });

    test('approve: a card names the harness, then the act runs once', () async {
      await start();
      await grantInput();
      final pending = post(DesktopBridge.actPath, typeBody);
      final card = await nextCard();
      expect(card.category, CriticalActionCategory.desktopInput);
      expect(card.details[DesktopInputApprovalKeys.requester], 'hermes');
      expect(
        card.details[DesktopInputApprovalKeys.text],
        'hello from the harness',
      );
      // Nothing ran while the person has not answered.
      expect(backend.actCalls, 0);
      gate.resolve(card.id, ApprovalVerdict.approved);
      final r = await pending;
      expect(r.statusCode, 200);
      final body = json(r);
      expect(body['ok'], true);
      expect(body['landing'], 'verified');
      expect(body['approval_id'], card.id);
      expect(backend.actCalls, 1);
      expect(backend.acted.single.kind, DesktopActKind.typeText);
      expect(backend.acted.single.text, 'hello from the harness');
      final actions = (await rows()).map((x) => x.action).toList();
      expect(
        actions,
        containsAllInOrder(<String>[
          'desktop.act.requested',
          'desktop.act.approved',
          'desktop.act',
        ]),
      );
      final approved = (await rows()).firstWhere(
        (x) => x.action == 'desktop.act.approved',
      );
      expect(approved.agentId, 'hermes');
      expect(approved.authorizedBy, 'user');
      // The typed text never reaches the audit log.
      for (final row in await rows()) {
        expect(row.detailsJson ?? '', isNot(contains('hello from')));
      }
    });

    test('a person who denies: refused, the backend never acts', () async {
      await start();
      await grantInput();
      final pending = post(DesktopBridge.actPath, typeBody);
      final card = await nextCard();
      gate.resolve(card.id, ApprovalVerdict.denied);
      final body = json(await pending);
      expect(body['ok'], false);
      expect(body['landing'], 'refused');
      expect(body['reason'], 'approval_denied');
      expect(backend.actCalls, 0);
      expect(await auditCount('desktop.act.denied'), 1);
      expect(await auditCount('desktop.act'), 0);
    });

    test('each act needs its own approval', () async {
      await start();
      await grantInput();
      for (var i = 0; i < 2; i++) {
        final pending = post(DesktopBridge.actPath, typeBody);
        final card = await nextCard();
        gate.resolve(card.id, ApprovalVerdict.approved);
        expect(json(await pending)['ok'], true);
      }
      expect(backend.actCalls, 2);
      expect(await auditCount('desktop.act.requested'), 2);
    });

    test('the route gives up after its own timeout, and the act has not '
        'run', () async {
      await start(actTimeout: const Duration(milliseconds: 150));
      await grantInput();
      final r = await post(DesktopBridge.actPath, typeBody);
      expect(r.statusCode, 504);
      expect(json(r)['error'], 'timeout');
      expect(backend.actCalls, 0);
    });

    test('every kind of act parses to the typed model', () async {
      await start();
      await grantInput();
      final bodies = <Map<String, dynamic>>[
        {'kind': 'click', 'target_app': 'editor', 'target_role': 'button'},
        {'kind': 'key_chord', 'keys': 'ctrl+s'},
        {'kind': 'scroll', 'target_app': 'editor'},
      ];
      for (final body in bodies) {
        final pending = post(DesktopBridge.actPath, body);
        final card = await nextCard();
        gate.resolve(card.id, ApprovalVerdict.approved);
        expect(json(await pending)['ok'], true);
      }
      expect(backend.acted.map((a) => a.kind), <DesktopActKind>[
        DesktopActKind.click,
        DesktopActKind.keyChord,
        DesktopActKind.scroll,
      ]);
      expect(backend.acted[1].keys, 'ctrl+s');
    });
  });

  group('malformed requests are 400 with no effect', () {
    Future<void> expectBad(String path, Object body) async {
      final before = (await rows()).length;
      final r = await post(path, body);
      expect(r.statusCode, 400, reason: 'body: $body');
      expect(json(r)['error'], 'bad_request');
      expect(backend.totalCalls, 0, reason: 'body: $body');
      expect(gate.pendingRequests, isEmpty);
      expect((await rows()).length, before, reason: 'body: $body');
    }

    test('act bodies', () async {
      await start();
      await grantInput();
      const act = DesktopBridge.actPath;
      await expectBad(act, '{not json');
      await expectBad(act, '[]');
      await expectBad(act, '"click(10,20)"');
      await expectBad(act, <String, dynamic>{});
      // A free-form string is never parsed.
      await expectBad(act, {'action': 'click(10,20)'});
      await expectBad(act, {'kind': 'click(10,20)'});
      await expectBad(act, {'kind': 'drag'});
      await expectBad(act, {'kind': 'click', 'x': 10, 'y': 20});
      await expectBad(act, {'kind': 'click', 'target_app': 7});
      await expectBad(act, {'kind': 'click', 'target_app': null});
      await expectBad(act, {'kind': 'type_text'});
      await expectBad(act, {'kind': 'type_text', 'text': ''});
      await expectBad(act, {'kind': 'type_text', 'text': 5});
      await expectBad(act, {'kind': 'key_chord'});
      await expectBad(act, {'kind': 'click', 'text': 'x'});
      await expectBad(act, {'kind': 'type_text', 'text': 'x', 'keys': 'a'});
      await expectBad(act, {'kind': 'type_text', 'text': 'x' * 10001});
      await expectBad(act, {'kind': 'click', 'target_name': 'n' * 257});
    });

    test('read bodies', () async {
      await start();
      await grantRead();
      const read = DesktopBridge.readPath;
      await expectBad(read, '{not json');
      await expectBad(read, <String, dynamic>{});
      await expectBad(read, {'kind': 'clipboard'});
      await expectBad(read, {'kind': 'ui_tree'});
      await expectBad(read, {
        'kind': 'ui_tree',
        'window': {'title': 'no id'},
      });
      await expectBad(read, {
        'kind': 'ui_tree',
        'window': {'id': 'w1', 'pid': 4},
      });
      await expectBad(read, {'kind': 'ui_tree', 'window': 'w1'});
      await expectBad(read, {
        'kind': 'windows',
        'window': {'id': 'w1'},
      });
      await expectBad(read, {
        'kind': 'screen',
        'region': [0, 0, 5, 5],
      });
    });

    test('an oversized body', () async {
      await start();
      await grantInput();
      final r = await post(DesktopBridge.actPath, 'x' * (70 * 1024));
      expect(r.statusCode, 400);
      expect(backend.totalCalls, 0);
    });
  });

  group('bridge token file', () {
    late Directory home;
    late FileDesktopBridgeTokenStore store;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('desktop_bridge_home');
      store = FileDesktopBridgeTokenStore(readHome: () => home.path);
    });

    tearDown(() async => home.delete(recursive: true));

    File stateFile() => File(
      '${home.path}${Platform.pathSeparator}pistisai'
      '${Platform.pathSeparator}desktop-bridge.json',
    );

    /// The plugin's current token as stored on disk, or null when there is
    /// no plugin client. Reads the JSON state directly so the test does not
    /// depend on store internals beyond the file format.
    String? pluginTokenOnDisk() {
      final file = stateFile();
      if (!file.existsSync()) return null;
      final data = jsonDecode(file.readAsStringSync());
      if (data is! Map<String, dynamic>) return null;
      final top = data['token'];
      if (top is String && top.length >= 32) return top;
      return null;
    }

    test('provision writes the plugin token, the clients list, the URL, '
        'owner-only', () async {
      expect(pluginTokenOnDisk(), isNull);
      final issued = await store.provision(url: 'http://127.0.0.1:1337');
      expect(issued, isNotNull);
      expect(issued!.length, greaterThanOrEqualTo(32));
      expect(await store.lookupClient(issued), isNotNull);
      expect(
        (await store.lookupClient(issued))!.name,
        FileDesktopBridgeTokenStore.pluginClientName,
      );
      final state =
          jsonDecode(await stateFile().readAsString()) as Map<String, dynamic>;
      expect(state['version'], 2);
      expect(state['url'], 'http://127.0.0.1:1337');
      expect(state['token'], issued);
      final clients = state['clients'] as List;
      expect(clients, hasLength(1));
      expect((clients.single as Map)['name'],
          FileDesktopBridgeTokenStore.pluginClientName);
      expect((clients.single as Map)['token'], issued);
      if (!Platform.isWindows) {
        final mode = stateFile().statSync().mode & 0x1FF;
        expect(mode.toRadixString(8), '600');
      }
      // No temp file is left behind.
      expect(
        stateFile().parent.listSync().map((e) => e.path.split('/').last),
        <String>['desktop-bridge.json'],
      );
    });

    test('provision keeps the plugin token and follows a changed URL', () async {
      await store.provision(url: 'http://127.0.0.1:1337');
      final first = pluginTokenOnDisk();
      await store.provision(url: 'http://127.0.0.1:1337');
      expect(pluginTokenOnDisk(), first);
      await store.provision(url: 'http://127.0.0.1:1400');
      expect(pluginTokenOnDisk(), first);
      final state =
          jsonDecode(await stateFile().readAsString()) as Map<String, dynamic>;
      expect(state['url'], 'http://127.0.0.1:1400');
    });

    test('registering a second client adds it to the list and its token '
        'is honoured on lookup', () async {
      await store.provision(url: 'http://127.0.0.1:1337');
      final c = await store.registerClient(
        name: 'openclaw',
        url: 'http://127.0.0.1:1337',
      );
      expect(c.name, 'openclaw');
      final looked = await store.lookupClient(c.token);
      expect(looked?.name, 'openclaw');
      final state =
          jsonDecode(await stateFile().readAsString()) as Map<String, dynamic>;
      final clients = state['clients'] as List;
      expect(clients, hasLength(2));
      final names = <String>[
        for (final entry in clients.cast<Map<String, dynamic>>())
          entry['name'] as String,
      ];
      expect(
        names,
        containsAll(<String>[
          FileDesktopBridgeTokenStore.pluginClientName,
          'openclaw',
        ]),
      );
    });

    test('registering a name that does not match the pattern is rejected',
        () async {
      await store.provision(url: 'http://127.0.0.1:1337');
      await expectLater(
        store.registerClient(name: 'Bad Name!', url: 'http://127.0.0.1:1337'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('revoking a client removes it; the plugin stays', () async {
      await store.provision(url: 'http://127.0.0.1:1337');
      final c = await store.registerClient(
        name: 'openclaw',
        url: 'http://127.0.0.1:1337',
      );
      await store.revokeClient(token: c.token, url: 'http://127.0.0.1:1337');
      expect(await store.lookupClient(c.token), isNull);
      // The plugin's token still works.
      final plugin = pluginTokenOnDisk();
      expect(plugin, isNotNull);
      expect(
        (await store.lookupClient(plugin!))?.name,
        FileDesktopBridgeTokenStore.pluginClientName,
      );
    });

    test('rotate replaces every client with a fresh plugin registration',
        () async {
      await store.provision(url: 'http://127.0.0.1:1337');
      final c = await store.registerClient(
        name: 'openclaw',
        url: 'http://127.0.0.1:1337',
      );
      await store.rotate(url: 'http://127.0.0.1:1337');
      expect(await store.lookupClient(c.token), isNull);
      final fresh = pluginTokenOnDisk();
      expect(fresh, isNotNull);
      expect(
        (await store.lookupClient(fresh!))?.name,
        FileDesktopBridgeTokenStore.pluginClientName,
      );
      if (!Platform.isWindows) {
        expect(stateFile().statSync().mode & 0x1FF, 384);
      }
    });

    test('a version 1 file is read as a single plugin client; the next '
        'provision upgrades it to version 2', () async {
      await stateFile().parent.create(recursive: true);
      await stateFile().writeAsString(
        jsonEncode(<String, Object?>{
          'version': 1,
          'url': 'http://127.0.0.1:1337',
          'token': 'a' * 40,
        }),
      );
      final plugin = await store.lookupClient('a' * 40);
      expect(plugin, isNotNull);
      expect(plugin!.name, FileDesktopBridgeTokenStore.pluginClientName);
      await store.provision(url: 'http://127.0.0.1:1400');
      final state =
          jsonDecode(await stateFile().readAsString()) as Map<String, dynamic>;
      expect(state['version'], 2);
      expect(state['url'], 'http://127.0.0.1:1400');
    });

    test('a short or malformed stored token is never trusted', () async {
      await stateFile().parent.create(recursive: true);
      await stateFile().writeAsString(
        jsonEncode({'version': 1, 'url': 'x', 'token': 'short'}),
      );
      expect(await store.lookupClient('short'), isNull);
      await stateFile().writeAsString('not json');
      expect(await store.lookupClient('anything'), isNull);
      await stateFile().writeAsString(
        jsonEncode(<String, Object?>{
          'version': 3,
          'url': 'x',
          'token': 'a' * 40,
        }),
      );
      expect(await store.lookupClient('a' * 40), isNull);
      // Provision replaces what it cannot trust.
      await store.provision(url: 'http://127.0.0.1:1337');
      expect(pluginTokenOnDisk(), isNotNull);
    });

    test('a clients entry with a bad name or token is ignored, the others '
        'are kept', () async {
      await stateFile().parent.create(recursive: true);
      await stateFile().writeAsString(jsonEncode(<String, Object?>{
        'version': 2,
        'url': 'http://127.0.0.1:1337',
        'clients': <Map<String, Object?>>[
          <String, Object?>{'token': 'short', 'name': 'a'},
          <String, Object?>{'token': 'a' * 40, 'name': 'Bad Name!'},
          <String, Object?>{'token': 'b' * 40, 'name': 'good'},
        ],
      }));
      expect(await store.lookupClient('short'), isNull);
      expect(await store.lookupClient('a' * 40), isNull);
      final kept = await store.lookupClient('b' * 40);
      expect(kept, isNotNull);
      expect(kept!.name, 'good');
    });

    test('no Hermes home means no bridge', () async {
      final none = FileDesktopBridgeTokenStore(readHome: () => null);
      expect(none.available, isFalse);
      expect(await none.lookupClient(token), isNull);
      await expectLater(
        none.provision(url: 'http://127.0.0.1:1337'),
        throwsA(isA<FileSystemException>()),
      );
      // The bridge swallows the failure, and every call stays refused.
      final b = DesktopBridge(service: () => service, tokens: none);
      await b.onRouterStarted('http://127.0.0.1:1337');
      final r = await b.handleCapabilities(
        shelf.Request(
          'GET',
          Uri.parse('http://127.0.0.1/${DesktopBridge.capabilitiesPath}'),
          headers: {'Authorization': 'Bearer $token'},
          context: {
            'shelf.io.connection_info': _ConnectionInfo(
              InternetAddress.loopbackIPv4,
            ),
          },
        ),
      );
      expect(r.statusCode, 403);
    });

    test('generated tokens are distinct', () {
      final a = FileDesktopBridgeTokenStore.generateToken();
      final b = FileDesktopBridgeTokenStore.generateToken();
      expect(a, isNot(b));
      expect(a.length, greaterThanOrEqualTo(32));
    });
  });
}
