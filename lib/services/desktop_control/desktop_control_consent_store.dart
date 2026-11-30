import 'dart:convert';
import 'dart:io';

/// What the person has allowed. Everything is off by default.
class DesktopConsent {
  const DesktopConsent({
    this.screenRead = false,
    this.uiTreeRead = false,
    this.inputControl = false,
    this.harnessShare = false,
  });

  static const DesktopConsent off = DesktopConsent();

  final bool screenRead;
  final bool uiTreeRead;
  final bool inputControl;

  /// Frames or UI text may be given to a harness (and its model provider).
  final bool harnessShare;

  /// `input_control` is valid only together with `screen_read`.
  bool get isValid => !inputControl || screenRead;

  DesktopConsent copyWith({
    bool? screenRead,
    bool? uiTreeRead,
    bool? inputControl,
    bool? harnessShare,
  }) =>
      DesktopConsent(
        screenRead: screenRead ?? this.screenRead,
        uiTreeRead: uiTreeRead ?? this.uiTreeRead,
        inputControl: inputControl ?? this.inputControl,
        harnessShare: harnessShare ?? this.harnessShare,
      );

  @override
  bool operator ==(Object other) =>
      other is DesktopConsent &&
      other.screenRead == screenRead &&
      other.uiTreeRead == uiTreeRead &&
      other.inputControl == inputControl &&
      other.harnessShare == harnessShare;

  @override
  int get hashCode =>
      Object.hash(screenRead, uiTreeRead, inputControl, harnessShare);
}

/// Source of truth for desktop-control consent.
abstract class DesktopControlConsentStore {
  /// A missing, unreadable, malformed, wrong-type or unknown-version state is
  /// [DesktopConsent.off].
  Future<DesktopConsent> read();

  /// Writes atomically and reads back. Throws when the state on disk is not
  /// what was written.
  Future<void> write(DesktopConsent consent);
}

/// `<app support>/desktop-control/consent.json`:
/// `{"version":1,"screen_read":b,"ui_tree_read":b,"input_control":b,
/// "harness_share":b,"updated_at":"UTC time"}`.
class FileDesktopControlConsentStore implements DesktopControlConsentStore {
  FileDesktopControlConsentStore(
      {required Future<String?> Function() supportDir})
      : _supportDir = supportDir;

  static const String directoryName = 'desktop-control';
  static const String fileName = 'consent.json';
  static const int version = 1;

  final Future<String?> Function() _supportDir;

  Future<File?> _file() async {
    try {
      final dir = await _supportDir();
      if (dir == null || dir.trim().isEmpty) return null;
      final sep = Platform.pathSeparator;
      return File('${dir.trim()}$sep$directoryName$sep$fileName');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<DesktopConsent> read() async {
    final file = await _file();
    if (file == null) return DesktopConsent.off;
    try {
      return parse(await file.readAsString());
    } catch (_) {
      return DesktopConsent.off;
    }
  }

  /// Strict parser, public for tests. Anything unexpected is off.
  static DesktopConsent parse(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) return DesktopConsent.off;
      if (decoded['version'] != version) return DesktopConsent.off;
      final values = <bool>[];
      for (final key in const <String>[
        'screen_read',
        'ui_tree_read',
        'input_control',
        'harness_share',
      ]) {
        final v = decoded[key];
        if (v is! bool) return DesktopConsent.off;
        values.add(v);
      }
      final consent = DesktopConsent(
        screenRead: values[0],
        uiTreeRead: values[1],
        inputControl: values[2],
        harnessShare: values[3],
      );
      return consent.isValid ? consent : DesktopConsent.off;
    } catch (_) {
      return DesktopConsent.off;
    }
  }

  @override
  Future<void> write(DesktopConsent consent) async {
    final file = await _file();
    if (file == null) {
      throw const FileSystemException('no app support directory for consent');
    }
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.$pid.tmp');
    try {
      await temp.writeAsString(
        jsonEncode(<String, Object>{
          'version': version,
          'screen_read': consent.screenRead,
          'ui_tree_read': consent.uiTreeRead,
          'input_control': consent.inputControl,
          'harness_share': consent.harnessShare,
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
    if (await read() != consent) {
      throw const FileSystemException('consent read-back did not match');
    }
  }
}
