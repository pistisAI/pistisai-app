import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/self_improvement_consent_store.dart';
import 'package:pistisai/services/self_improvement_consent_service.dart';

/// Self-improvement consent is enforced through the state file the Pistisai
/// Hermes plugin reads before `skill_manage` (#1205).
class _ScriptedStore implements SelfImprovementConsentStore {
  _ScriptedStore({this.failWrite = false, this.ignoreWrite = false});

  bool value = false;
  bool failWrite;

  /// Accepts the write but does not keep it, so the read-back disagrees.
  bool ignoreWrite;
  final List<bool> writes = [];

  @override
  bool get available => true;

  @override
  Future<bool> readAllowed() async => value;

  @override
  Future<void> writeAllowed(bool allowed) async {
    writes.add(allowed);
    if (failWrite) throw const FileSystemException('disk full');
    if (!ignoreWrite) value = allowed;
  }
}

void main() {
  late Directory home;

  setUp(() {
    home = Directory.systemTemp.createTempSync('pistisai-self-improvement');
  });

  tearDown(() {
    if (home.existsSync()) home.deleteSync(recursive: true);
  });

  File stateFile() => File(
        '${home.path}/${FileSelfImprovementConsentStore.directoryName}/'
        '${FileSelfImprovementConsentStore.fileName}',
      );

  FileSelfImprovementConsentStore fileStore() =>
      FileSelfImprovementConsentStore(readHome: () => home.path);

  group('FileSelfImprovementConsentStore', () {
    test('uses the file name the Hermes plugin reads', () {
      expect(FileSelfImprovementConsentStore.fileName,
          'self-improvement-consent.json');
    });

    test('a missing file reads as not allowed', () async {
      expect(await fileStore().readAllowed(), isFalse);
    });

    test('no Hermes home means unavailable, not allowed', () async {
      final store = FileSelfImprovementConsentStore(readHome: () => null);
      expect(store.available, isFalse);
      expect(await store.readAllowed(), isFalse);
      expect(
          () => store.writeAllowed(true), throwsA(isA<FileSystemException>()));
    });

    for (final content in <String>[
      'not json',
      '',
      '[]',
      '"true"',
      '{"self_improvement": "true"}',
      '{"self_improvement": 1}',
      '{"self_improvement": null}',
      '{"screen_control": true}',
      '{"self_improvement": false}',
    ]) {
      test('wrong or unreadable content reads as not allowed: $content',
          () async {
        stateFile().parent.createSync(recursive: true);
        stateFile().writeAsStringSync(content);
        expect(await fileStore().readAllowed(), isFalse);
      });
    }

    test('an unreadable file (a directory in its place) reads as not allowed',
        () async {
      Directory(stateFile().path).createSync(recursive: true);
      expect(await fileStore().readAllowed(), isFalse);
    });

    test('writes JSON with the boolean the plugin checks, leaving no temp file',
        () async {
      final store = fileStore();
      await store.writeAllowed(true);
      final decoded = jsonDecode(stateFile().readAsStringSync());
      expect(decoded['self_improvement'], isTrue);
      expect(await store.readAllowed(), isTrue);
      expect(
        stateFile().parent.listSync().whereType<File>().map((f) => f.path),
        [stateFile().path],
      );
      await store.writeAllowed(false);
      expect(await store.readAllowed(), isFalse);
    });
  });

  group('SelfImprovementConsentService', () {
    test('starts off and loads only what the state says', () async {
      stateFile().parent.createSync(recursive: true);
      stateFile().writeAsStringSync('{"self_improvement": true}');
      final service = SelfImprovementConsentService(
        stateStore: fileStore(),
        recordAudit: ({required bool granted}) async {},
      );
      expect(service.granted, isFalse);
      await service.load();
      expect(service.granted, isTrue);
    });

    test('grant writes the state, reads it back, then audits', () async {
      final order = <String>[];
      final store = _ScriptedStore();
      final service = SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async {
          order.add('audit:$granted:state=${store.value}');
        },
      );
      expect(await service.setConsent(true), isTrue);
      expect(service.granted, isTrue);
      expect(order, ['audit:true:state=true']);
    });

    test('nowhere to write it: stays off and reports failure', () async {
      final service = SelfImprovementConsentService(
        stateStore: FileSelfImprovementConsentStore(readHome: () => null),
        recordAudit: ({required bool granted}) async {},
      );
      expect(service.available, isFalse);
      expect(await service.setConsent(true), isFalse);
      expect(service.granted, isFalse);
    });

    test('a failed write stays off', () async {
      final service = SelfImprovementConsentService(
        stateStore: _ScriptedStore(failWrite: true),
        recordAudit: ({required bool granted}) async {},
      );
      expect(await service.setConsent(true), isFalse);
      expect(service.stateFailed, isTrue);
      expect(service.granted, isFalse);
    });

    test('a write that does not read back as written stays off', () async {
      final store = _ScriptedStore(ignoreWrite: true);
      final service = SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async {},
      );
      expect(await service.setConsent(true), isFalse);
      expect(service.stateFailed, isTrue);
      expect(service.granted, isFalse);
      expect(store.value, isFalse);
    });

    test('without an audit log, granting is refused and the state stays off',
        () async {
      final service = SelfImprovementConsentService(
        stateStore: fileStore(),
      );
      expect(await service.setConsent(true), isFalse);
      expect(service.auditFailed, isTrue);
      expect(await fileStore().readAllowed(), isFalse);
    });

    test('an audit failure rolls a grant back to the previous state', () async {
      final service = SelfImprovementConsentService(
        stateStore: fileStore(),
        recordAudit: ({required bool granted}) async =>
            throw StateError('audit log unavailable'),
      );
      expect(await service.setConsent(true), isFalse);
      expect(service.auditFailed, isTrue);
      expect(service.granted, isFalse);
      expect(await fileStore().readAllowed(), isFalse);
    });

    test('withdrawing takes effect even when the audit entry fails', () async {
      stateFile().parent.createSync(recursive: true);
      stateFile().writeAsStringSync('{"self_improvement": true}');
      final service = SelfImprovementConsentService(
        stateStore: fileStore(),
        recordAudit: ({required bool granted}) async =>
            throw StateError('audit log unavailable'),
      );
      await service.load();
      expect(service.granted, isTrue);
      expect(await service.setConsent(false), isFalse);
      expect(service.auditFailed, isTrue);
      expect(service.granted, isFalse);
      expect(await fileStore().readAllowed(), isFalse);
    });
  });
}
