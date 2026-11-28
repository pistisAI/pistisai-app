import 'dart:io';

import 'tailscale_address.dart';

const Duration _commandTimeout = Duration(seconds: 3);

/// `tailscale ip -4` first, then a local interface inside 100.64.0.0/10.
/// Every failure (missing binary, timeout, odd output) yields null.
Future<String?> detectLocalTailscaleAddress() async {
  try {
    final result =
        await Process.run('tailscale', <String>['ip', '-4']).timeout(
      _commandTimeout,
    );
    if (result.exitCode == 0) {
      final found = firstTailscaleAddress(result.stdout.toString());
      if (found != null) return found;
    }
  } catch (_) {
    // Fall through to the interface scan.
  }
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    ).timeout(_commandTimeout);
    for (final iface in interfaces) {
      for (final address in iface.addresses) {
        if (isTailscaleAddress(address.address)) return address.address;
      }
    }
  } catch (_) {}
  return null;
}
