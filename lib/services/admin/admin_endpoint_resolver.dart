import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/services/egress_guard.dart';
import 'package:pistisai/services/hermes/hermes_endpoint_resolver.dart';

/// Client for the one-shot probes in this file; refuses hosts that are not
/// local, registered or user-configured (#1347).
final http.Client _egressHttp = EgressGuard.live.wrapClient();

/// Where the resolved admin endpoint came from. Diagnostic only.
enum AdminEndpointSource {
  /// Nothing answered anywhere; the app must degrade.
  none,

  /// The loopback default in [AppConfig.adminServerUrlDesktop] answered.
  loopback,

  /// The URL the shipped Hermes discovery already resolved (the same URL
  /// ProviderDiscovery logs as `Found Hermes Agent at <url>`) also
  /// answered the admin probe.
  hermesDiscovered,
}

/// Outcome of looking for the local admin endpoint.
///
/// The admin service is optional: the app boots clean even when nothing
/// answers anywhere. [url] is null on the unreachable path; [isReachable]
/// distinguishes "nothing is up" from "we have a base URL".
@immutable
class AdminEndpointResolution {
  const AdminEndpointResolution({
    required this.url,
    required this.isReachable,
    required this.source,
  });

  /// Resolved base URL (no trailing slash, no path), or null when no
  /// candidate answered.
  final String? url;

  /// True when [url] answered the probe with a status that suggests the
  /// admin service itself (200, 401, 403). False when every candidate
  /// either refused the connection or returned a 404 (a server is there
  /// but it is not the admin service — e.g. Hermes itself, a tailscale
  /// proxy).
  final bool isReachable;

  /// Source of the resolved URL; [AdminEndpointSource.none] when unreachable.
  final AdminEndpointSource source;

  /// Singleton unreachable result; helpers can reuse this when no probe
  /// answered.
  static const AdminEndpointResolution unreachable = AdminEndpointResolution(
    url: null,
    isReachable: false,
    source: AdminEndpointSource.none,
  );

  @override
  String toString() =>
      'AdminEndpointResolution(url: $url, isReachable: $isReachable, '
      'source: ${source.name})';
}

/// Returns an HTTP status code, or null when the request fails.
typedef AdminEndpointProbe = Future<int?> Function(Uri uri);

/// The path the resolver probes to confirm an admin service is at the URL.
/// A 200/401/403 here is treated as "admin service"; a 404 (server is up
/// but not the admin) or any network error falls through.
const String _adminProbePath = '/api/admin/subagents';

/// Probe order is the loopback default first, then the URL the shipped
/// Hermes discovery already resolved. Whichever answers first wins; on no
/// response the resolution is [AdminEndpointResolution.unreachable].
///
/// #1580 — the admin service co-hosts the app or runs beside Hermes; the
/// shipped [HermesEndpointResolver] is the only discovery mechanism, so this
/// resolver reuses it instead of duplicating the probe logic.
class AdminEndpointResolver {
  AdminEndpointResolver({
    HermesEndpointResolver? hermesResolver,
    AdminEndpointProbe? probe,
    this._probePath = _adminProbePath,
  })  : _hermesResolver = hermesResolver ?? HermesEndpointResolver(),
        _probe = probe ?? probeAdminEndpoint;

  final HermesEndpointResolver _hermesResolver;
  final AdminEndpointProbe _probe;
  final String _probePath;

  /// Find an admin endpoint that responds to a probe.
  ///
  /// Candidates (in order):
  /// 1. [AppConfig.adminServerUrlDesktop] — the existing loopback default.
  /// 2. The URL [HermesEndpointResolver.resolve] returns for the Hermes agent
  ///    runtime (the one ProviderDiscovery logs at startup).
  ///
  /// A candidate is reachable only when it returns 200/401/403 to the
  /// probe; 404 (a server is there but not the admin) falls through.
  /// On no reachable candidate, returns
  /// [AdminEndpointResolution.unreachable].
  Future<AdminEndpointResolution> resolve() async {
    final loopback = AppConfig.adminServerUrlDesktop;
    if (await _isAdminAt(loopback)) {
      return AdminEndpointResolution(
        url: loopback,
        isReachable: true,
        source: AdminEndpointSource.loopback,
      );
    }

    try {
      final hermes = await _hermesResolver.resolve();
      if (hermes.isAgentApi && await _isAdminAt(hermes.url)) {
        return AdminEndpointResolution(
          url: hermes.url,
          isReachable: true,
          source: AdminEndpointSource.hermesDiscovered,
        );
      }
    } catch (e) {
      debugPrint('[AdminEndpoint] Hermes resolution failed: $e');
    }

    return AdminEndpointResolution.unreachable;
  }

  Future<bool> _isAdminAt(String base) async {
    final status = await _probe(Uri.parse('$base$_probePath'));
    // 200 (admin service answered), 401/403 (admin service with auth
    // required): admin service is there.
    if (status == 200 || status == 401 || status == 403) {
      return true;
    }
    // 404 (server there but not admin) or network error: not admin.
    return false;
  }
}

/// GET [uri] with a short timeout and return the status code, or null on
/// any network failure (connection refused, DNS failure, timeout).
Future<int?> probeAdminEndpoint(Uri uri) async {
  try {
    final response =
        await _egressHttp.get(uri).timeout(const Duration(seconds: 2));
    return response.statusCode;
  } catch (_) {
    return null;
  }
}
