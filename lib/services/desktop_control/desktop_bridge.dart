import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import 'desktop_bridge_token_store.dart';
import 'desktop_control_models.dart';
import 'desktop_control_service.dart';

/// The harness bridge (#1289): loopback routes through which a harness (the
/// Pistisai Hermes plugin) reads and acts on the desktop.
///
/// Every call needs the dedicated bridge token, even in loopback-only mode,
/// because any local process can reach loopback. The token identifies a
/// registered client; the client's name is what the bridge puts in the
/// approval card and the audit row. The requester name is never taken from
/// the caller — a loopback process cannot present itself as another client
/// (#1534). The `x-desktop-harness` header is parsed but treated as a label
/// only; it does not influence identity.
///
/// A call runs the same [DesktopControlService] pipeline as the app does,
/// as `Requester.harness(name)`: consent, policy, the in-app approval card
/// and the audit log. The harness holds no OS permission and no act is
/// auto-approved.
///
/// Requests are typed JSON. Anything unknown or malformed is a 400; a
/// free-form string such as `click(10,20)` is never parsed.
class DesktopBridge {
  DesktopBridge({
    required this._service,
    required this._tokens,
    this.consent,
    this.actTimeout = const Duration(minutes: 6),
  });

  /// Consent source, answered by the app. Null means nothing is allowed.
  final Future<bool> Function(String key)? consent;

  /// Every bridge route lives under this prefix.
  static const String pathPrefix = '/api/pistisai/desktop/';
  static const String capabilitiesPath = '${pathPrefix}capabilities';
  static const String readPath = '${pathPrefix}read';
  static const String actPath = '${pathPrefix}act';

  /// Agent consent is answered here, not from a file the agent can write
  /// (audit pass 1, PAI-PLUGIN-CONSENT-STATE-AGENT-WRITABLE).
  static const String consentPathPrefix = '${pathPrefix}consent/';

  /// Header a harness may set for display. It is parsed for shape only and
  /// never used to identify the caller (#1534).
  static const String harnessHeader = 'x-desktop-harness';

  static const int _maxBodyBytes = 64 * 1024;
  static const int _maxTextChars = 10000;
  static const int _maxFieldChars = 256;
  static const int _maxTreeDepth = 64;

  final DesktopControlService Function() _service;
  final DesktopBridgeTokenStore _tokens;

  /// How long an act may wait for a person. Longer than the approval gate's
  /// own timeout (5 minutes), which denies first.
  final Duration actTimeout;

  /// Called once the router listens: stores the base URL and, if there is
  /// none, a fresh token for the plugin to read. Never throws.
  Future<void> onRouterStarted(String baseUrl) async {
    try {
      await _tokens.provision(url: baseUrl);
    } catch (_) {
      // No token file means no bridge: every call is refused.
    }
  }

  /// Replaces every registered client. The plugin's old token stops
  /// working at once.
  Future<void> rotateToken(String baseUrl) => _tokens.rotate(url: baseUrl);

  // ---- routes ----

  Future<Response> handleCapabilities(Request request) => _guarded(request, (
    by,
    _,
  ) async {
    final service = _service();
    final status = await service.capabilities();
    final consent = await service.consent();
    return _json(200, <String, dynamic>{
      'capabilities': <String, String>{
        for (final e in status.entries) e.key.wireName: _statusName(e.value),
      },
      'consent': <String, bool>{
        DesktopConsentKey.screenRead.wireName: consent.screenRead,
        DesktopConsentKey.uiTreeRead.wireName: consent.uiTreeRead,
        DesktopConsentKey.inputControl.wireName: consent.inputControl,
        DesktopConsentKey.harnessShare.wireName: consent.harnessShare,
      },
    });
  }, hasBody: false);

  Future<Response> handleConsent(Request request) => _guarded(request, (
    by,
    _,
  ) async {
    final key = request.url.pathSegments.isEmpty
        ? ''
        : request.url.pathSegments.last;
    final resolve = consent;
    if (resolve == null || key.isEmpty) {
      // No consent source means nothing is allowed.
      return _json(200, <String, dynamic>{'ok': true, 'key': key, 'allowed': false});
    }
    final allowed = await resolve(key);
    return _json(200, <String, dynamic>{
      'ok': true,
      'key': key,
      'allowed': allowed,
    });
  }, hasBody: false);

  Future<Response> handleRead(Request request) =>
      _guarded(request, (by, body) async {
        final parsed = _parseRead(body!);
        if (parsed == null) return _badRequest();
        final result = await _service().read(parsed, by: by);
        return _json(200, _readJson(result));
      });

