import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/logging/logging_manager.dart';
import 'package:pistisai/services/logging/rotating_log_service.dart';
import 'package:pistisai/utils/logger.dart';

/// Regression coverage for #1421: the rotating log service exists and the
/// `LoggingManager` is registered, but neither `appLogger` nor `debugPrint`
/// ever reached it in production. These tests wire both paths to a real
/// rotating service backed by a temp directory and prove a log line lands
/// in the file, that the file rotates at the configured size, and that the
/// rotation keeps exactly the configured number of files.
void main() {
  group('#1421 wiring: appLogger reaches the rotating file', () {
    late Directory tempDir;
    late RotatingLogService rotating;
    late LoggingManager manager;
    late AppLogger logger;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('app_logger_wiring_');
      rotating = RotatingLogService(
        baseDirectory: tempDir.path,
        // Large enough that a single `appLogger.info()` does not immediately
        // rotate the init line off the current file. The rotation test below
        // overrides this.
        maxFileSize: 4096,
        maxFileCount: 3,
      );
      await rotating.init();
      manager = LoggingManager.buildForTest(rotating);
      logger = AppLogger.forTesting(loggingManager: manager);
      // Sanity: confirm the chain is the one we just built.
      expect(identical(manager.rotatingLogServiceForTesting, rotating), isTrue);
      expect(identical(logger.attachedManagerForTesting, manager), isTrue);
    });

    tearDown(() async {
      await rotating.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    /// Reads the current log file plus every backup, concatenated, so the
    /// assertion does not depend on which file a particular line landed in.
    /// Real users don't care which slot holds a given entry — they care that
    /// it is on disk and reachable.
    Future<String> readAllLogContents() async {
      final files = await rotating.getLogFiles();
      final all = <String>[];
      for (final f in files) {
        if (await f.exists()) {
          all.add(await f.readAsString());
        }
      }
      return all.join('');
    }

    test('a single appLogger.info() lands the message in the log file',
        () async {
      logger.info('hello rotating world');

      // Let the fire-and-forget write flush before asserting.
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final allText = await readAllLogContents();
      expect(allText, contains('hello rotating world'));
      expect(allText, contains('[INFO]'));
    });

    test('a single appLogger.error() lands the message at ERROR level',
        () async {
      logger.error('boom');

      await Future<void>.delayed(const Duration(milliseconds: 50));

      final allText = await readAllLogContents();
      expect(allText, contains('[ERROR]'));
      expect(allText, contains('boom'));
    });

    test('secret values are redacted before reaching the file', () async {
      logger.info('authorization: Bearer abc123');
      logger.info('x-api-key: secret-key-456');
      logger.info('password: hunter2');

      await Future<void>.delayed(const Duration(milliseconds: 100));

      final allText = await readAllLogContents();

      // Keys stay visible so a reader sees *that* a secret was present.
      expect(allText, contains('authorization'));
      expect(allText, contains('x-api-key'));
      expect(allText, contains('[REDACTED]'));

      // No secret value may reach disk.
      expect(allText, isNot(contains('abc123')));
      expect(allText, isNot(contains('secret-key-456')));
      expect(allText, isNot(contains('hunter2')));
    });

    test('appLogger rotates when the file exceeds maxFileSize and keeps the '
        'configured number of files', () async {
      // Re-build the rotating service with a tight cap so each ~90-byte line
      // pushes the file over the cap and forces a rotation. Four writes thus
      // produce four rotations, and the keep-count=3 prunes the oldest.
      await rotating.close();
      rotating = RotatingLogService(
        baseDirectory: tempDir.path,
        maxFileSize: 100,
        maxFileCount: 3,
      );
      await rotating.init();
      // The manager was bound to the previous service — re-bind it.
      manager = LoggingManager.buildForTest(rotating);
      logger = AppLogger.forTesting(loggingManager: manager);

      for (var i = 1; i <= 4; i++) {
        logger.info('rotation-$i ${'x' * 60}');
      }

      // Allow the sink to drain.
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final files = await rotating.getLogFiles();

      // Keep count is 3: the current log plus two rotated backups.
      expect(files.length, 3,
          reason: 'rotation must keep exactly maxFileCount=3 files');

      // No backup index beyond maxFileCount - 1 may exist on disk.
      expect(await File('${tempDir.path}/pistisai-desktop.log.3').exists(),
          isFalse);

      // The oldest rotated-out content is gone; recent content survives.
      final allText = await readAllLogContents();
      expect(allText, contains('rotation-4'));
      expect(allText, isNot(contains('rotation-1 ')));
    });
  });

  group('#1421 wiring: the LogOutput sink is dormant without a manager', () {
    test('the static appLogger is safe to use before any manager attaches',
        () async {
      // The production appLogger is constructed at top-level static init
      // before any locator has run. It must not throw if used in that
      // window — the file sink simply has nothing to forward to yet.
      expect(() => appLogger.info('pre-bootstrap marker'), returnsNormally);
    });
  });

  group('#1421 wiring: isFileLoggingActive reflects init state', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('mgr_active_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('a fresh RotatingLogService is not ready before init()', () {
      final rotating = RotatingLogService(baseDirectory: tempDir.path);
      final manager = LoggingManager.buildForTest(rotating);
      expect(manager.isFileLoggingActive, isFalse);
    });

    test('isFileLoggingActive flips to true once init() completes', () async {
      final rotating = RotatingLogService(baseDirectory: tempDir.path);
      final manager = LoggingManager.buildForTest(rotating);
      await manager.init();
      expect(manager.isFileLoggingActive, isTrue);
      await manager.close();
    });
  });
}
