import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/agent_runtime/agent_runtime_client.dart';
import 'package:pistisai/services/gui_automation_service.dart';
import 'package:pistisai/services/hermes/gui_consent_state_store.dart';

/// Screen-control consent is enforced through the state file the Pistisai
/// Hermes plugin reads before every tool call (#1187).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory home;

  setUp(() {
    home = Directory.systemTemp.createTempSync('pistisai-gui-consent');
  });

  tearDown(() {
    if (home.existsSync()) home.deleteSync(recursive: true);
  });

  File stateFile() => File(
        '${home.path}/${FileGuiConsentStateStore.directoryName}/'
        '${FileGuiConsentStateStore.fileName}',
      );

  GuiAutomationService hermes({
    GuiConsentAudit? audit,
    GuiConsentStateStore? store,
    bool withAudit = true,
  }) =>
      GuiAutomationService(
        harness: AgentRuntimeKind.hermes,
        stateStore: store ?? FileGuiConsentStateStore(readHome: () => home.path),
        recordAudit: withAudit
            ? (audit ??
                ({required bool granted, required String harnessName}) async {})
            : null,
      );

  group('harnessOffersGuiControl', () {
    test('Hermes offers GUI control through its own plugin', () {
      expect(
        GuiAutomationService.harnessOffersGuiControl(AgentRuntimeKind.hermes),
        isTrue,
      );
    });

    test('other harnesses stay off', () {
      expect(
        GuiAutomationService.harnessOffersGuiControl(AgentRuntimeKind.openclaw),
        isFalse,
      );
      expect(
        GuiAutomationService.harnessOffersGuiControl(AgentRuntimeKind.custom),
        isFalse,
      );
      expect(
        GuiAutomationService.harnessOffersGuiControl(AgentRuntimeKind.hosted),
        isFalse,
      );
      expect(GuiAutomationService.harnessOffersGuiControl(null), isFalse);
    });
  });

  group('state file', () {
    test('allowing writes the state the plugin reads', () async {
      final service = hermes();
      await service.load();
      expect(service.consentGranted, isFalse);

      expect(await service.setConsent(true), isTrue);

      final json = jsonDecode(stateFile().readAsStringSync()) as Map;
      expect(json['screen_control'], isTrue);
      expect(json['version'], 1);
      expect(json['updated_at'], isA<String>());
      expect(service.consentGranted, isTrue);
    });

    test('withdrawing writes false and turns the switch off', () async {
      final service = hermes();
      await service.setConsent(true);

      expect(await service.setConsent(false), isTrue);

      final json = jsonDecode(stateFile().readAsStringSync()) as Map;
      expect(json['screen_control'], isFalse);
      expect(service.consentGranted, isFalse);
    });

    test('the write is atomic: no temp file is left behind', () async {
      final service = hermes();
      await service.setConsent(true);
      await service.setConsent(false);

      final names = stateFile().parent.listSync().map((e) => e.path).toList();
      expect(names, hasLength(1));
      expect(names.single, endsWith(FileGuiConsentStateStore.fileName));
    });

    test('the switch shows what the state says, not what was asked', () async {
      final service = hermes();
      await service.setConsent(true);
      expect(service.consentGranted, isTrue);

      // The state changes behind the app's back (edited or reset).
      stateFile().writeAsStringSync('{"screen_control": false}');
      await service.load();

      expect(service.consentGranted, isFalse);
    });

    test('a missing, unreadable or wrongly typed state reads as not allowed',
        () async {
      final service = hermes();
      await service.load();
      expect(service.consentGranted, isFalse);

      stateFile().parent.createSync(recursive: true);
      for (final text in ['{broken', '{"screen_control": "true"}', '[]', '']) {
        stateFile().writeAsStringSync(text);
        await service.load();
        expect(service.consentGranted, isFalse, reason: text);
      }
    });

    test('consent allowed before this change is not shown as allowed', () async {
      // No state file: an old stored preference must not count.
      final service = hermes();
      await service.load();
      expect(service.consentGranted, isFalse);
      expect(stateFile().existsSync(), isFalse);
    });

    test('a failed write keeps consent off and says the state failed',
        () async {
      final service = hermes(store: _FailingStore());

      expect(await service.setConsent(true), isFalse);

      expect(service.consentGranted, isFalse);
      expect(service.stateFailed, isTrue);
    });

    test('a write that does not read back as written is not reported allowed',
        () async {
      final store = _LyingStore();
      final service = hermes(store: store);

      expect(await service.setConsent(true), isFalse);

      expect(service.consentGranted, isFalse);
      expect(service.stateFailed, isTrue);
      expect(store.lastWritten, isFalse, reason: 'the change was rolled back');
    });

    test('with no Hermes home there is nowhere to enforce it', () async {
      final service = hermes(store: FileGuiConsentStateStore(readHome: () => null));
      await service.load();

      expect(service.stateAvailable, isFalse);
      expect(await service.setConsent(true), isFalse);
      expect(service.consentGranted, isFalse);
    });
  });

  group('consent', () {
    test('does not write the state when the harness has no GUI plugin',
        () async {
      final service = GuiAutomationService(
        harness: AgentRuntimeKind.openclaw,
        stateStore: FileGuiConsentStateStore(readHome: () => home.path),
        recordAudit: (
            {required bool granted, required String harnessName}) async {},
      );

      final stored = await service.setConsent(true);

      expect(stored, isFalse);
      expect(service.consentGranted, isFalse);
      expect(stateFile().existsSync(), isFalse);
    });

    test('writes one audit entry per change', () async {
      final audits = <(bool, String)>[];
      final service = hermes(
        audit: ({required bool granted, required String harnessName}) async {
          audits.add((granted, harnessName));
        },
      );

      await service.setConsent(true);
      await service.setConsent(false);

      expect(audits, [(true, 'hermes'), (false, 'hermes')]);
    });

    test('the audit entry is written after the state is confirmed', () async {
      bool? stateWhenAudited;
      final service = hermes(
        audit: ({required bool granted, required String harnessName}) async {
          stateWhenAudited =
              (jsonDecode(stateFile().readAsStringSync()) as Map)['screen_control']
                  as bool;
        },
      );

      await service.setConsent(true);

      expect(stateWhenAudited, isTrue);
    });

    test('allowing is undone when the audit log cannot be written', () async {
      final service = hermes(
        audit: ({required bool granted, required String harnessName}) {
          throw StateError('audit unavailable');
        },
      );

      final stored = await service.setConsent(true);

      expect(stored, isFalse);
      expect(service.consentGranted, isFalse);
      expect(service.auditFailed, isTrue);
      final json = jsonDecode(stateFile().readAsStringSync()) as Map;
      expect(json['screen_control'], isFalse);
    });

    test('withdrawing still takes effect when the audit log fails', () async {
      var failing = false;
      final service = hermes(
        audit: ({required bool granted, required String harnessName}) async {
          if (failing) throw StateError('audit unavailable');
        },
      );
      await service.setConsent(true);
      failing = true;

      await service.setConsent(false);

      expect(service.consentGranted, isFalse);
      expect(service.auditFailed, isTrue);
      final json = jsonDecode(stateFile().readAsStringSync()) as Map;
      expect(json['screen_control'], isFalse);
    });

    test('refuses consent when there is no audit log', () async {
      final service = hermes(withAudit: false);

      final stored = await service.setConsent(true);

      expect(stored, isFalse);
      expect(service.auditFailed, isTrue);
      expect(stateFile().existsSync(), isFalse);
    });
  });

  test('the service does not post screenshots to a gateway', () {
    final source =
        File('lib/services/gui_automation_service.dart').readAsStringSync();
    expect(source.contains('gatewayUrl'), isFalse);
    expect(source.contains('/v1/chat/completions'), isFalse);
    expect(source.contains('18789'), isFalse);
    expect(source.contains('takeScreenshot'), isFalse);
  });

  test('the app never edits the Hermes config.yaml for consent', () {
    for (final path in [
      'lib/services/gui_automation_service.dart',
      'lib/services/hermes/gui_consent_state_store.dart',
    ]) {
      expect(File(path).readAsStringSync().contains("'config.yaml'"), isFalse,
          reason: path);
    }
  });
}

class _FailingStore implements GuiConsentStateStore {
  @override
  bool get available => true;

  @override
  Future<bool> readAllowed() async => false;

  @override
  Future<void> writeAllowed(bool allowed) async {
    throw const FileSystemException('disk full');
  }
}

/// Accepts a write of true but reads back false.
class _LyingStore implements GuiConsentStateStore {
  bool? lastWritten;

  @override
  bool get available => true;

  @override
  Future<bool> readAllowed() async => false;

  @override
  Future<void> writeAllowed(bool value) async {
    lastWritten = value;
  }
}
