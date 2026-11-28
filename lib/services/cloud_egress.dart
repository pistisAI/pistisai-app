import 'dart:io';

import 'package:dio/dio.dart';

/// Classifies a request as staying on this machine or the local network,
/// and decides whether a cloud call may proceed.
///
/// The Cloud services switch is the master consent. It is off by default.
/// Device registration, cloud storage, telemetry, billing and cloud model or
/// speech calls all require it. A loopback or private-network request (the
/// local Hermes runtime, Ollama, LM Studio, Tailscale) does not.
class CloudEgress {
  CloudEgress._();

  static const String blockedMessage =
      'Cloud services are off; nothing was sent.';

  /// True when [cloudAllowed] is present and returns true.
  /// A missing callback, a false result, or a thrown read all mean off.
  static Future<bool> consentAllows(
    Future<bool> Function()? cloudAllowed,
  ) async {
    final allowed = cloudAllowed;
    if (allowed == null) return false;
    try {
      return await allowed();
    } catch (_) {
      return false;
    }
  }

  /// Hosted billing, subscription and revenue calls.
  static bool isBillingPath(String path) {
    final value = path.toLowerCase();
    return value.contains('/payments') ||
        value.contains('/refund') ||
        value.contains('/subscription') ||
        value.contains('/reports/revenue');
  }

  /// Loopback, link-local, RFC1918, and the Tailscale CGNAT range.
  ///
  /// An empty host is not treated as local: a relative URL is only local
  /// once it is resolved against a local base.
  static bool isLocalUri(Uri uri) {
    if (uri.scheme == 'file' || uri.scheme == 'data') return true;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local')) {
      return true;
    }

    final address = InternetAddress.tryParse(host);
    if (address == null) return false;
    if (address.type == InternetAddressType.IPv4) {
      final bytes = address.rawAddress;
      final a = bytes[0];
      final b = bytes[1];
      if (a == 127 || a == 10 || a == 0) return true;
      if (a == 192 && b == 168) return true;
      if (a == 172 && b >= 16 && b <= 31) return true;
      if (a == 169 && b == 254) return true;
      // Tailscale and other CGNAT addresses (100.64.0.0/10).
      if (a == 100 && b >= 64 && b <= 127) return true;
      return false;
    }
    if (address.isLoopback) return true;
    final bytes = address.rawAddress;
    if (bytes.isEmpty) return false;
    // fe80::/10 link-local.
    if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return true;
    // fc00::/7 unique local.
    if ((bytes[0] & 0xfe) == 0xfc) return true;
    return false;
  }

  static DioException blocked(RequestOptions options) {
    return DioException(
      requestOptions: options,
      type: DioExceptionType.cancel,
      error: StateError(blockedMessage),
    );
  }
}
