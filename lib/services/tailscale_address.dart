import 'tailscale_address_stub.dart'
    if (dart.library.io) 'tailscale_address_io.dart' as platform;

/// Finds this device's own Tailscale IPv4 address, or null when there is none.
typedef TailscaleAddressLookup = Future<String?> Function();

/// The platform lookup: the local `tailscale` command, then the local network
/// interfaces. Null on web and whenever nothing valid is found.
Future<String?> detectLocalTailscaleAddress() =>
    platform.detectLocalTailscaleAddress();

/// True when [value] is a dotted IPv4 address inside 100.64.0.0/10, the range
/// Tailscale assigns. Mirrors the check api-backend applies at registration.
bool isTailscaleAddress(String? value) {
  if (value == null) return false;
  final parts = value.split('.');
  if (parts.length != 4) return false;
  final octets = <int>[];
  for (final part in parts) {
    if (!RegExp(r'^\d{1,3}$').hasMatch(part)) return false;
    final n = int.parse(part);
    if (n > 255) return false;
    octets.add(n);
  }
  return octets[0] == 100 && octets[1] >= 64 && octets[1] <= 127;
}

/// The first valid Tailscale address in [text] (one address per line), or null.
String? firstTailscaleAddress(String text) {
  for (final line in text.split('\n')) {
    final candidate = line.trim();
    if (isTailscaleAddress(candidate)) return candidate;
  }
  return null;
}
