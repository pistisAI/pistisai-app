import 'dart:convert';
import 'dart:io';

import 'hermes_local_agent_api.dart' show hermesHomeDirectory;

/// Where the app records whether the agent may modify its own skills, for the
/// Hermes plugin to read (#1205).
///
/// The Pistisai Hermes plugin blocks `skill_manage` unless this state says
/// `true`. A missing, unreadable or wrongly typed state means blocked.
abstract class SelfImprovementConsentStore {
  /// False when there is no state location (for example no local Hermes
  /// home). Consent cannot be enforced then, so it stays off.
  bool get available;

  /// True only when the state holds the JSON boolean `true`. A missing,
  /// unreadable or malformed state is false.
  Future<bool> readAllowed();

  /// Writes the state atomically. Throws when it cannot be written.
  Future<void> writeAllowed(bool allowed);
}

/// State file `<HERMES_HOME>/pistisai/self-improvement-consent.json`:
/// `{"version": 1, "self_improvement": true|false, "updated_at": "<utc>"}`.
class FileSelfImprovementConsentStore implements SelfImprovementConsentStore {
  FileSelfImprovementConsentStore({String? Function()? readHome})
      : _readHome = readHome ?? hermesHomeDirectory;

  static const String directoryName = 'pistisai';
  static const String fileName = 'self-improvement-consent.json';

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
      return decoded is Map && decoded['self_improvement'] == true;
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
          'self_improvement': allowed,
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
