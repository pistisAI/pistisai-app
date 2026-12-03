import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/logging/rotating_log_service.dart';

void main() {
  group('RotatingLogService', () {
    late Directory tempDir;
    RotatingLogService? service;

    File currentLogFile() =>
        File('${tempDir.path}/pistisai-desktop.log');

    File backupFile(int index) =>
        File('${tempDir.path}/pistisai-desktop.log.$index');

    Future<RotatingLogService> createService({
      int maxFileSize = 1024 * 1024,
      int maxFileCount = 5,
    }) async {
      final svc = RotatingLogService(
        baseDirectory: tempDir.path,
        maxFileSize: maxFileSize,
        maxFileCount: maxFileCount,
      );
      await svc.init();
      return svc;
    }

    Future<String> readAllLogs() async {
      final files = service == null ? <File>[] : await service!.getLogFiles();
      final buffer = StringBuffer();
      for (final file in files) {
        if (await file.exists()) {
          buffer.write(await file.readAsString());
        }
      }
      return buffer.toString();
    }

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('rotating_log_test_');
    });

    tearDown(() async {
      await service?.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('writes a line with the level and message intact', () async {
      service = await createService();

      await service!.log('ERROR', 'connection refused');
      await service!.log('WARNING', 'retrying in 3s');

      final contents = await currentLogFile().readAsString();
      expect(contents, contains('[ERROR]'));
      expect(contents, contains('connection refused'));
      expect(contents, contains('[WARNING]'));
      expect(contents, contains('retrying in 3s'));
    });

    test(
      'rotates when the file exceeds the size cap and keeps the old content',
      () async {
        service = await createService(maxFileSize: 1024, maxFileCount: 3);

        await service!.log('ERROR', 'first marker');
        await service!.log('ERROR', 'x' * 2048);

        expect(await backupFile(1).exists(), isTrue);
        final rotatedContents = await backupFile(1).readAsString();
        expect(rotatedContents, contains('first marker'));

        // The current file starts fresh and holds only post-rotation writes.
        await service!.log('WARNING', 'post rotation marker');
        final currentContents = await currentLogFile().readAsString();
        expect(currentContents, contains('post rotation marker'));
        expect(currentContents, isNot(contains('first marker')));
      },
    );

    test('deletes the oldest files beyond the keep count', () async {
      service = await createService(maxFileSize: 100, maxFileCount: 3);

      // Four forced rotations, each tagged with a unique marker.
      for (var i = 1; i <= 4; i++) {
        await service!.log('ERROR', 'rotation-$i ${'x' * 500}');
      }

      // Keep count is 3: the current log plus two rotated backups.
      final files = await service!.getLogFiles();
      expect(files.length, 3);

      // No backup index beyond maxFileCount - 1 may exist.
      expect(await backupFile(3).exists(), isFalse);
      expect(await backupFile(2).exists(), isTrue);
      expect(await backupFile(1).exists(), isTrue);

      // The oldest rotated-out content is gone; recent content survives.
      final allLogs = await readAllLogs();
      expect(allLogs, isNot(contains('rotation-1')));
      expect(allLogs, contains('rotation-4'));
    });

    test('redacts secret values before writing', () async {
      service = await createService();

      await service!.log('INFO', 'authorization: Bearer abc123');
      await service!.log('INFO', 'x-api-key: secret-key-456');
      await service!.log('INFO', 'cookie: sessionid=verysecret');
      await service!.log('INFO', 'token=deadbeef');
      await service!.log('INFO', 'password: hunter2');

      final contents = await currentLogFile().readAsString();

      // Keys stay visible so a reader sees *that* a secret was present.
      expect(contents, contains('authorization'));
      expect(contents, contains('x-api-key'));
      expect(contents, contains('[REDACTED]'));

      // No secret value may reach disk.
      expect(contents, isNot(contains('abc123')));
      expect(contents, isNot(contains('secret-key-456')));
      expect(contents, isNot(contains('verysecret')));
      expect(contents, isNot(contains('deadbeef')));
      expect(contents, isNot(contains('hunter2')));
    });

    test('close() then log() neither throws nor corrupts the file', () async {
      service = await createService();
      await service!.log('INFO', 'before close marker');

      final before = await currentLogFile().readAsString();
      await service!.close();

      // Must not throw and must leave the on-disk file untouched.
      await service!.log('ERROR', 'after close marker');

      final after = await currentLogFile().readAsString();
      expect(after, equals(before));
      expect(after, isNot(contains('after close marker')));
    });
  });
}