  Future<Response> handleAct(Request request) =>
      _guarded(request, (by, body) async {
        final act = _parseAct(body!);
        if (act == null) return _badRequest();
        final ActResult result;
        try {
          result = await _service().act(act, by: by).timeout(actTimeout);
        } on TimeoutException {
          return _json(504, <String, dynamic>{'ok': false, 'error': 'timeout'});
        }
        return _json(200, <String, dynamic>{
          'ok': result.executed,
          'landing': result.landing.name,
          'reason': ?result.reason,
          'approval_id': ?result.approvalId,
        });
      });

  // ---- guard ----

  Future<Response> _guarded(
    Request request,
    Future<Response> Function(Requester by, Map<String, dynamic>? body) run, {
    bool hasBody = true,
  }) async {
    // The router already limits private paths to loopback callers; check
    // again here so the bridge is safe on its own.
    if (!isLoopbackRequest(request)) {
      return _json(403, <String, dynamic>{'error': 'loopback_only'});
    }
    final client = await _clientFor(request);
    if (client == null) {
      // The only effect of a bad token is the audit row.
      try {
        await _service().auditBridgeRejected();
      } catch (_) {
        // Still refused.
      }
      return _json(403, <String, dynamic>{'error': 'forbidden'});
    }
    final by = Requester.harness(client.name);
    Map<String, dynamic>? body;
    if (hasBody) {
      body = await _readJsonBody(request);
      if (body == null) return _badRequest();
    }
    try {
      return await run(by, body);
    } catch (_) {
      // No detail: it could name a window or a path.
      return _json(500, <String, dynamic>{'error': 'bridge_error'});
    }
  }

  /// Resolves the bearer token to a registered client. The requester's
  /// identity comes from the client record, never from the request itself.
  Future<DesktopBridgeClient?> _clientFor(Request request) async {
    final header = request.headers['authorization'];
    if (header == null || !header.startsWith('Bearer ')) return null;
    final presented = header.substring(7);
    if (presented.isEmpty) return null;
    DesktopBridgeClient? client;
    try {
      client = await _tokens.lookupClient(presented);
    } catch (_) {
      client = null;
    }
    return client;
  }

  /// Compares without stopping at the first differing byte.
  static bool constantTimeEquals(String a, String b) {
    final x = utf8.encode(a);
    final y = utf8.encode(b);
    var diff = x.length ^ y.length;
    final length = x.length > y.length ? x.length : y.length;
    for (var i = 0; i < length; i++) {
      final left = i < x.length ? x[i] : 0;
      final right = i < y.length ? y[i] : 0;
      diff |= left ^ right;
    }
    return diff == 0;
  }

  static bool isLoopbackRequest(Request request) {
    final info = request.context['shelf.io.connection_info'];
    return info is HttpConnectionInfo && info.remoteAddress.isLoopback;
  }

