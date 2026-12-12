import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import 'providers/base_provider.dart';
import 'rate_limit_manager.dart';
import 'model_tiers.dart';
import 'avatar/personality_engine.dart';
import 'avatar/evolution_tracker.dart';
import 'conscience_storage_service.dart';
import 'cloud_outbound_policy.dart';
import 'deployment_profile.dart';
import 'tailscale_address.dart';
import 'voice/cloud_tts_service.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/models/avatar/personality_models.dart';
import 'package:pistisai/services/agent_session/channel_store.dart';
import 'package:pistisai/services/agent_session/hub_channel_view.dart';
import 'package:pistisai/services/desktop_control/desktop_bridge.dart';
import 'package:http/http.dart' as http;

/// Async gate for optional outbound cloud features. Fail closed when null.
typedef CloudConsentChecker = Future<bool> Function();

/// Local HTTP Server that mimics OpenAI API and routes to providers.
///
/// By default the server binds to loopback only. When [lanAccessEnabled] or
/// [tailscaleAccessEnabled] is true it binds to every interface so other
/// devices can discover the desktop hub, and an [authSecret] is always
/// present (generated if not supplied). Only the public paths (`/health`,
/// `/v1/models`, the hub discovery document) are reachable from another
/// machine without that token.
///
/// The two opt-ins are independent: enabling LAN does **not** expose the
/// router on the tailnet, and enabling Tailscale does **not** expose it on
/// the LAN (#1579). [accessDecision] enforces this by checking the request's
/// source address against the enabled opt-ins.
///
/// When [authSecret] is non-null, every non-public endpoint requires a valid
/// `Bearer <authSecret>` header, from any address. Requests without a token
/// receive 403; requests with the wrong token receive 401.
///
/// When [authSecret] is null (loopback-only mode), non-public endpoints answer
/// only loopback callers (Hermes and the app on this machine). A request from
/// another address receives 403.
///
/// The desktop-control bridge routes (`/api/pistisai/desktop/*`, #1289) are
/// different: they answer loopback callers only, in every mode, and need
/// their own bridge token, never the hub [authSecret].

/// Thrown by [RouterServer.start] when the server would bind to a
/// non-loopback address without an [authSecret] configured. Naming the
/// setting keeps the failure actionable (#1579).
class RouterBindRequiresTokenException implements Exception {
  RouterBindRequiresTokenException(this.message);
  final String message;

  @override
  String toString() => 'RouterBindRequiresTokenException: $message';
}
class RouterServer {
  final int port;
  final RateLimitManager rateLimitManager;
  final Map<String, LlmProvider> providers;
  final PersonalityEngine? personalityEngine;
  final EvolutionTracker? evolutionTracker;
  final ConscienceStorageService? conscienceStorage;
  final CloudTtsService? ttsService;

  /// When false, Zhipu / Moonshot / Gemini calls are refused even if registered.
  final CloudConsentChecker? cloudLlmAllowed;

  /// Current deployment profile, read per request. Under sealed, cloud LLM
  /// providers outside `CloudOutboundPolicy.dpaBackedProviders` are refused.
  /// Null reads as personal.
  final Future<DeploymentProfile> Function()? deploymentProfile;

  /// When false, Microsoft online speech synthesis is refused.
  final CloudConsentChecker? microsoftSpeechAllowed;

  /// Bearer token required for privileged endpoints.
  /// When null, non-public endpoints accept loopback callers only.
  final String? authSecret;

  /// When true, the router binds to non-loopback interfaces and accepts
  /// requests from LAN source addresses (anything that is not loopback and
  /// not in the Tailscale CGNAT range 100.64.0.0/10). Defaults to false
  /// (#1579).
  final bool lanAccessEnabled;

  /// When true, the router binds to non-loopback interfaces and accepts
  /// requests from Tailscale source addresses (100.64.0.0/10). Defaults to
  /// false. Independent of [lanAccessEnabled]: enabling one does not
  /// implicitly enable the other (#1579).
  final bool tailscaleAccessEnabled;

  /// True when the server is configured to accept any non-loopback caller.
  /// Drives both the bind choice and the source-IP checks in
  /// [accessDecision].
  bool get _remoteAccessAllowed =>
      lanAccessEnabled || tailscaleAccessEnabled;

  /// Backwards-compatible view: equivalent to
  /// `lanAccessEnabled || tailscaleAccessEnabled`. Kept so existing tests
  /// and callers can reason about the bind without flipping two booleans.
  @visibleForTesting
  bool get allowRemoteAccessForTest => _remoteAccessAllowed;

  /// Co-resident Hermes gateway. Only the primary hub dials this;
  /// remote clients must use this router instead.
  final String hermesBaseUrl;
  final String? hermesApiKey;

  /// Hub channel store other devices read. Null until the desktop app wires
  /// the local database. Never a Hermes transcript.
  final ChannelStore? channelStore;

  /// Harness bridge for desktop control. Null on platforms without desktop
  /// control; the routes are then not registered.
  final DesktopBridge? desktopBridge;

  HttpServer? _server;

  /// True while the embedded router is listening.
  bool get isRunning => _server != null;

  /// Endpoints that remain accessible without authentication.
  static const _publicPaths = {
    '/health',
    '/v1/models',
    AppConfig.hubPath,
  };

