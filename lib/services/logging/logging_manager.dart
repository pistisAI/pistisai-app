import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:pistisai/services/logging/rotating_log_service.dart';

/// Centralized logging manager that handles both console and file logging.
///
/// On desktop platforms, this integrates with the RotatingLogService to
/// maintain persistent logs. On other platforms, it falls back to standard
/// console logging.
class LoggingManager {
  static final LoggingManager _instance = LoggingManager._internal();

  factory LoggingManager() => _instance;

  LoggingManager._internal()
      : _rotatingLogService = RotatingLogService();

  /// Test-only constructor: wire the manager to a pre-built rotating service
  /// (typically pointing at a temp directory) so tests exercise real file I/O
  /// without going through `path_provider`.
  @visibleForTesting
  LoggingManager.withRotatingService(RotatingLogService rotatingLogService)
      : _rotatingLogService = rotatingLogService;

  /// Test-only factory entry point so tests can build a manager against a
  /// temp directory without needing a `LoggingManager.withRotatingService`
  /// reference at the call site.
  @visibleForTesting
  static LoggingManager buildForTest(RotatingLogService rotatingLogService) =>
      LoggingManager.withRotatingService(rotatingLogService);

  final RotatingLogService _rotatingLogService;

  /// Test-only accessor: returns the rotating service this manager forwards
  /// writes to. Lets tests confirm the wiring targets the temp-dir service
  /// they built instead of the production singleton.
  @visibleForTesting
  RotatingLogService get rotatingLogServiceForTesting => _rotatingLogService;

  /// True when the underlying rotating service is initialized and accepting
  /// writes on a real desktop build. The `appLogger` sink uses this to bail
  /// out on web/mobile and on tests where no manager was attached yet.
  bool get isFileLoggingActive => _rotatingLogService.isReady;

  /// Initializes the logging manager and underlying services.
  Future<void> init() async {
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.init();
    }
  }

  /// Generic entry point used by the app-wide `LogOutput` sink — accepts the
  /// level as a string so the sink does not have to know the per-level method
  /// names. Mirrors the per-level helpers below for callers that already know
  /// the level string.
  Future<void> log(String level, String message) async {
    // ignore: avoid_print
    print('[$level] $message');

    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.log(level, message);
    }
  }

  /// Logs a debug message.
  Future<void> debug(String message) async {
    if (kDebugMode) {
      // ignore: avoid_print
      print('[DEBUG] $message');
    }
    
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.log('DEBUG', message);
    }
  }

  /// Logs an info message.
  Future<void> info(String message) async {
    // ignore: avoid_print
    print('[INFO] $message');
    
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.log('INFO', message);
    }
  }

  /// Logs a warning message.
  Future<void> warning(String message) async {
    // ignore: avoid_print
    print('[WARNING] $message');
    
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.log('WARNING', message);
    }
  }

  /// Logs an error message.
  Future<void> error(String message, [Object? error, StackTrace? stackTrace]) async {
    // ignore: avoid_print
    print('[ERROR] $message');
    if (error != null) {
      // ignore: avoid_print
      print('Error: $error');
    }
    if (stackTrace != null) {
      // ignore: avoid_print
      print(stackTrace);
    }
    
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      final buffer = StringBuffer();
      buffer.writeln(message);
      if (error != null) buffer.writeln('Error: $error');
      if (stackTrace != null) buffer.writeln(stackTrace);
      await _rotatingLogService.log('ERROR', buffer.toString());
    }
  }

  /// Closes the logging manager and underlying services.
  Future<void> close() async {
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.close();
    }
  }
}