  /// Null when the body is too large, not JSON, or not a JSON object.
  Future<Map<String, dynamic>?> _readJsonBody(Request request) async {
    final declared = request.contentLength;
    if (declared != null && declared > _maxBodyBytes) return null;
    final bytes = <int>[];
    await for (final chunk in request.read()) {
      bytes.addAll(chunk);
      if (bytes.length > _maxBodyBytes) return null;
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  // ---- typed parsing (null means malformed) ----

  static bool _onlyKeys(Map<String, dynamic> map, Set<String> allowed) =>
      allowed.containsAll(map.keys);

  /// A string field: absent is fine (null result, ok true); a present value
  /// must be a string within [max] characters.
  static ({bool ok, String? value}) _str(
    Map<String, dynamic> map,
    String key,
    int max,
  ) {
    if (!map.containsKey(key)) return (ok: true, value: null);
    final v = map[key];
    if (v is! String || v.length > max) return (ok: false, value: null);
    return (ok: true, value: v);
  }

  static WindowRef? _parseWindow(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    if (!_onlyKeys(raw, const {'id', 'app_name', 'title'})) return null;
    final id = _str(raw, 'id', _maxFieldChars);
    final app = _str(raw, 'app_name', _maxFieldChars);
    final title = _str(raw, 'title', _maxFieldChars);
    if (!id.ok || !app.ok || !title.ok) return null;
    final value = id.value;
    if (value == null || value.isEmpty) return null;
    return WindowRef(id: value, appName: app.value, title: title.value);
  }

  static ReadRequest? _parseRead(Map<String, dynamic> body) {
    if (!_onlyKeys(body, const {'kind', 'window'})) return null;
    final kind = body['kind'];
    final hasWindow = body.containsKey('window');
    switch (kind) {
      case 'screen':
        if (!hasWindow) return const ReadRequest.screen();
        final window = _parseWindow(body['window']);
        if (window == null) return null;
        return ReadRequest.screen(CaptureTarget.window(window));
      case 'ui_tree':
        final window = hasWindow ? _parseWindow(body['window']) : null;
        return window == null ? null : ReadRequest.uiTree(window);
      case 'windows':
        return hasWindow ? null : const ReadRequest.windows();
      default:
        return null;
    }
  }

  static DesktopAct? _parseAct(Map<String, dynamic> body) {
    if (!_onlyKeys(body, const {
      'kind',
      'target_app',
      'target_role',
      'target_name',
      'text',
      'keys',
    })) {
      return null;
    }
    final DesktopActKind kind;
    switch (body['kind']) {
      case 'click':
        kind = DesktopActKind.click;
      case 'type_text':
        kind = DesktopActKind.typeText;
      case 'key_chord':
        kind = DesktopActKind.keyChord;
      case 'scroll':
        kind = DesktopActKind.scroll;
      default:
        return null;
    }
    final app = _str(body, 'target_app', _maxFieldChars);
    final role = _str(body, 'target_role', _maxFieldChars);
    final name = _str(body, 'target_name', _maxFieldChars);
    final text = _str(body, 'text', _maxTextChars);
    final keys = _str(body, 'keys', _maxFieldChars);
    if (!app.ok || !role.ok || !name.ok || !text.ok || !keys.ok) return null;
    // A field that does not belong to the kind is a malformed request.
    if (text.value != null && kind != DesktopActKind.typeText) return null;
    if (keys.value != null && kind != DesktopActKind.keyChord) return null;
    if (kind == DesktopActKind.typeText && (text.value ?? '').isEmpty) {
      return null;
    }
    if (kind == DesktopActKind.keyChord && (keys.value ?? '').isEmpty) {
      return null;
    }
    return DesktopAct(
      kind: kind,
      targetApp: app.value,
      targetRole: role.value,
      targetName: name.value,
      text: text.value,
      keys: keys.value,
    );
  }

  // ---- result JSON ----

  static String _statusName(CapabilityStatus s) {
    switch (s) {
      case CapabilityStatus.available:
        return 'available';
      case CapabilityStatus.needsOsPermission:
        return 'needs_os_permission';
      case CapabilityStatus.unsupported:
        return 'unsupported';
    }
  }

  static String _readStatusName(ReadStatus s) {
    switch (s) {
      case ReadStatus.ok:
        return 'ok';
      case ReadStatus.consentRequired:
        return 'consent_required';
      case ReadStatus.blocked:
        return 'blocked';
      case ReadStatus.unsupported:
        return 'unsupported';
      case ReadStatus.failed:
        return 'failed';
    }
  }

  static Map<String, dynamic> _readJson(ReadResult r) {
    final json = <String, dynamic>{
      'ok': r.isOk,
      'status': _readStatusName(r.status),
      'reason': ?r.reason,
    };
    final frame = r.frame;
    if (frame != null) {
      json['frame'] = <String, dynamic>{
        'width': frame.width,
        'height': frame.height,
        'format': 'rgba8888',
        'data_base64': base64.encode(frame.pixels),
      };
    }
    final tree = r.tree;
    if (tree != null) json['tree'] = _nodeJson(tree, 0);
    final windows = r.windows;
    if (windows != null) {
      json['windows'] = <Map<String, dynamic>>[
        for (final w in windows)
          <String, dynamic>{
            'id': w.id,
            'app_name': ?w.appName,
            'title': ?w.title,
          },
      ];
    }
    return json;
  }

  static Map<String, dynamic> _nodeJson(UiNode node, int depth) =>
      <String, dynamic>{
        'role': node.role,
        'name': ?node.name,
        if (depth < _maxTreeDepth && node.children.isNotEmpty)
          'children': <Map<String, dynamic>>[
            for (final c in node.children) _nodeJson(c, depth + 1),
          ],
      };

  static Response _json(int status, Map<String, dynamic> body) => Response(
    status,
    body: jsonEncode(body),
    headers: const {'Content-Type': 'application/json'},
  );

  static Response _badRequest() =>
      _json(400, <String, dynamic>{'error': 'bad_request'});
}
