import 'dart:async';

import 'package:logger/logger.dart';

import 'logging_manager.dart';

/// `LogOutput` sink that forwards every formatted log line produced by the
/// app's `appLogger` into the rotating file via [LoggingManager].
///
/// The manager is resolved lazily through a callback so production code can
/// attach it after construction (the locator registers the manager during
/// bootstrap, after the static `appLogger` is built), and tests can attach a
/// manager built against a temp directory. When no manager is attached — the
/// default on web/mobile and before bootstrap completes on desktop — the sink
/// is a no-op and the `ConsoleOutput` still receives every event, so existing
/// console behaviour is preserved.
class RotatingFileLogOutput extends LogOutput {
  RotatingFileLogOutput(this._resolve);

  /// Resolves the active manager. Returns `null` when the manager is not
  /// attached (web, mobile, pre-bootstrap) so the sink skips the file branch.
  final LoggingManager? Function() _resolve;

  @override
  void output(OutputEvent event) {
    final manager = _resolve();
    if (manager == null) {
      return;
    }

    final level = _mapLevel(event.level);
    // `event.lines` may contain one or more lines depending on how the
    // printer formatted the message; forward each as its own entry so the
    // rotating sink gets the same shape it does from direct callers.
    for (final line in event.lines) {
      if (line.isEmpty) continue;
      // Fire-and-forget: the rotating service flushes synchronously and
      // swallows its own errors, so a slow disk never blocks the caller.
      unawaited(manager.log(level, line));
    }
  }

  static String _mapLevel(Level level) {
    if (level == Level.error || level == Level.fatal) return 'ERROR';
    if (level == Level.warning) return 'WARNING';
    if (level == Level.info) return 'INFO';
    return 'DEBUG';
  }
}
