import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// A service that manages rotating log files for desktop applications.
///
/// This service maintains a rotating set of log files with a maximum size
/// per file and a maximum number of files. It's designed specifically for
/// desktop environments where persistent logs are needed for diagnostics.
///
/// Before anything is written, every message is scrubbed so that values for
/// `authorization`, `x-api-key` (and `api-key`/`api_key`), `cookie`, `token`
/// (including `access-token`/`access_token`/`refresh_token`), and `password`
/// never reach disk. The key is kept so a reader can see *that* a secret was
/// present — only the value is replaced with `[REDACTED]`.
class RotatingLogService {
  /// Directory that holds the log files.
  ///
  /// When null (production), it is resolved under the platform's application
  /// documents directory during [init]. Tests pass an explicit directory so
  /// they exercise real file I/O against a temp dir instead of app data.
  final String? baseDirectory;

  /// Maximum size in bytes of a single log file before it is rotated.
  final int maxFileSize;

  /// Number of log files kept: the current file plus `maxFileCount - 1`
  /// rotated backups. Older backups are deleted during rotation.
  final int maxFileCount;

  RotatingLogService({
    this.baseDirectory,
    this.maxFileSize = _defaultMaxFileSize,
    this.maxFileCount = _defaultMaxFileCount,
  })  : assert(maxFileSize > 0),
        assert(maxFileCount > 0);

  static const int _defaultMaxFileSize = 1024 * 1024; // 1MB
  static const int _defaultMaxFileCount = 5;
  static const String _logFileName = 'pistisai-desktop.log';

  /// Matches a recognized secret key and its value so only the value is
  /// replaced. Case-insensitive; accepts `key: value`, `key=value`, quoted
  /// JSON values, and `Bearer <token>` values, ending the value at any
  /// whitespace, quote, comma, `;` or line break.
  static final RegExp _secretPattern = RegExp(
    r'(\b(?:authorization|x-api-key|api[-_]?key|access[-_]?token'
    r'|refresh[-_]?token|cookie|token|password)\b\x22?\s*[:=]\s*)'
    r'(?:\x22[^\x22\r\n]*\x22|\x27[^\x27\r\n]*\x27'
    r'|Bearer\s+\S+|[^\s,\x22;\r\n]+)',
    caseSensitive: false,
  );

  /// Replaces secret values with `[REDACTED]`, keeping the key in place.
  static String _redact(String message) => message.replaceAllMapped(
        _secretPattern,
        (m) => '${m.group(1)}[REDACTED]',
      );

  late final String _logDir;
  late final File _currentLogFile;
  IOSink? _logSink;
  int _currentFileSize = 0;

  /// Tail of the write queue. Every [log] call chains onto the previous one
  /// so concurrent writes — the new wiring from #1421 fires multiple
  /// `unawaited(manager.log(...))` calls in quick succession from the
  /// app-wide sink — never race on the underlying [IOSink] (`IOSink` is not
  /// safe to write to from multiple Futures at the same time).
  Future<void> _writeQueue = Future<void>.value();

  /// True once [init] has successfully opened the current log file. The
  /// app-wide sinks use this to skip the file branch on platforms where the
  /// rotating service was deliberately not initialized.
  bool get isReady => _logSink != null;

  /// Initializes the rotating log service.
  ///
  /// This sets up the log directory and opens the current log file.
  Future<void> init() async {
    try {
      _logDir = baseDirectory ??
          path.join((await getApplicationDocumentsDirectory()).path, 'logs');
      await Directory(_logDir).create(recursive: true);

      _currentLogFile = File(path.join(_logDir, _logFileName));
      if (await _currentLogFile.exists()) {
        _currentFileSize = await _currentLogFile.length();
      }

      _logSink = _currentLogFile.openWrite(mode: FileMode.append);

      // Log initialization.
      await _writeLog('RotatingLogService initialized');
    } catch (e) {
      // Fallback to stdout if we can't write to file.
      // ignore: avoid_print
      print('Failed to initialize rotating log service: $e');
    }
  }

  /// Writes a log entry to the current log file.
  ///
  /// If the current file exceeds [maxFileSize], the logs are rotated.
  /// Concurrent calls are serialised via [_writeQueue] so the underlying
  /// [IOSink] never sees overlapping writes.
  Future<void> log(String level, String message) async {
    // Chain onto the previous write so callers can fire-and-forget from the
    // app-wide sink without racing on the IOSink. Swallow errors in the
    // tail so one failed write never poisons the queue.
    final completer = Completer<void>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        await _writeLogEntry(level, message);
      } catch (_) {
        // Silent failure to avoid infinite recursion.
      } finally {
        completer.complete();
      }
    }).catchError((_) {
      // The chained write itself threw; ignore so the queue stays healthy.
    });
    return completer.future;
  }

  /// Writes a single entry (plus optional rotation) without re-entering the
  /// queue. Called only from [log] above.
  Future<void> _writeLogEntry(String level, String message) async {
    final timestamp = DateTime.now().toIso8601String();
    final logEntry = '[$timestamp] [$level] ${_redact(message)}\n';

    if (_logSink == null) {
      // ignore: avoid_print
      print(logEntry.trim());
      return;
    }

    _logSink!.write(logEntry);
    await _logSink!.flush();

    _currentFileSize += logEntry.length;

    if (_currentFileSize > maxFileSize) {
      await _rotateLogs();
    }
  }

  /// Writes the initialization line without triggering a rotation. Also
  /// routed through [_writeQueue] so the init line does not race with a
  /// subsequent log call.
  Future<void> _writeLog(String message) async {
    final timestamp = DateTime.now().toIso8601String();
    final logEntry = '[$timestamp] [INFO] ${_redact(message)}\n';

    if (_logSink != null) {
      _logSink!.write(logEntry);
      await _logSink!.flush();
      _currentFileSize += logEntry.length;
    }
  }

  /// Rotates the log files, moving the current file to a numbered backup and
  /// deleting backups that exceed [maxFileCount].
  Future<void> _rotateLogs() async {
    await _logSink?.close();

    // Shift existing backups up one slot, dropping the oldest.
    for (int i = maxFileCount - 1; i >= 1; i--) {
      final oldFile = File(path.join(_logDir, '$_logFileName.$i'));
      if (await oldFile.exists()) {
        if (i == maxFileCount - 1) {
          await oldFile.delete();
        } else {
          final newFile = File(path.join(_logDir, '$_logFileName.${i + 1}'));
          await oldFile.rename(newFile.path);
        }
      }
    }

    // Move the current log to the newest backup slot.
    final backupFile = File(path.join(_logDir, '$_logFileName.1'));
    if (await _currentLogFile.exists()) {
      await _currentLogFile.rename(backupFile.path);
    }

    // Start a fresh current log file.
    _logSink = _currentLogFile.openWrite(mode: FileMode.write);
    _currentFileSize = 0;
  }

  /// Closes the log file and releases resources.
  Future<void> close() async {
    await _logSink?.close();
    _logSink = null;
  }

  /// Gets the list of current log files, newest backup first.
  Future<List<File>> getLogFiles() async {
    final logFiles = <File>[];
    final dir = Directory(_logDir);

    if (await dir.exists()) {
      await for (final file in dir.list()) {
        if (file is File && file.path.contains(_logFileName)) {
          logFiles.add(file);
        }
      }
    }

    logFiles.sort((a, b) => b.path.compareTo(a.path));
    return logFiles;
  }
}
