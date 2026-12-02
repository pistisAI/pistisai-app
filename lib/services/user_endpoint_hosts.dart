import 'package:flutter/foundation.dart';

/// Hosts of endpoints the user configured themselves: the agent gateway URL,
/// the Hermes URL and the base URL of each provider they added (custom
/// OpenAI-compatible, Ollama, LM Studio). Feeds `EgressGuard.userHosts`
/// (#1347).
///
/// [call] is synchronous and only reads two in-memory sets, so it is safe on
/// the request path. The sets are filled by [replacePersisted] (a read of the
/// saved settings at startup) and by [remember] (the moment a setting or a
/// service is given a URL). A host is never removed mid-session; the saved
/// list is rebuilt from the settings on the next [replacePersisted].
///
/// Only host names are kept. No path, query, key or credential is stored.
/// Mailbox (IMAP/SMTP) hosts are not here: they are raw sockets handled by the
/// mail runtime, not HTTP requests, so the guard never sees them.
class UserEndpointHosts {
  UserEndpointHosts();

  /// Process-wide instance used by the locator and by settings services.
  static final UserEndpointHosts instance = UserEndpointHosts();

  Set<String> _persisted = const <String>{};
  final Set<String> _remembered = <String>{};
  Set<String>? _union;

  /// The current set of user-configured hosts, lower-cased. The returned set
  /// is read-only.
  Set<String> call() => _union ??= Set<String>.unmodifiable(
        <String>{..._persisted, ..._remembered},
      );

  /// Host of [url], lower-cased. Accepts `host`, `host:port` and full URLs.
  /// Null for an empty, unparsable or hostless value.
  static String? hostOf(String? url) {
    final raw = url?.trim() ?? '';
    if (raw.isEmpty) return null;
    var uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      uri = Uri.tryParse('http://$raw');
    }
    final host = uri?.host.toLowerCase() ?? '';
    return host.isEmpty ? null : host;
  }

  /// Adds the host of [url] for the rest of this session.
  void remember(String? url) {
    final host = hostOf(url);
    if (host == null || _remembered.contains(host)) return;
    _remembered.add(host);
    _union = null;
  }

  /// Replaces the saved-settings part with the hosts of [urls].
  void replacePersisted(Iterable<String?> urls) {
    _persisted = <String>{
      for (final url in urls)
        if (hostOf(url) != null) hostOf(url)!,
    };
    _union = null;
  }

  @visibleForTesting
  void clearForTest() {
    _persisted = const <String>{};
    _remembered.clear();
    _union = null;
  }
}