  RouterServer({
    this.port = 1337,
    required this.rateLimitManager,
    required this.providers,
    this.personalityEngine,
    this.evolutionTracker,
    this.conscienceStorage,
    this.ttsService,
    this.cloudLlmAllowed,
    this.deploymentProfile,
    this.microsoftSpeechAllowed,
    String? authSecret,
    this.lanAccessEnabled = false,
    this.tailscaleAccessEnabled = false,
    String? hermesBaseUrl,
    this.hermesApiKey,
    this.channelStore,
    this.desktopBridge,
  })  : authSecret = _resolveAuthSecret(
          lanAccessEnabled: lanAccessEnabled,
          tailscaleAccessEnabled: tailscaleAccessEnabled,
          provided: authSecret,
        ),
        hermesBaseUrl = hermesBaseUrl ?? AppConfig.defaultHermesUrl;

  static String? _resolveAuthSecret({
    required bool lanAccessEnabled,
    required bool tailscaleAccessEnabled,
    required String? provided,
  }) {
    // Store the caller-provided secret as-is. The constructor does not
    // mint a token on its own: the token guard in [start] refuses to bind
    // to a non-loopback address when no token is configured (#1579), so
    // callers that want remote access must hand a token in (or have the
    // service locator mint one from the keystore before constructing).
    return (provided != null && provided.isNotEmpty) ? provided : null;
  }

  /// Remote access is only safe when the stable token is known. A transient
  /// keystore failure must not let the router mint a different in-memory
  /// secret while Settings still displays the stored one (#981).
  ///
  /// Backwards-compatible helper: returns true when the caller has either
  /// [lanEnabled] or [tailscaleEnabled] AND a non-empty [token]. The
  /// [lanEnabled] / [tailscaleEnabled] booleans are passed separately so a
  /// caller that previously toggled the single "remote hub access" flag can
  /// map it onto the right opt-in.
  static bool shouldAllowRemoteAccess({
    required bool enabled,
    required String? token,
  }) =>
      enabled && token != null && token.isNotEmpty;

  /// The same rule as [shouldAllowRemoteAccess], with the LAN/Tailscale
  /// opt-ins split so the router can refuse a non-loopback bind that has no
  /// token (#1579). Either opt-in requires a token.
  static bool hasRemoteAccessWithToken({
    required bool lanAccessEnabled,
    required bool tailscaleAccessEnabled,
    required String? token,
  }) =>
      (lanAccessEnabled || tailscaleAccessEnabled) &&
      token != null &&
      token.isNotEmpty;

  /// Generate a URL-safe bearer token. Used by the opt-in remote hub setting
  /// so the token is stable across restarts instead of being regenerated on
  /// every bind (#861).
  static String generateAuthSecret() => _generateAuthSecret();

