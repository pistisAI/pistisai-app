import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pistisai/services/hermes/hermes_local_agent_api.dart'
    show hermesHomeDirectory;

/// Where the dedicated bridge token lives, for the harness bridge (#1289).
///
/// The token is separate from the router's hub token. The Pistisai Hermes
/// plugin reads it to call the loopback desktop-control routes; nothing else
/// is given it. It is never logged.
abstract class DesktopBridgeTokenStore {
  /// False when there is nowhere to write the token (for example no local
  /// Hermes home). Then there is no bridge: every call is refused.
  bool get available;

  /// The current token, or null when none is stored or it cannot be read.
  Future<String?> readToken();

  /// Makes sure a valid token is stored and that the stored base [url] is
  /// current. An existing valid token is kept. Throws when it cannot write.
  Future<void> provision({required String url});

  /// Replaces the token with a fresh one. The token is only ever read back
  /// from the store. Throws when it cannot write.
  Future<void> rotate({required String url});
}

/// `<HERMES_HOME>/pistisai/desktop-bridge.json`:
/// `{"version":1,"url":"http://127.0.0.1:<port>","token":"...","updated_at":"UTC"}`.
///
/// Written atomically, owner-only (mode 0600) on POSIX systems. On Windows
/// the file inherits the access list of the user's profile folder; no
/// stricter ACL is set. Any process running as the same user can read it,
/// which is the same threat model as the Hermes `.env` and the consent file.
class FileDesktopBridgeTokenStore implements DesktopBridgeTokenStore {
  FileDesktopBridgeTokenStore({String? Function()? readHome})
    : _readHome = readHome ?? hermesHomeDirectory;

  static const String directoryName = 'pistisai';
  static const String fileName = 'desktop-bridge.json';
  static const int version = 1;

  /// A stored token shorter than this is replaced, never trusted.
  static const int minTokenLength = 32;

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

  Future<Map<String, dynamic>?> _readState() async {
    final file = _file();
    if (file == null) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['version'] != version) return null;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readToken() async {
    final state = await _readState();
    final token = state?['token'];
    if (token is! String || token.length < minTokenLength) return null;
    return token;
  }

  @override
  Future<void> provision({required String url}) async {
    final state = await _readState();
    final token = state?['token'];
    if (token is String &&
        token.length >= minTokenLength &&
        state?['url'] == url) {
      return;
    }
    await _write(
      token: token is String && token.length >= minTokenLength
          ? token
          : generateToken(),
      url: url,
    );
  }

  @override
  Future<void> rotate({required String url}) =>
      _write(token: generateToken(), url: url);

  Future<void> _write({required String token, required String url}) async {
    final file = _file();
    if (file == null) {
      throw const FileSystemException('no Hermes home for the bridge token');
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
        jsonEncode(<String, Object>{
          'version': version,
          'url': url,
          'token': token,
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
