/// Connection settings for one IMAP mailbox the user owns (#1124).
///
/// The host is whatever the person typed: their own mail server. The app
/// ships no default host and contacts none until the person connects an
/// account. TLS is required; plaintext is accepted only for a loopback host
/// (a bridge or test server on the same device).
library;

import 'dart:convert';

/// How the connection is protected.
enum ImapSecurity {
  /// TLS from the first byte (usually port 993).
  tls,

  /// Plaintext greeting, then an upgrade with STARTTLS before any login
  /// (usually port 143). The login is never sent before the upgrade.
  startTls,

  /// No encryption. Only valid for a loopback host.
  none,
}

/// Why settings were refused. Stable codes, never the credential.
enum ImapSettingsIssue {
  hostInvalid,
  portInvalid,
  usernameEmpty,
  passwordEmpty,
  plaintextNotAllowed,
}

/// True for `localhost`, `127.0.0.0/8` and `::1`: the device itself.
bool isLoopbackHost(String host) {
  var value = host.trim().toLowerCase();
  if (value.startsWith('[') && value.endsWith(']')) {
    value = value.substring(1, value.length - 1);
  }
  if (value == 'localhost' || value == '::1') return true;
  final parts = value.split('.');
  if (parts.length != 4) return false;
  final octets = <int>[];
  for (final part in parts) {
    if (!RegExp(r'^\d{1,3}$').hasMatch(part)) return false;
    final n = int.parse(part);
    if (n > 255) return false;
    octets.add(n);
  }
  return octets.first == 127;
}

class ImapConnectionSettings {
  final String host;
  final int port;
  final String username;
  final String password;
  final ImapSecurity security;

  const ImapConnectionSettings({
    required this.host,
    required this.port,
    required this.username,
    required this.password,
    this.security = ImapSecurity.tls,
  });

  /// The first problem with these settings, or null when they are usable.
  ImapSettingsIssue? get issue {
    final h = host.trim();
    final bracketed = h.startsWith('[') && h.endsWith(']');
    if (h.isEmpty ||
        h.contains(RegExp(r'[\s/@?#\\]')) ||
        (h.contains(':') && !bracketed)) {
      return ImapSettingsIssue.hostInvalid;
    }
    if (port < 1 || port > 65535) return ImapSettingsIssue.portInvalid;
    if (username.trim().isEmpty) return ImapSettingsIssue.usernameEmpty;
    if (password.isEmpty) return ImapSettingsIssue.passwordEmpty;
    if (security == ImapSecurity.none && !isLoopbackHost(h)) {
      return ImapSettingsIssue.plaintextNotAllowed;
    }
    return null;
  }

  bool get isValid => issue == null;

  /// The one string the credential vault keeps for the account.
  String toCredential() => jsonEncode({
    'host': host.trim(),
    'port': port,
    'username': username.trim(),
    'password': password,
    'security': security.name,
  });

  /// Null when [credential] is not a valid settings record.
  static ImapConnectionSettings? tryParse(String? credential) {
    if (credential == null) return null;
    try {
      final data = jsonDecode(credential);
      if (data is! Map) return null;
      final host = data['host'];
      final port = data['port'];
      final username = data['username'];
      final password = data['password'];
      final security = data['security'];
      if (host is! String ||
          port is! int ||
          username is! String ||
          password is! String ||
          security is! String) {
        return null;
      }
      final mode = ImapSecurity.values.where((s) => s.name == security);
      if (mode.isEmpty) return null;
      final settings = ImapConnectionSettings(
        host: host,
        port: port,
        username: username,
        password: password,
        security: mode.first,
      );
      return settings.isValid ? settings : null;
    } catch (_) {
      return null;
    }
  }

  /// Never prints the username or password.
  @override
  String toString() => 'ImapConnectionSettings($host:$port, ${security.name})';
}
