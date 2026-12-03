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
  
  LoggingManager._internal();

  final RotatingLogService _rotatingLogService = RotatingLogService();

  /// Initializes the logging manager and underlying services.
  Future<void> init() async {
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      await _rotatingLogService.init();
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