  static String _generateAuthSecret() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Headers for the co-resident Hermes proxy (#981).
  ///
  /// The caller's hub token authenticates against *this* router and must
  /// never be forwarded to Hermes, which uses its own API_SERVER_KEY.
  static Map<String, String> proxyHeaders(
    Map<String, String> incoming, {
    String? hermesApiKey,
  }) {
    final headers = <String, String>{};
    incoming.forEach((name, value) {
      final lower = name.toLowerCase();
      if (lower == 'host' ||
          lower == 'content-length' ||
          lower == 'authorization') {
        return;
      }
      headers[name] = value;
    });
    if (hermesApiKey != null && hermesApiKey.isNotEmpty) {
      headers['authorization'] = 'Bearer $hermesApiKey';
    }
    return headers;
  }

  /// Logs exception details locally; returns a response with no path/leak text.
  static Response _safeErrorResponse(
    Object error, {
    required int statusCode,
    bool asJson = false,
  }) {
    debugPrint('RouterServer error: $error');
    final body =
        asJson ? jsonEncode({'error': 'Request failed'}) : 'Request failed';
    return Response(
      statusCode,
      body: body,
      headers: asJson ? {'Content-Type': 'application/json'} : null,
    );
  }

  /// Start the server
  Future<void> start() async {
    final router = Router();

    // GET /v1/models
    router.get('/v1/models', _handleListModels);

    // POST /v1/chat/completions
    router.post('/v1/chat/completions', _handleChatCompletions);

    // GET /health
    router.get('/health', (Request request) => Response.ok('OK'));

    // GET /api/pistisai/hub — mobile clients discover the primary desktop hub.
    router.get(AppConfig.hubPath, _handleHub);

    // Hub-owned channels for other devices (#1067). These are not proxied
    // to Hermes: the desktop app is the hub, and the channel store is local.
    router.get('/api/channels', _handleListChannels);
    router.get('/api/channels/<channelId>/messages', _handleChannelMessages);
    router.get('/api/channels/<channelId>', _handleChannel);

    // Desktop-control harness bridge (#1289). Loopback callers only; the
    // handlers require the dedicated bridge token on every call.
    final bridge = desktopBridge;
    if (bridge != null) {
      router.get(DesktopBridge.capabilitiesPath, bridge.handleCapabilities);
      router.post(DesktopBridge.readPath, bridge.handleRead);
      router.post(DesktopBridge.actPath, bridge.handleAct);
      router.get('${DesktopBridge.consentPathPrefix}<key>',
          bridge.handleConsent);
    }

    // Hermes chat/session APIs for non-primary clients (proxied to local Hermes).
    router.post('/api/pistisai/messages', _proxyHermes);
    router.get('/api/sessions', _proxyHermes);
    router.get('/api/sessions/<sessionId>/messages', _proxyHermes);
    router.all('/api/sessions/<sessionId>', _proxyHermes);

    // OpenAI-compatible local speech endpoint for Hermes voice output.
    if (ttsService != null) {
      router.post('/v1/audio/speech', _handleAudioSpeech);
      router.get('/v1/audio/voices', _handleListVoices);
    }

    // Avatar Evolution API endpoints
    if (personalityEngine != null) {
      router.get('/avatar/state', _handleGetAvatarState);
      router.post('/avatar/traits', _handleUpdateTraits);
      router.post('/avatar/evolution/request', _handleEvolutionRequest);
      router.post(
          '/api/evolution', _handleEvolutionRequest); // Harmonized endpoint
    }

    // Conscience System API endpoints (Phase 1 - Storage Layer)
    if (conscienceStorage != null) {
      router.post('/api/conscience/thoughts', _handleWriteThought);
      router.get('/api/conscience/thoughts', _handleGetThoughts);
      router.post('/api/conscience/decisions', _handleWriteDecision);
      router.get('/api/conscience/decisions', _handleGetDecisions);
      router.put('/api/conscience/decisions/verdict', _handleSubmitVerdict);
    }

    final handler = const Pipeline()
        .addMiddleware(logRequests())
        .addMiddleware(_authMiddleware())
        .addMiddleware(_bodyLimitMiddleware())
        .addHandler(router.call);

    // Loopback unless one of the opt-ins is set (#645, #1579). The bind
    // does NOT distinguish LAN from Tailscale: enabling either opens the
    // socket to all non-loopback addresses. The source-IP check below in
    // [accessDecision] is what keeps LAN and Tailscale separate — enabling
    // LAN does not expose the router on the tailnet, and vice versa.
    final bindAddress = _remoteAccessAllowed
        ? InternetAddress.anyIPv4
        : InternetAddress.loopbackIPv4;

    // Token guard (#1579): refusing to start silently with a non-loopback
    // bind and no token is what keeps the desktop hub from accidentally
    // answering every private endpoint to anyone on the network. The
    // exception names the setting so the user can fix it.
    final secret = authSecret;
    if (_remoteAccessAllowed && (secret == null || secret.isEmpty)) {
      throw RouterBindRequiresTokenException(
        'Cannot bind the router to a non-loopback address without a hub '
        'token. Generate one from Settings → Connections → '
        'Remote hub access (LAN or Tailscale opt-in).',
      );
    }

    _server = await io.serve(handler, bindAddress, port);
    _boundAddress = bindAddress;
    debugPrint('LLM Router Server running on port ${_server!.port}');
    await desktopBridge?.onRouterStarted('http://127.0.0.1:${_server!.port}');
  }

  InternetAddress? _boundAddress;

  /// Address the server is bound to. Exposed for tests of the bind choice.
  @visibleForTesting
  InternetAddress? get boundAddressForTest => _boundAddress;

  /// Stop the server
  Future<void> stop() async {
    await _server?.close();
    _server = null;
  }

  /// Decides whether a request may reach a non-public endpoint.
  ///
  /// Pure function so the rule can be tested without opening a socket from
  /// another machine. Returns null when the request may proceed, or the
  /// HTTP status to answer with.
  ///
  /// Private paths also require a loopback [host] (unless [lanAccessEnabled]
  /// or [tailscaleAccessEnabled] lets the caller in), a local-or-absent
  /// [origin], and `application/json` [contentType] on state-changing
  /// methods — defenses against DNS rebinding and CSRF (#805, #1579).
  ///
  /// When remote access is on, the caller's source address determines which
  /// opt-in applies. [remoteAddress] (the caller's IP as a string) is
  /// checked against the Tailscale CGNAT range (100.64.0.0/10) so enabling
  /// LAN does not admit tailnet callers, and vice versa.
  @visibleForTesting
  static int? accessDecision({
    required String path,
    required bool fromLoopback,
    required String? authorizationHeader,
    required String? authSecret,
    String? host,
    String? origin,
    String? method,
    String? contentType,
    bool lanAccessEnabled = false,
    bool tailscaleAccessEnabled = false,
    String? remoteAddress,
    // Backwards-compat shim: older callers pass a single
    // [allowRemoteAccess] boolean. Translate it to "either opt-in" so the
    // existing test suite keeps working until it is updated.
    bool allowRemoteAccess = false,
  }) {
    // If a caller passes the legacy [allowRemoteAccess] flag, treat it as
    // turning both opt-ins on. This preserves the security property the
    // legacy flag enforced (any non-loopback caller may connect) without
    // forcing every call site to learn the new shape at once.
    final lan = lanAccessEnabled || allowRemoteAccess;
    final tailscale = tailscaleAccessEnabled || allowRemoteAccess;
    final remoteOn = lan || tailscale;

    if (_publicPaths.contains(path)) return null;

    // Desktop-control bridge: loopback callers only, even with remote access
    // on, and never the hub token. The handler checks the bridge token.
    if (path.startsWith(DesktopBridge.pathPrefix)) {
      if (!fromLoopback || !_isAllowedLoopbackHost(host)) {
        return HttpStatus.forbidden;
      }
      if (!_isAllowedOrigin(origin)) return HttpStatus.forbidden;
      if (_isStateChangingMethod(method) && !_isJsonContentType(contentType)) {
        return HttpStatus.unsupportedMediaType;
      }
      return null;
    }

    // Source-IP filter (#1579). Loopback is always allowed. Otherwise the
    // caller's IP must match an enabled opt-in — LAN accepts anything that
    // is not loopback and not a Tailscale address, Tailscale accepts only
    // addresses inside 100.64.0.0/10.
    if (!fromLoopback && !remoteOn) {
      return HttpStatus.forbidden;
    }
    if (!fromLoopback && remoteOn) {
      final addr = remoteAddress;
      final isTailscale = addr != null && isTailscaleAddress(addr);
      if (isTailscale && !tailscale) return HttpStatus.forbidden;
      if (!isTailscale && !lan) return HttpStatus.forbidden;
    }

    // Host header check (DNS rebinding defense, #805). Skipped when any
    // remote opt-in is on so clients reaching the router by its
    // tailnet / LAN hostname are not refused.
    if (!remoteOn && !_isAllowedLoopbackHost(host)) {
      return HttpStatus.forbidden;
    }

    if (!_isAllowedOrigin(origin)) {
      return HttpStatus.forbidden;
    }

    if (_isStateChangingMethod(method) && !_isJsonContentType(contentType)) {
      return HttpStatus.unsupportedMediaType;
    }

    if (authSecret == null) {
      // No hub secret means this router has no authorized HTTP client: the app
      // reaches Hermes directly and the desktop bridge carries its own token.
      // Refuse instead of handing whoever can open a loopback socket the
      // Hermes API key (#1531). The caller's own header is never forwarded.
      return fromLoopback ? HttpStatus.unauthorized : HttpStatus.forbidden;
    }

    if (authorizationHeader == null || authorizationHeader.isEmpty) {
      return HttpStatus.forbidden;
    }
    if (!constantTimeEquals(authorizationHeader, 'Bearer $authSecret')) {
      return HttpStatus.unauthorized;
    }
    return null;
  }

  /// Largest request body the router buffers on `/v1/*` (chat payloads).
  static const int maxV1BodyBytes = 8 * 1024 * 1024;

  /// Largest request body on every other route.
  static const int maxOtherBodyBytes = 1024 * 1024;

  /// The body cap for [path]: [maxV1BodyBytes] under `/v1`, else
  /// [maxOtherBodyBytes]. No route is uncapped (#1536).
  @visibleForTesting
  static int bodyLimitForPath(String path) {
    final isV1 = path == '/v1' || path.startsWith('/v1/');
    return isV1 ? maxV1BodyBytes : maxOtherBodyBytes;
  }

  /// Rejects an oversized body with 413 before it is buffered: a declared
  /// Content-Length over the cap is refused at once, and an undeclared or
  /// understated length is counted while streaming and cut off at the cap.
  /// Runs after authentication, so only authorized callers reach it.
  Middleware _bodyLimitMiddleware() {
    return (Handler innerHandler) {
      return (Request request) async {
        final limit = bodyLimitForPath(request.requestedUri.path);
        final declared = request.contentLength;
        if (declared != null && declared > limit) {
          return _payloadTooLarge(limit);
        }
        // Count while streaming. On overflow, answer at once and keep
        // discarding the rest of the upload (nothing is stored) so the 413
        // is flushed before `Connection: close` ends the socket; cancelling
        // the read instead would drop the connection without an answer.
        final bytes = BytesBuilder(copy: false);
        final outcome = Completer<Response?>();
        var overflowed = false;
        request.read().listen(
          (chunk) {
            if (overflowed) return;
            if (bytes.length + chunk.length > limit) {
              overflowed = true;
              bytes.clear();
              outcome.complete(_payloadTooLarge(limit));
              return;
            }
            bytes.add(chunk);
          },
          onDone: () {
            if (!outcome.isCompleted) outcome.complete(null);
          },
          onError: (Object error, StackTrace stack) {
            if (!outcome.isCompleted) outcome.completeError(error, stack);
          },
          cancelOnError: true,
        );
        final tooLarge = await outcome.future;
        if (tooLarge != null) return tooLarge;
        return innerHandler(request.change(body: bytes.takeBytes()));
      };
    };
  }

  static Response _payloadTooLarge(int limit) {
    return Response(
      HttpStatus.requestEntityTooLarge,
      body: jsonEncode({
        'error': 'Request body too large',
        'max_bytes': limit,
      }),
      headers: {'Content-Type': 'application/json', 'Connection': 'close'},
    );
  }

  /// Compares two strings without stopping at the first differing byte, so the
  /// bearer check does not tell a caller how many leading characters it
  /// guessed right (#1536). The length difference is folded into the result
  /// instead of being compared first: the loop always walks the longer input.
  @visibleForTesting
  static bool constantTimeEquals(String a, String b) {
    final x = utf8.encode(a);
    final y = utf8.encode(b);
    var diff = x.length ^ y.length;
    final length = x.length > y.length ? x.length : y.length;
    for (var i = 0; i < length; i++) {
      diff |= (i < x.length ? x[i] : 0) ^ (i < y.length ? y[i] : 0);
    }
    return diff == 0;
  }

  /// Hostnames the embedded router accepts when bound to loopback only.
  static const _loopbackHostNames = {
    'localhost',
    '127.0.0.1',
    '::1',
    '[::1]',
  };

  static bool _isAllowedLoopbackHost(String? hostHeader) {
    if (hostHeader == null || hostHeader.isEmpty) return false;
    final host = _hostWithoutPort(hostHeader);
    return _loopbackHostNames.contains(host.toLowerCase());
  }

  static String _hostWithoutPort(String hostHeader) {
    final value = hostHeader.trim();
    if (value.startsWith('[')) {
      final end = value.indexOf(']');
      if (end != -1) return value.substring(0, end + 1);
      return value;
    }
    final colon = value.lastIndexOf(':');
    if (colon == -1) return value;
    // Raw IPv6 has more than one colon; leave it intact.
    if (value.indexOf(':') != colon) return value;
    return value.substring(0, colon);
  }

  /// Browsers send Origin on cross-site requests. Absent Origin (native
  /// clients, curl) is allowed; a present Origin must target loopback.
  static bool _isAllowedOrigin(String? origin) {
    if (origin == null || origin.isEmpty) return true;
    final uri = Uri.tryParse(origin);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '[::1]';
  }

  static bool _isStateChangingMethod(String? method) {
    if (method == null) return false;
    switch (method.toUpperCase()) {
      case 'POST':
      case 'PUT':
      case 'PATCH':
      case 'DELETE':
        return true;
      default:
        return false;
    }
  }

  static bool _isJsonContentType(String? contentType) {
    if (contentType == null || contentType.isEmpty) return false;
    final mediaType = contentType.split(';').first.trim().toLowerCase();
    return mediaType == 'application/json';
  }

  static bool _isLoopbackRequest(Request request) {
    final info = request.context['shelf.io.connection_info'];
    if (info is HttpConnectionInfo) {
      return info.remoteAddress.isLoopback;
    }
    // Unknown origin (e.g. in-memory handler): treat as remote.
    return false;
  }

  /// Auth middleware. Public paths always pass through. Private paths need
  /// the bearer token when [authSecret] is set, and a loopback caller when
  /// it is not. Also enforces Host / Origin / Content-Type on private paths.
  Middleware _authMiddleware() {
    return (Handler innerHandler) {
      return (Request request) {
        final authHeader = request.headers['authorization'];
        final info = request.context['shelf.io.connection_info'];
        final remoteAddress = info is HttpConnectionInfo
            ? info.remoteAddress.address
            : null;
        final decision = accessDecision(
          path: request.requestedUri.path,
          fromLoopback: _isLoopbackRequest(request),
          authorizationHeader: authHeader,
          authSecret: authSecret,
          host: request.headers['host'],
          origin: request.headers['origin'],
          method: request.method,
          contentType: request.headers['content-type'],
          lanAccessEnabled: lanAccessEnabled,
          tailscaleAccessEnabled: tailscaleAccessEnabled,
          remoteAddress: remoteAddress,
        );
        if (decision == null) return innerHandler(request);

        if (decision == HttpStatus.unauthorized) {
          return Response(
            HttpStatus.unauthorized,
            body: jsonEncode({'error': 'Invalid or missing token'}),
            headers: {
              'Content-Type': 'application/json',
              'WWW-Authenticate': 'Bearer realm="router"',
            },
          );
        }

        if (decision == HttpStatus.unsupportedMediaType) {
          return Response(
            HttpStatus.unsupportedMediaType,
            body: jsonEncode({
              'error': 'Content-Type must be application/json',
            }),
            headers: {'Content-Type': 'application/json'},
          );
        }

        final isBridge =
            request.requestedUri.path.startsWith(DesktopBridge.pathPrefix);
        final remoteOn = lanAccessEnabled || tailscaleAccessEnabled;
        final String message;
        if (isBridge && !_isLoopbackRequest(request)) {
          message = 'This endpoint is only available on this computer';
        } else if (!_isAllowedLoopbackHost(request.headers['host']) &&
            (!remoteOn || isBridge)) {
          message = 'Invalid Host header';
        } else if (!_isAllowedOrigin(request.headers['origin'])) {
          message = 'Origin not allowed';
        } else if (authSecret == null) {
          message = 'This endpoint is only available on this computer';
        } else {
          message = 'Missing Authorization header';
        }
        return Response.forbidden(
          jsonEncode({'error': message}),
          headers: {'Content-Type': 'application/json'},
        );
      };
    };
  }

  Response _channelStoreMissing() {
    return Response(
      503,
      body: jsonEncode({'error': 'Channel store is not available'}),
      headers: {'Content-Type': 'application/json'},
    );
  }

  Future<Response> _handleListChannels(Request request) async {
    final store = channelStore;
    if (store == null) return _channelStoreMissing();
    try {
      final channels = await store.loadAll();
      return Response.ok(
        hubChannelListBody(channels),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: 500, asJson: true);
    }
  }

  Future<Response> _handleChannel(Request request, String channelId) async {
    final store = channelStore;
    if (store == null) return _channelStoreMissing();
    try {
      final channels = await store.loadAll();
      for (final conversation in channels) {
        if (conversation.channelId == channelId) {
          return Response.ok(
            jsonEncode(hubChannelDetail(conversation)),
            headers: {'Content-Type': 'application/json'},
          );
        }
      }
      return Response.notFound(
        jsonEncode({'error': 'Channel not found'}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: 500, asJson: true);
    }
  }

  Future<Response> _handleChannelMessages(
    Request request,
    String channelId,
  ) async {
    final store = channelStore;
    if (store == null) return _channelStoreMissing();
    try {
      final channels = await store.loadAll();
      for (final conversation in channels) {
        if (conversation.channelId == channelId) {
          return Response.ok(
            jsonEncode(<String, Object?>{
              'messages': hubChannelDetail(conversation)['messages'],
            }),
            headers: {'Content-Type': 'application/json'},
          );
        }
      }
      return Response.notFound(
        jsonEncode({'error': 'Channel not found'}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: 500, asJson: true);
    }
  }

  Response _handleHub(Request request) {
    final routerPort = _server?.port ?? port;
    return Response.ok(
      jsonEncode(<String, Object>{
        'role': 'primary_hub',
        'product': Brand.current.productName,
        'routerPort': routerPort,
        // Co-resident Hermes only. Remote clients must use routerPort / chatBasePath.
        'hermesPort': AppConfig.defaultHermesPort,
        'clientsMustUseHub': true,
        'chatBasePath': '/',
      }),
      headers: {'Content-Type': 'application/json'},
    );
  }

  /// Forward Hermes-native chat/session calls to the co-resident gateway.
  Future<Response> _proxyHermes(Request request) async {
    final upstream = Uri.parse(hermesBaseUrl);
    final target = Uri(
      scheme: upstream.scheme,
      host: upstream.host,
      port: upstream.hasPort ? upstream.port : null,
      path: request.requestedUri.path,
      query: request.requestedUri.hasQuery ? request.requestedUri.query : null,
    );

    final bodyBytes = await request.read().fold<List<int>>(
      <int>[],
      (List<int> acc, List<int> chunk) {
        acc.addAll(chunk);
        return acc;
      },
    );

    final headers = proxyHeaders(
      request.headers,
      hermesApiKey: hermesApiKey
    );

    try {
      final streamed = http.StreamedRequest(request.method, target);
      streamed.headers.addAll(headers);
      if (bodyBytes.isNotEmpty) {
        streamed.contentLength = bodyBytes.length;
        streamed.sink.add(bodyBytes);
      }
      final upstreamResponse = await Future<http.StreamedResponse>(() async {
        // Close the sink only after send() has attached a listener; awaiting
        // close() first never completes because nothing reads the sink yet.
        final pending = streamed.send();
        await streamed.sink.close();
        return pending;
      }).timeout(
        const Duration(seconds: 120),
      );
      final responseBytes = await upstreamResponse.stream.toBytes();
      final responseHeaders = <String, String>{};
      upstreamResponse.headers.forEach((name, value) {
        final lower = name.toLowerCase();
        if (lower == 'transfer-encoding' || lower == 'content-encoding') {
          return;
        }
        responseHeaders[name] = value;
      });
      return Response(
        upstreamResponse.statusCode,
        body: responseBytes,
        headers: responseHeaders,
      );
    } catch (e) {
      debugPrint('[RouterServer] Hermes proxy failed for ${target.path}: $e');
      return Response(
        502,
        body: jsonEncode({'error': 'Hub could not reach local Hermes'}),
        headers: {'Content-Type': 'application/json'},
      );
    }
  }

  Response _handleListModels(Request request) {
    // Only models whose provider is registered can be served. Listing the
    // rest would advertise models that fail on the first call.
    final models = ModelRegistry.models.values
        .where((m) => providers.containsKey(m.provider))
        .map((m) => {
              'id': m.id,
              'object': 'model',
              'created': 1677610602,
              'owned_by': m.provider,
            })
        .toList();

    return Response.ok(
      jsonEncode({'object': 'list', 'data': models}),
      headers: {'Content-Type': 'application/json'},
    );
  }

  Future<Response> _handleChatCompletions(Request request) async {
    try {
      final body = await request.readAsString();
      final completionRequest = CompletionRequest.fromJson(jsonDecode(body));

      final requestedModel = completionRequest.model;

      // 1. Get best available model. Cloud fallbacks require the same
      // consent the provider call checks below.
      final allowCloudModels =
          cloudLlmAllowed == null ? false : await cloudLlmAllowed!();
      final actualModel = await rateLimitManager.getAvailableModel(
        requestedModel,
        allowCloudModels: allowCloudModels,
      );
      final config = ModelRegistry.get(actualModel);
      final provider = providers[config.provider];

      if (provider == null) {
        // The caller asked for a model this router cannot serve: a client
        // error in the OpenAI error shape, not a server failure.
        return Response.notFound(
          jsonEncode({
            'error': {
              'message': 'The model `$actualModel` is not available: '
                  'its provider is not configured on this router.',
              'type': 'invalid_request_error',
              'param': 'model',
              'code': 'model_not_found',
            },
          }),
          headers: {'Content-Type': 'application/json'},
        );
      }

      if (CloudOutboundPolicy.isCloudLlmProvider(config.provider)) {
        if (!allowCloudModels) {
          return Response.forbidden(
            jsonEncode({
              'error': {
                'message':
                    'Cloud LLM providers are off by default. Enable them in '
                        'Settings before sending prompts to '
                        '${config.provider}.',
                'type': 'permission_error',
                'param': 'model',
                'code': 'cloud_llm_consent_required',
              },
            }),
            headers: {'Content-Type': 'application/json'},
          );
        }
      }

      if (CloudOutboundPolicy.isCloudLlmProvider(config.provider) &&
          deploymentProfile != null &&
          await deploymentProfile!() == DeploymentProfile.sealed &&
          !CloudOutboundPolicy.isDpaBacked(config.provider)) {
        return Response.forbidden(
          jsonEncode({
            'error': {
              'message': 'This setup is sealed: cloud inference is limited '
                  'to providers under a data processing agreement, and '
                  '${config.provider} is not one of them.',
              'type': 'permission_error',
              'param': 'model',
              'code': 'sealed_profile_provider_not_allowed',
            },
          }),
          headers: {'Content-Type': 'application/json'},
        );
      }

      // 2. Start request tracking
      await rateLimitManager.startRequest(actualModel);

      // 3. Prepare response headers
      final headers = {
        'Content-Type': 'application/json',
        'X-Actual-Model': actualModel,
        if (actualModel != requestedModel) 'X-Switched-Reason': 'rate-limit',
      };

      // 4. Dispatch to provider
      if (completionRequest.stream) {
        // ignore: unawaited_return_in_try_block — returns Future<Response>, caught by catch
        return _handleStreaming(
            provider, completionRequest, actualModel, headers);
      } else {
        // ignore: unawaited_return_in_try_block — returns Future<Response>, caught by catch
        return _handleNonStreaming(
            provider, completionRequest, actualModel, headers);
      }
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.badRequest);
    }
  }

  Future<Response> _handleStreaming(
    LlmProvider provider,
    CompletionRequest request,
    String modelId,
    Map<String, String> headers,
  ) async {
    final stream =
        provider.streamCompletion(request).map((event) => event.toSse());

    // Increment usage and decrement on close
    return Response.ok(
      stream,
      headers: {
        ...headers,
        'Content-Type': 'text/event-stream',
        'Cache-Control': 'no-cache',
        'Connection': 'keep-alive',
      },
      context: {
        'onClose': () => rateLimitManager.endRequest(modelId),
      },
    );
  }

  Future<Response> _handleNonStreaming(
    LlmProvider provider,
    CompletionRequest request,
    String modelId,
    Map<String, String> headers,
  ) async {
    try {
      final response = await provider.complete(request);
      return Response.ok(
        jsonEncode(response.toJson()),
        headers: headers,
      );
    } finally {
      await rateLimitManager.endRequest(modelId);
    }
  }

  Future<Response> _handleAudioSpeech(Request request) async {
    final service = ttsService;
    if (service == null) {
      return Response.notFound('TTS service not available');
    }

    final speechAllowed = microsoftSpeechAllowed == null
        ? false
        : await microsoftSpeechAllowed!();
    if (!speechAllowed) {
      return Response.forbidden(
        jsonEncode({
          'error': {
            'message':
                'Microsoft online speech is off by default. Enable it in '
                    'Settings before sending spoken text to the cloud.',
            'type': 'permission_error',
            'code': 'microsoft_speech_consent_required',
          },
        }),
        headers: {'Content-Type': 'application/json'},
      );
    }

    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;
      final speechRequest = CloudTtsRequest.fromJson(data);
      final result = await service.synthesize(speechRequest);
      final file = File(result.path);

      return Response.ok(
        file.openRead(),
        headers: {
          'Content-Type': result.contentType,
          'Content-Length': (await file.length()).toString(),
          'X-Pistisai-TTS': 'edge-tts',
        },
      );
    } on FormatException catch (e) {
      return _safeErrorResponse(
        e,
        statusCode: HttpStatus.badRequest,
        asJson: true,
      );
    } catch (e) {
      return _safeErrorResponse(
        e,
        statusCode: HttpStatus.internalServerError,
        asJson: true,
      );
    }
  }

  Response _handleListVoices(Request request) {
    return Response.ok(
      jsonEncode({
        'object': 'list',
        'data': [
          {
            'id': 'en-US-GuyNeural',
            'object': 'voice',
            'owned_by': 'pistisai',
          },
          {
            'id': 'en-US-AriaNeural',
            'object': 'voice',
            'owned_by': 'pistisai',
          },
          {
            'id': 'en-US-JennyNeural',
            'object': 'voice',
            'owned_by': 'pistisai',
          },
        ],
      }),
      headers: {'Content-Type': 'application/json'},
    );
  }

  /// GET /avatar/state - Returns the current avatar personality state
  Future<Response> _handleGetAvatarState(Request request) async {
    if (personalityEngine == null) {
      return Response.notFound('Personality engine not available');
    }

    try {
      final profile = await personalityEngine!.getPersonality();
      return Response.ok(
        jsonEncode({
          'agent_name': profile.agentName,
          'traits': profile.traits.toMap(),
          'evolution_stage': profile.evolutionStage,
          'conversation_count': profile.conversationCount,
          'depth_score': profile.depthScore,
        }),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.internalServerError);
    }
  }

  /// POST /avatar/traits - Updates avatar personality traits
  Future<Response> _handleUpdateTraits(Request request) async {
    if (personalityEngine == null) {
      return Response.notFound('Personality engine not available');
    }

    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      if (!data.containsKey('traits')) {
        return Response.badRequest(body: 'Missing "traits" field');
      }

      final traitsData = data['traits'] as Map<String, dynamic>;
      final traits = PersonalityTraits.fromMap(
        traitsData.map((k, v) => MapEntry(k, (v as num).toDouble())),
      );

      await personalityEngine!.updatePersonality(traits);

      return Response.ok(
        jsonEncode({'status': 'success', 'traits': traits.toMap()}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.badRequest);
    }
  }

  /// POST /avatar/evolution/request - Requests an avatar evolution
  Future<Response> _handleEvolutionRequest(Request request) async {
    if (personalityEngine == null) {
      return Response.notFound('Personality engine not available');
    }

    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      if (!data.containsKey('stage')) {
        return Response.badRequest(body: 'Missing "stage" field');
      }

      final requestedStage = data['stage'] as String;
      final reason = data['reason'] as String? ?? 'User request';

      final decision = await personalityEngine!.validateEvolutionRequest(
        requestedStage,
        reason,
      );

      final statusCode =
          decision.approved ? HttpStatus.ok : HttpStatus.badRequest;

      return Response(
        statusCode,
        body: jsonEncode({
          'approved': decision.approved,
          if (decision.newStage != null) 'new_stage': decision.newStage,
          if (decision.reason != null) 'reason': decision.reason,
        }),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.badRequest);
    }
  }

