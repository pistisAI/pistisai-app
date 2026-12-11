import 'tailscale_dns_name_stub.dart'
    if (dart.library.io) 'tailscale_dns_name_io.dart' as platform;

/// Resolves this device's own Tailscale MagicDNS name, or null when unknown.
typedef MagicDnsNameLookup = Future<String?> Function();

/// The platform lookup: the local `tailscale` command, then the local API.
/// Null on web and whenever nothing valid is found.
Future<String?> detectLocalMagicDnsName() =>
    platform.detectLocalMagicDnsName();

/// The MagicDNS name in a `tailscale status --json` payload, or null.
///
/// `Self.DNSName` is the fully qualified name (it carries a trailing dot);
/// payloads that omit it still carry the parts, so fall back to
/// `Self.HostName` plus the tailnet's MagicDNS suffix (#1569).
String? magicDnsNameFromStatus(Map<String, dynamic> json) {
  final self = json['Self'];
  if (self is! Map) return null;

  final dnsName = self['DNSName'];
  if (dnsName is String) {
    final trimmed = trimTrailingDot(dnsName);
    if (trimmed.isNotEmpty && trimmed != 'unknown') return trimmed;
  }

  final hostName = self['HostName'];
  final suffix = magicDnsSuffixFromStatus(json);
  if (hostName is String && suffix != null) {
    final host = hostName.trim();
    if (host.isNotEmpty && host != 'unknown') {
      // A hostname that is already fully qualified needs no suffix.
      if (host.contains('.')) return trimTrailingDot(host);
      return '$host.$suffix';
    }
  }
  return null;
}

/// The tailnet's MagicDNS suffix (`tailnet-name.ts.net`), or null.
///
/// It lives at the top level as `MagicDNSSuffix` and, on newer daemons, under
/// `CurrentTailnet`. `CurrentTailnet.Name` is the tailnet's display name (an
/// email on a personal tailnet), never the suffix, so it is not used here.
String? magicDnsSuffixFromStatus(Map<String, dynamic> json) {
  final currentTailnet = json['CurrentTailnet'];
  if (currentTailnet is Map) {
    final fromCurrent = currentTailnet['MagicDNSSuffix'];
    if (fromCurrent is String) {
      final trimmed = trimTrailingDot(fromCurrent);
      if (trimmed.isNotEmpty) return trimmed;
    }
  }
  final fromTopLevel = json['MagicDNSSuffix'];
  if (fromTopLevel is String) {
    final trimmed = trimTrailingDot(fromTopLevel);
    if (trimmed.isNotEmpty) return trimmed;
  }
  return null;
}

/// [value] trimmed, with one trailing dot removed (FQDN form -> hostname form).
String trimTrailingDot(String value) {
  final trimmed = value.trim();
  return trimmed.endsWith('.')
      ? trimmed.substring(0, trimmed.length - 1)
      : trimmed;
}
