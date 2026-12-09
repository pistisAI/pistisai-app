import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pistisai/services/hermes/hermes_local_agent_api.dart'
    show hermesHomeDirectory;

/// Where the dedicated bridge tokens live, for the harness bridge (#1289).
///
/// One token per registered client. Each client has a stable, caller-chosen
/// `name` that the bridge puts in the approval card and the audit row. The
/// caller cannot set that name from a header — the header is read but never
/// used as identity, so a loopback process cannot present itself as another
/// client (#1534).
///
/// The first registered client is the Pistisai Hermes plugin; its token is
/// what the plugin reads from the file (and what the bridge writes under the
/// top-level `token` field for the plugin's existing reader).
abstract class DesktopBridgeTokenStore {
  /// False when there is nowhere to write the tokens (for example no local
  /// Hermes home). Then there is no bridge: every call is refused.
  bool get available;

  /// The client registered for [presentedToken], or null when the token is
  /// unknown, revoked, or otherwise invalid. The result is the source of
  /// truth for the requester name — never the request header.
  Future<DesktopBridgeClient?> lookupClient(String presentedToken);

  /// Makes sure the plugin is registered and that the stored base [url] is
  /// current. An existing valid registration is kept. Throws when it cannot
  /// write. Returns the plugin's token (the top-level `token` in the file).
  Future<String?> provision({required String url});

  /// Replaces every registered client with a fresh plugin-only registration.
  /// Every other client's token stops working at once. Throws when it cannot
  /// write.
  Future<void> rotate({required String url});

  /// Adds a new registered client and returns the issued token. [name] must
  /// match the registered-client name pattern. Throws when [name] is not a
  /// valid client name or when the file cannot be written.
  Future<DesktopBridgeClient> registerClient({
    required String name,
    required String url,
  });

  /// Removes the client whose token is [token]. The token stops working at
  /// once. The plugin's own registration is never removed: removing the last
  /// client re-creates a fresh plugin registration so the bridge still works.
  Future<void> revokeClient({required String token, required String url});
}

/// A client registered to call the harness bridge. Its [token] is the
/// bearer; its [name] is the stable requester name in the approval card
/// and the audit row.
class DesktopBridgeClient {
  const DesktopBridgeClient({required this.token, required this.name});

  final String token;
  final String name;
}

/// `<HERMES_HOME>/pistisai/desktop-bridge.json`:
///
/// ```json
/// {
///   "version": 2,
///   "url": "http://127.0.0.1:<port>",
///   "token": "<plugin-token>",
///   "clients": [{"token": "<plugin-token>", "name": "hermes"}],
///   "updated_at": "UTC"
/// }
/// ```
///
/// The top-level `token` is kept so the Pistisai Hermes plugin can keep
/// reading its token the same way it reads version 1 files; it always
/// mirrors the plugin client's token.
///
/// Written atomically, owner-only (mode 0600) on POSIX systems. On Windows
/// the file inherits the access list of the user's profile folder; no
/// stricter ACL is set. Any process running as the same user can read it,
/// which is the same threat model as the Hermes `.env` and the consent file.
///
/// A version 1 file (single top-level `token`, no `clients`) is read as if
/// it held one client named [pluginClientName] with that token; the next
/// write saves it as version 2.
class FileDesktopBridgeTokenStore implements DesktopBridgeTokenStore {
  FileDesktopBridgeTokenStore({String? Function()? readHome})
    : _readHome = readHome ?? hermesHomeDirectory;

  static const String directoryName = 'pistisai';
  static const String fileName = 'desktop-bridge.json';

  /// The plugin is always registered with this name. The token the file
  /// exposes at the top level is the plugin's.
  static const String pluginClientName = 'hermes';

  /// A stored token shorter than this is replaced, never trusted.
  static const int minTokenLength = 32;

  /// The name pattern the bridge accepts as a stable, registered client
  /// name. A name that does not match is rejected at registration time.
  static final RegExp clientNamePattern = RegExp(
    r'^[a-z0-9][a-z0-9_-]{0,31}$',
  );

  final String? Function() _readHome;

  File? _file() {
    final home = _readHome();
    if (home == null || home.trim().isEmpty) return null;
    final sep = Platform.pathSeparator;
    return File('${home.trim()}$sep$directoryName$sep$fileName');
  }

  @override
  bool get available => _file() != null;

  static String generateToken() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static bool _looksLikeToken(Object? raw) =>
      raw is String && raw.length >= minTokenLength;

  /// Reads the file and returns the registered clients plus the URL the
  /// plugin should call. A version 1 file (no `clients` list) is migrated
  /// to a single client named [pluginClientName].
  Future<({String url, List<DesktopBridgeClient> clients})?> _readState() async {
    final file = _file();
    if (file == null) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final version = decoded['version'];
    final url = decoded['url'];
    if (version != 2 && version != 1) return null;
    if (url is! String) return null;

    final raw = decoded['clients'];
    if (raw is List) {
      final clients = <DesktopBridgeClient>[];
      for (final entry in raw) {
        if (entry is! Map<String, dynamic>) continue;
        final token = entry['token'];
        final name = entry['name'];
        if (!_looksLikeToken(token)) continue;
        if (name is! String || !clientNamePattern.hasMatch(name)) continue;
        clients.add(
          DesktopBridgeClient(token: token as String, name: name),
        );
      }
      if (clients.isNotEmpty) {
        return (url: url, clients: clients);
      }
    }
    // Version 1 fallback: a single top-level `token`, no list. The token
    // there is the plugin's; the client name is the default.
    final token = decoded['token'];
    if (!_looksLikeToken(token)) return null;
    return (
      url: url,
      clients: <DesktopBridgeClient>[
        DesktopBridgeClient(token: token as String, name: pluginClientName),
      ],
    );
  }