  // ==========================================================================
  // CONSCIENCE SYSTEM API HANDLERS (Phase 1 - Storage Layer)
  // ==========================================================================

  /// POST /api/conscience/thoughts - Write a thought
  Future<Response> _handleWriteThought(Request request) async {
    if (conscienceStorage == null) {
      return Response.notFound('Conscience storage not available');
    }

    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      if (!data.containsKey('agent') ||
          !data.containsKey('thought_type') ||
          !data.containsKey('content')) {
        return Response.badRequest(
            body: 'Missing required fields: agent, thought_type, content');
      }

      final thought = await conscienceStorage!.writeThought(
        agent: data['agent'] as String,
        thoughtType: data['thought_type'] as String,
        content: data['content'] as String,
        channel: data['channel'] as String? ?? 'general',
        metadata: data['metadata'] as Map<String, dynamic>? ?? {},
      );

      return Response.ok(
        jsonEncode({'status': 'success', 'thought': thought}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.internalServerError);
    }
  }

  /// GET /api/conscience/thoughts - Read thoughts
  Future<Response> _handleGetThoughts(Request request) async {
    if (conscienceStorage == null) {
      return Response.notFound('Conscience storage not available');
    }

    try {
      final agent = request.url.queryParameters['agent'];
      final channel = request.url.queryParameters['channel'];
      final thoughtType = request.url.queryParameters['thought_type'];
      final limit =
          int.tryParse(request.url.queryParameters['limit'] ?? '50') ?? 50;

      final thoughts = await conscienceStorage!.getThoughts(
        agent: agent,
        channel: channel,
        thoughtType: thoughtType,
        limit: limit,
      );

      return Response.ok(
        jsonEncode({'thoughts': thoughts}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.internalServerError);
    }
  }

  /// POST /api/conscience/decisions - Submit a decision for review
  Future<Response> _handleWriteDecision(Request request) async {
    if (conscienceStorage == null) {
      return Response.notFound('Conscience storage not available');
    }

    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      if (!data.containsKey('action') || !data.containsKey('risk_level')) {
        return Response.badRequest(
            body: 'Missing required fields: action, risk_level');
      }

      final reviewer = data['reviewer'];
      final verdict = data['verdict'];
      if ((reviewer != null && reviewer is! String) ||
          (verdict != null && verdict is! String)) {
        return Response.badRequest(body: 'reviewer and verdict must be text');
      }

      // writeDecision refuses the user's reserved reviewer name and unknown
      // verdicts; only in-process code records the user's own decisions.
      final decision = await conscienceStorage!.writeDecision(
        action: data['action'] as String,
        riskLevel: data['risk_level'] as String,
        verdict: verdict as String?,
        reviewer: reviewer as String?,
        reasoning: data['reasoning'] as String?,
      );

      return Response.ok(
        jsonEncode({'status': 'success', 'decision': decision}),
        headers: {'Content-Type': 'application/json'},
      );
    } on ConscienceIntegrityException catch (e) {
      return _integrityRefusal(e);
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.internalServerError);
    }
  }

  /// GET /api/conscience/decisions - Get decisions
  Future<Response> _handleGetDecisions(Request request) async {
    if (conscienceStorage == null) {
      return Response.notFound('Conscience storage not available');
    }

    try {
      final status = request.url.queryParameters['status'];
      final riskLevel = request.url.queryParameters['risk_level'];
      final limit =
          int.tryParse(request.url.queryParameters['limit'] ?? '50') ?? 50;

      final decisions = await conscienceStorage!.getDecisions(
        status: status,
        riskLevel: riskLevel,
        limit: limit,
      );

      return Response.ok(
        jsonEncode({'decisions': decisions}),
        headers: {'Content-Type': 'application/json'},
      );
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.internalServerError);
    }
  }

  /// PUT /api/conscience/decisions/verdict - Submit a verdict
  Future<Response> _handleSubmitVerdict(Request request) async {
    if (conscienceStorage == null) {
      return Response.notFound('Conscience storage not available');
    }

    try {
      final body = await request.readAsString();
      final data = jsonDecode(body) as Map<String, dynamic>;

      if (!data.containsKey('decision_id') ||
          !data.containsKey('verdict') ||
          !data.containsKey('reviewer') ||
          !data.containsKey('reasoning')) {
        return Response.badRequest(
            body: 'Missing required fields: '
                'decision_id, verdict, reviewer, reasoning');
      }

      // submitDecisionVerdict refuses unknown verdicts, the user's reserved
      // reviewer name, and any decision that is final or was made by the user.
      final decision = await conscienceStorage!.submitDecisionVerdict(
        decisionId: data['decision_id'] as String,
        verdict: data['verdict'] as String,
        reviewer: data['reviewer'] as String,
        reasoning: data['reasoning'] as String,
      );

      return Response.ok(
        jsonEncode({'status': 'success', 'decision': decision}),
        headers: {'Content-Type': 'application/json'},
      );
    } on ConscienceIntegrityException catch (e) {
      return _integrityRefusal(e);
    } catch (e) {
      return _safeErrorResponse(e, statusCode: HttpStatus.internalServerError);
    }
  }

  static Response _integrityRefusal(ConscienceIntegrityException e) {
    final status = e.violation == ConscienceIntegrityViolation.invalidVerdict
        ? HttpStatus.badRequest
        : HttpStatus.forbidden;
    return Response(
      status,
      body: jsonEncode({
        'error': {
          'code': 'conscience_${e.violation.name}',
          'message': e.message
        }
      }),
      headers: {'Content-Type': 'application/json'},
    );
  }
}
