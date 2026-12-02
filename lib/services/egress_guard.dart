import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'cloud_egress.dart';

/// Why [EgressGuard] allowed or refused a request. Holds a host and a
/// reason code only; never a path, query, header or body.
enum EgressReason {
  /// Loopback, private network or a file/data URI: stays on this machine
  /// or the local network.
  local,

  /// The host is in the egress register and flagged for the app runtime.
  registered,

  /// The host belongs to an endpoint the user configured.
  userConfigured,

  /// Not local, not registered, not user-configured: refused.
  unregistered,
}

/// The outcome of checking one URI.
@immutable
class EgressDecision {
  const EgressDecision(this.host, this.reason);

  final String host;
  final EgressReason reason;

  bool get allowed => reason != EgressReason.unregistered;
}

/// Thrown by [GuardedHttpClient] and the Dio interceptor when a request is
/// refused.
class EgressBlockedException implements Exception {
  const EgressBlockedException(this.host);

  final String host;

  @override
  String toString() =>
      'EgressBlockedException: $host is not in the egress register';
}

/// Runtime half of the egress register
/// (`docs/governance/legal/egress-register.json`, issue #1347).
///
/// A request may leave this process only when its host is loopback or on
/// the local network, is in the registered hosts, or belongs to an endpoint
/// the user configured. Anything else is refused and the host name (nothing
/// else) is reported to [onDecision].
///
/// This guard checks the host only. Consent (Cloud services switch,
/// provider switches) stays with [CloudEgress] and the callers.
class EgressGuard {
  EgressGuard({
    Set<String> registeredHosts = defaultRegisteredHosts,
    this._userHosts,
    this.onDecision,
  }) : _registered = registeredHosts.map((h) => h.toLowerCase()).toSet();

  /// Hosts the app itself may call. Mirrors the entries of the register
  /// that carry `"runtime_guard": true`; `test/policy/egress-register.test.js`
  /// fails when the two drift apart.
  static const Set<String> defaultRegisteredHosts = <String>{
    'api.github.com',
    'api.moonshot.cn',
    'api.pistisai.app',
    'app.pistisai.app',
    'generativelanguage.googleapis.com',
    'open.bigmodel.cn',
    'pistisai.app',
    'pistisai.cloudflareaccess.com',
    'streaming.pistisai.app',
  };

  /// Process-wide guard used by the shared client factories. Replace it in
  /// tests; wire [onDecision] to a ledger once one exists.
  static EgressGuard instance = EgressGuard(onDecision: _logRefusal);

  final Set<String> _registered;
  final Set<String> Function()? _userHosts;

  /// Called once per checked request, allowed or not. Must not throw.
  final void Function(EgressDecision decision)? onDecision;

  static void _logRefusal(EgressDecision decision) {
    if (!decision.allowed) {
      debugPrint('[EgressGuard] refused host ${decision.host}');
    }
  }

  /// Classifies [uri] without reporting it.
  EgressDecision evaluate(Uri uri) {
    final host = uri.host.toLowerCase();
    if (CloudEgress.isLocalUri(uri)) {
      return EgressDecision(host, EgressReason.local);
    }
    if (_registered.contains(host)) {
      return EgressDecision(host, EgressReason.registered);
    }
    Set<String> user;
    try {
      user = _userHosts?.call() ?? const <String>{};
    } catch (_) {
      user = const <String>{};
    }
    if (user.any((h) => h.toLowerCase() == host)) {
      return EgressDecision(host, EgressReason.userConfigured);
    }
    return EgressDecision(host, EgressReason.unregistered);
  }

  /// Checks [uri], reports the decision and returns it.
  EgressDecision check(Uri uri) {
    final decision = evaluate(uri);
    try {
      onDecision?.call(decision);
    } catch (_) {
      // A failing sink must never turn into a sent or a lost request.
    }
    return decision;
  }

  /// An [http.Client] that refuses requests this guard does not allow.
  http.Client wrapClient([http.Client? inner]) =>
      GuardedHttpClient(inner ?? http.Client(), this);

  /// A Dio interceptor that rejects requests this guard does not allow.
  Interceptor get dioInterceptor => InterceptorsWrapper(
        onRequest: (options, handler) {
          final decision = check(options.uri);
          if (decision.allowed) {
            handler.next(options);
          } else {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.cancel,
                error: EgressBlockedException(decision.host),
              ),
            );
          }
        },
      );

  /// A new [Dio] with the guard installed first.
  Dio guardedDio([BaseOptions? options]) {
    final dio = Dio(options);
    dio.interceptors.insert(0, dioInterceptor);
    return dio;
  }
}

/// [http.Client] wrapper that asks an [EgressGuard] before every send.
class GuardedHttpClient extends http.BaseClient {
  GuardedHttpClient(this._inner, this._guard);

  final http.Client _inner;
  final EgressGuard _guard;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    final decision = _guard.check(request.url);
    if (!decision.allowed) {
      return Future<http.StreamedResponse>.error(
        EgressBlockedException(decision.host),
      );
    }
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
