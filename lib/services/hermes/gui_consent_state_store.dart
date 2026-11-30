import 'dart:convert';
import 'dart:io';

import 'hermes_local_agent_api.dart' show hermesHomeDirectory;

/// Where the app records whether screen control is allowed, for the Hermes
/// plugin to read (#1187).
///
/// The Pistisai Hermes plugin reads this state on every tool call and blocks
/// other screenshot tools unless it says `allowed` (native computer-use is
/// always blocked, #1289). A
/// missing or unreadable state means blocked. The app never edits the user's
/// Hermes `config.yaml`.
abstract class GuiConsentStateStore {
  /// False when there is no state location (for example no local Hermes
  /// home). Consent cannot be enforced then, so it stays off.
  bool get available;

  /// True only when the state says screen control is allowed. A missing,
  /// unreadable or malformed state is false.
  Future<bool> readAllowed();

  /// Writes the state atomically. Throws when it cannot be written.
  Future<void> writeAllowed(bool allowed);
}

/// State file `<HERMES_HOME>/pistisai/screen-consent.json`:
/// `{"version": 1, "screen_control": true|false, "updated_at": "<utc>"}`.
///
/// The plugin treats anything other than the JSON boolean `true` as blocked.
class FileGuiConsentStateStore implements GuiConsentStateStore {
  FileGuiConsentStateStore({String? Function()? readHome})
      : _readHome = readHome ?? hermesHomeDirectory;

  static const String directoryName = 'pistisai';
  static const String fileName = 'screen-consent.json';

  final String? Function() _readHome;

  File? _file() {
    final home = _readHome();
    if (home == null || home.trim().isEmpty) return null;
    final sep = Platform.pathSeparator;
    return File('${home.trim()}$sep$directoryName$sep$fileName');
  }

  @override
  bool get available => _file() != null;

  @override
  Future<bool> readAllowed() async {
    final file = _file();
    if (file == null) return false;
    try {
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map && decoded['screen_control'] == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> writeAllowed(bool allowed) async {
    final file = _file();
    if (file == null) {
      throw const FileSystemException('no Hermes home for the consent state');
    }
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.$pid.tmp');
    try {
      await temp.writeAsString(
        jsonEncode(<String, Object>{
          'version': 1,
          'screen_control': allowed,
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
}
