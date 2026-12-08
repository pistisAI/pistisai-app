import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../brand/brand.dart';
import '../brand/brand_config.dart';
import '../config/app_config.dart';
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
  EgressGuard({Set<String>? registeredHosts, this._userHosts, this.onDecision})
    : _registered = (registeredHosts ?? defaultRegisteredHosts())
          .map((h) => h.toLowerCase())
          .toSet();

  /// Third-party hosts the app itself may call. Mirrors the entries of the
  /// register that carry `"runtime_guard": true` and no `"brand_owned"`;
  /// `test/policy/egress-register.test.js` fails when the two drift apart.
  /// The brand's own hosts are not listed here: a white-label build must not
  /// carry upstream hosts, so they come from [brandHosts].
  ///
  /// The Hermes installer is a bash script under `scripts/hermes/`, not Dart
  /// code; its hosts (`hermes-agent.nousresearch.com`, `raw.githubusercontent.com`)
  /// are in the egress register with `runtime_guard: false` because the Dart
  /// guard does not see the requests it makes.
  static const Set<String> thirdPartyHosts = <String>{
    'api.github.com',
    'api.moonshot.cn',
    'generativelanguage.googleapis.com',
    'open.bigmodel.cn',
  };

  /// Hosts of the brand's own website, app, API, streaming proxy and
  /// Cloudflare Access team, read from the baked brand config.
  static Set<String> brandHosts([BrandConfig? brand]) {
    final b = brand ?? Brand.current;
    final hosts = <String>{};
    for (final url in [
      b.websiteUrl,
      b.appUrl,
      b.apiBaseUrl,
      b.streamingBaseUrl,
    ]) {
      final host = Uri.tryParse(url)?.host ?? '';
      if (host.isNotEmpty) hosts.add(host.toLowerCase());
    }
    for (final domain in [b.websiteDomain, b.accessTeamDomain]) {
      if (domain.isNotEmpty) hosts.add(domain.toLowerCase());
    }
    return hosts;
  }

  /// [thirdPartyHosts] plus the hosts of [brand] (the baked brand by default)
  /// plus the Cloudflare Access team host the build actually uses
  /// ([AppConfig.cloudflareAccessTeamDomain], which a
  /// `--dart-define=CF_ACCESS_TEAM_DOMAIN` can override). [accessTeamDomain]
  /// replaces that lookup, for tests.
  static Set<String> defaultRegisteredHosts([
    BrandConfig? brand,
    String? accessTeamDomain,
  ]) {
    final access = (accessTeamDomain ?? AppConfig.cloudflareAccessTeamDomain)
        .trim()
        .toLowerCase();
    return <String>{
      ...thirdPartyHosts,
      ...brandHosts(brand),
      if (access.isNotEmpty) access,
    };
  }

  /// Process-wide guard used by the shared client factories. Replace it in
  /// tests; wire [onDecision] to a ledger once one exists.
  static EgressGuard instance = EgressGuard(onDecision: _logRefusal);

  /// A guard that asks [instance] at request time. Long-lived clients (a Dio
  /// held in a field, a client built before the locator replaces [instance])
  /// use this one, so they always follow the current guard, its ledger and its
  /// user-configured hosts.
  static final EgressGuard live = _LiveEgressGuard();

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

  /// For clients that cannot take a wrapper (`dart:io` `HttpClient`): checks
  /// [uri] and throws [EgressBlockedException] when it is refused.
  void ensureAllowed(Uri uri) {
    final decision = check(uri);
    if (!decision.allowed) throw EgressBlockedException(decision.host);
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

/// Delegates every decision to [EgressGuard.instance]. See [EgressGuard.live].
class _LiveEgressGuard extends EgressGuard {
  _LiveEgressGuard() : super(registeredHosts: const <String>{});

  @override
  EgressDecision evaluate(Uri uri) => EgressGuard.instance.evaluate(uri);

  @override
  EgressDecision check(Uri uri) => EgressGuard.instance.check(uri);
}
