import 'package:http/http.dart' as http;

import '../egress_guard.dart';
import '../hermes/hermes_endpoint_resolver.dart' show discoverWindowsHermesServePorts;

/// Client for the one-shot probes in this file; refuses hosts that are not
/// local, registered or user-configured (#1347).
final http.Client _egressHttp = EgressGuard.live.wrapClient();

/// Result kind for an admin endpoint probe.
enum AdminEndpointKind {
  /// Admin service answered on the probed URL.
  available,

  /// No admin service answered on any candidate URL.
  unavailable,
}

/// Resolution of the local admin endpoint (#1580).
///
/// Probe order:
///   1. Loopback 8080 — the original hardcoded admin endpoint, kept first
///      so existing single-process deployments keep working unchanged.
///   2. The Hermes agent URL the app already discovered (passed via
///      [resolve] as `hermesUrl`), when one is reachable. The Hermes agent
///      process is what co-resident deployments rely on for admin routes
///      when no separate admin service runs.
///   3. Any live `hermes serve` ports from
///      [discoverWindowsHermesServePorts] (Windows-only).
///
/// A 200/204 response from `GET /api/health` is the only thing that counts
/// as the admin service; 401/403 are also accepted because the live Hermes
/// agent serves its admin routes behind auth.
class AdminEndpointResolution {
  const AdminEndpointResolution({
    required this.kind,
    required this.url,
    required this.reason,
  });

  /// Whether the resolver found a URL the admin service is listening on.
  final AdminEndpointKind kind;

  /// Resolved admin base URL (e.g. `http://127.0.0.1:8642`), or the
  /// configured default when nothing answered.
  final String url;

  /// Human-readable reason used in logs and the unavailable UI state.
  final String reason;

  bool get isAvailable => kind == AdminEndpointKind.available;
}

/// Performs a single `GET [uri]` and returns the status code, or null when
/// the request failed (timeout, refused, DNS).
typedef AdminHttpProbe = Future<int?> Function(Uri uri);

/// Returns listen ports for local `hermes serve` processes, or empty for
/// non-Windows platforms.
typedef AdminServePortLookup = Future<List<int>> Function();

/// Resolves the URL the app should use for admin API calls.
///
/// The resolver owns the probe order. Callers should keep the result on a
/// cache they own — calling [resolve] on every admin request would re-scan
/// the loopback on every keystroke.
class AdminEndpointResolver {
  AdminEndpointResolver({
    AdminHttpProbe? probe,
    AdminServePortLookup? listServePorts,
  })  : _probe = probe ?? probeAdminEndpoint,
        _listServePorts = listServePorts ?? discoverWindowsHermesServePorts;

  final AdminHttpProbe _probe;
  final AdminServePortLookup _listServePorts;

  /// Find an admin endpoint that responds to [probe].
  ///
  /// [defaultBaseUrl] is the URL the app uses as a last-resort fallback
  /// when nothing answered; pass `AppConfig.adminServerUrlDesktop` so the
  /// returned resolution always has a usable `url`. [hermesUrl] is the
  /// already-resolved Hermes agent URL the rest of the app discovered.
  Future<AdminEndpointResolution> resolve({
    required String defaultBaseUrl,
    String? hermesUrl,
  }) async {
    final candidates = <String>[];

    // Loopback 8080 first — legacy single-process deployments.
    candidates.add('http://127.0.0.1:8080');

    // Then the Hermes agent URL the app already discovered. Skip when it
    // is empty or duplicates the loopback candidate.
    final hermesBase = _normalize(hermesUrl);
    if (hermesBase != null && !candidates.contains(hermesBase)) {
      candidates.add(hermesBase);
    }

    // Then any live `hermes serve` ports on Windows.
    for (final port in await _listServePorts()) {
      if (port <= 0 || port > 65535) continue;
      final candidate = 'http://127.0.0.1:$port';
      if (!candidates.contains(candidate)) {
        candidates.add(candidate);
      }
    }

    for (final base in candidates) {
      if (await _isAdminService(base)) {
        return AdminEndpointResolution(
          kind: AdminEndpointKind.available,
          url: base,
          reason: 'admin service answered on $base',
        );
      }
    }

    return AdminEndpointResolution(
      kind: AdminEndpointKind.unavailable,
      url: defaultBaseUrl,
      reason: 'no admin service answered on ${candidates.join(', ')}',
    );
  }

  /// True when [base] answers the admin probe.
  ///
  /// Probes `/api/health` because that is the path the admin service
  /// exposes unauthenticated. A 401/403 is also accepted because a Hermes
  /// agent that serves admin routes behind auth still counts as
  /// available — the routes themselves are reachable.
  Future<bool> _isAdminService(String base) async {
    final status = await _probe(Uri.parse('$base/api/health'));
    if (status == 200 || status == 204) return true;
    if (status == 401 || status == 403) return true;
    return false;
  }

  String? _normalize(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    final portSuffix = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portSuffix';
  }
}

/// GET [uri] and return the status code, or null on failure.
Future<int?> probeAdminEndpoint(Uri uri) async {
  try {
    final response =
        await _egressHttp.get(uri).timeout(const Duration(seconds: 2));
    return response.statusCode;
  } catch (_) {
    return null;
  }
}
