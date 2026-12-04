import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

import 'package:pistisai/services/logging/app_log_output.dart';
import 'package:pistisai/services/logging/logging_manager.dart';

final AppLogger appLogger = AppLogger._internal();

/// App-level logger.
///
/// In release builds every call also reaches the rotating log file through
/// [LoggingManager]; the file sink is attached from `lib/di/locator.dart`
/// once the service locator has built and initialised the manager on desktop
/// platforms. Until then (web/mobile, or desktop before bootstrap completes)
/// the logger falls back to console-only output, so no existing call site
/// changes behaviour.
class AppLogger {
  AppLogger._internal();

  /// Test-only constructor: builds a logger whose file sink points at the
  /// supplied manager (typically backed by a temp directory). Mirrors how the
  /// production locator wires the manager on desktop.
  @visibleForTesting
  AppLogger.forTesting({required LoggingManager loggingManager})
      : _attachedManager = loggingManager;

  /// The manager currently attached to this logger. Replaced via
  /// [attachLoggingManager] when the locator finishes initialising on
  /// desktop; nullable everywhere else so the static `appLogger` is safe to
  /// use on web and mobile. Exposed (annotated `@visibleForTesting`) so
  /// wiring tests can confirm the sink is pointed at the manager they built.
  @visibleForTesting
  LoggingManager? get attachedManagerForTesting => _attachedManager;
  LoggingManager? _attachedManager;

  /// Wires the logger so every subsequent call also lands in the rotating
  /// file. Idempotent; safe to call more than once with the same manager.
  void attachLoggingManager(LoggingManager manager) {
    _attachedManager = manager;
  }

  late final Logger _logger = _buildLogger();

  Logger _buildLogger() {
    final outputs = <LogOutput>[
      ConsoleOutput(),
      RotatingFileLogOutput(() => _attachedManager),
    ];
    return Logger(
      printer: PrettyPrinter(
        methodCount: 0,
        errorMethodCount: 5,
        lineLength: 90,
        colors: false,
        printEmojis: false,
        noBoxingByDefault: true,
      ),
      output: MultiOutput(outputs),
    );
  }

  void debug(String message) => _logger.d(message);

  void info(String message) => _logger.i(message);

  void warning(String message) => _logger.w(message);

  void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) =>
      _logger.e(message, error: error, stackTrace: stackTrace);
}
