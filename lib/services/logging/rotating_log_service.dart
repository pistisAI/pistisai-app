import 'dart:io';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// A service that manages rotating log files for desktop applications.
///
/// This service maintains a rotating set of log files with a maximum size
/// per file and a maximum number of files. It's designed specifically for
/// desktop environments where persistent logs are needed for diagnostics.
class RotatingLogService {
  static final RotatingLogService _instance = RotatingLogService._internal();

  factory RotatingLogService() => _instance;

  RotatingLogService._internal();

  static const int _maxFileSize = 1024 * 1024; // 1MB
  static const int _maxFileCount = 5;
  static const String _logFileName = 'pistisai-desktop.log';

  late final String _logDir;
  late final File _currentLogFile;
  IOSink? _logSink;
  int _currentFileSize = 0;

  /// Initializes the rotating log service.
  ///
  /// This sets up the log directory and opens the current log file.
  Future<void> init() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      _logDir = path.join(appDir.path, 'logs');
      await Directory(_logDir).create(recursive: true);

      _currentLogFile = File(path.join(_logDir, _logFileName));
      if (await _currentLogFile.exists()) {
        _currentFileSize = await _currentLogFile.length();
      }

      _logSink = _currentLogFile.openWrite(mode: FileMode.append);
      
      // Log initialization
      await _writeLog('RotatingLogService initialized');
    } catch (e) {
      // Fallback to stdout if we can't write to file
      // ignore: avoid_print
      print('Failed to initialize rotating log service: $e');
    }
  }

  /// Writes a log entry to the current log file.
  ///
  /// If the current file exceeds the maximum size, it rotates the logs.
  Future<void> log(String level, String message) async {
    try {
      final timestamp = DateTime.now().toIso8601String();
      final logEntry = '[$timestamp] [$level] $message\n';
      
      if (_logSink == null) {
        // ignore: avoid_print
        print(logEntry.trim());
        return;
      }

      _logSink!.write(logEntry);
      await _logSink!.flush();
      
      _currentFileSize += logEntry.length;
      
      if (_currentFileSize > _maxFileSize) {
        await _rotateLogs();
      }
    } catch (e) {
      // Silent failure to avoid infinite recursion
    }
  }

  /// Writes a log entry to the current log file during initialization.
  Future<void> _writeLog(String message) async {
    try {
      final timestamp = DateTime.now().toIso8601String();
      final logEntry = '[$timestamp] [INFO] $message\n';
      
      if (_logSink != null) {
        _logSink!.write(logEntry);
        await _logSink!.flush();
        _currentFileSize += logEntry.length;
      }
    } catch (e) {
      // Silent failure to avoid infinite recursion
    }
  }

  /// Rotates the log files.
  ///
  /// This moves the current log file to a numbered backup and creates a new
  /// empty log file. Old backups beyond the maximum count are deleted.
  Future<void> _rotateLogs() async {
    await _logSink?.close();
    
    // Rotate existing files
    for (int i = _maxFileCount - 1; i >= 1; i--) {
      final oldFile = File(path.join(_logDir, '$_logFileName.$i'));
      if (await oldFile.exists()) {
        if (i == _maxFileCount - 1) {
          await oldFile.delete();
        } else {
          final newFile = File(path.join(_logDir, '$_logFileName.${i + 1}'));
          await oldFile.rename(newFile.path);
        }
      }
    }
    
    // Move current log to .1
    final backupFile = File(path.join(_logDir, '$_logFileName.1'));
    if (await _currentLogFile.exists()) {
      await _currentLogFile.rename(backupFile.path);
    }
    
    // Create new log file
    _logSink = _currentLogFile.openWrite(mode: FileMode.write);
    _currentFileSize = 0;
  }

  /// Closes the log file and releases resources.
  Future<void> close() async {
    await _logSink?.close();
    _logSink = null;
  }

  /// Gets the list of current log files.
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