  @override
  Future<DesktopBridgeClient?> lookupClient(String presentedToken) async {
    if (!_looksLikeToken(presentedToken)) return null;
    final state = await _readState();
    if (state == null) return null;
    for (final c in state.clients) {
      if (constantTimeEqualsString(c.token, presentedToken)) return c;
    }
    return null;
  }

  @override
  Future<String?> provision({required String url}) async {
    final state = await _readState();
    if (state != null) {
      // Always keep the plugin's token. If the URL moved (different port,
      // host), rewrite the file with the new URL but the same plugin
      // token, plus any other clients.
      String? existingPluginToken;
      final otherClients = <DesktopBridgeClient>[];
      for (final c in state.clients) {
        if (c.name == pluginClientName) {
          existingPluginToken = c.token;
        } else {
          otherClients.add(c);
        }
      }
      if (existingPluginToken != null) {
        if (state.url != url) {
          await _write(
            url: url,
            clients: <DesktopBridgeClient>[
              DesktopBridgeClient(
                token: existingPluginToken,
                name: pluginClientName,
              ),
              ...otherClients,
            ],
          );
        }
        return existingPluginToken;
      }
    }
    // No state, or state with no plugin client: fresh provisioning.
    final pluginToken = generateToken();
    final kept = <DesktopBridgeClient>[
      DesktopBridgeClient(token: pluginToken, name: pluginClientName),
      if (state != null)
        for (final c in state.clients)
          if (c.name != pluginClientName) c,
    ];
    await _write(url: url, clients: kept);
    return pluginToken;
  }

  @override
  Future<void> rotate({required String url}) =>
      _write(
        url: url,
        clients: <DesktopBridgeClient>[
          DesktopBridgeClient(
            token: generateToken(),
            name: pluginClientName,
          ),
        ],
      );

  @override
  Future<DesktopBridgeClient> registerClient({
    required String name,
    required String url,
  }) async {
    if (!clientNamePattern.hasMatch(name)) {
      throw ArgumentError.value(
        name,
        'name',
        'does not match the registered-client name pattern',
      );
    }
    final state = await _readState();
    final kept = <DesktopBridgeClient>[];
    if (state != null) {
      for (final c in state.clients) {
        if (c.name != name) kept.add(c);
      }
    }
    final newClient = DesktopBridgeClient(token: generateToken(), name: name);
    kept.add(newClient);
    await _write(url: url, clients: kept);
    return newClient;
  }

  @override
  Future<void> revokeClient({required String token, required String url}) async {
    final state = await _readState();
    if (state == null) return;
    final kept = <DesktopBridgeClient>[
      for (final c in state.clients)
        if (c.token != token) c,
    ];
    if (kept.length == state.clients.length) return;
    if (kept.isEmpty) {
      // The plugin (the only always-present client) must stay registered.
      kept.add(
        DesktopBridgeClient(
          token: generateToken(),
          name: pluginClientName,
        ),
      );
    }
    await _write(url: url, clients: kept);
  }

  Future<void> _write({
    required String url,
    required List<DesktopBridgeClient> clients,
  }) async {
    final file = _file();
    if (file == null) {
      throw const FileSystemException('no Hermes home for the bridge token');
    }
    if (clients.isEmpty) {
      throw StateError('bridge token file must hold at least one client');
    }
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.$pid.tmp');
    try {
      if (await temp.exists()) await temp.delete();
      await temp.create();
      // Owner-only before the secret is written, so it is never readable by
      // other users, even briefly. Rename keeps the mode.
      await _restrictOwnerOnly(temp);
      await temp.writeAsString(
        jsonEncode(<String, Object?>{
          'version': 2,
          'url': url,
          // Mirror the plugin's token at the top level for the plugin's
          // existing reader. Other clients live only in [clients].
          'token': _pluginToken(clients),
          'clients': <Map<String, Object?>>[
            for (final c in clients)
              <String, Object?>{'token': c.token, 'name': c.name},
          ],
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }),
        flush: true,
      );
      await temp.rename(file.path);
    } catch (_) {
      if (await temp.exists()) {
        try {
          await temp.delete();
        } catch (_) {
          // The write error matters more than the leftover temp file.
        }
      }
      rethrow;
    }
  }

  static String _pluginToken(List<DesktopBridgeClient> clients) {
    for (final c in clients) {
      if (c.name == pluginClientName) return c.token;
    }
    return clients.first.token;
  }

  /// Mode 0600 on POSIX. Throws when it cannot be applied, so a secret is
  /// never written to a file other users may read. No-op on Windows.
  static Future<void> _restrictOwnerOnly(File file) async {
    if (Platform.isWindows) return;
    final result = await Process.run('chmod', <String>['600', file.path]);
    if (result.exitCode != 0) {
      throw FileSystemException(
        'could not make the bridge token file owner-only',
        file.path,
      );
    }
  }
}

/// Compares without stopping at the first differing byte. Used by
/// [FileDesktopBridgeTokenStore.lookupClient] to compare presented tokens
/// against stored tokens.
bool constantTimeEqualsString(String a, String b) {
  if (a.length != b.length) return false;
  final x = utf8.encode(a);
  final y = utf8.encode(b);
  var diff = 0;
  for (var i = 0; i < x.length; i++) {
    diff |= x[i] ^ y[i];
  }
  return diff == 0;
}
