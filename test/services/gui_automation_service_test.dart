import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/agent_runtime/agent_runtime_client.dart';
import 'package:pistisai/services/gui_automation_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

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

  group('consent', () {
    test('does not store consent when the harness has no GUI plugin', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = GuiAutomationService(
        harness: AgentRuntimeKind.openclaw,
        preferences: prefs,
        recordAudit: (
            {required bool granted, required String harnessName}) async {},
      );

      final stored = await service.setConsent(true);

      expect(stored, isFalse);
      expect(service.consentGranted, isFalse);
      expect(prefs.getBool(GuiAutomationService.consentKey), isNull);
    });

    test('stores consent for Hermes and writes the audit log', () async {
      final prefs = await SharedPreferences.getInstance();
      final audits = <bool>[];
      final service = GuiAutomationService(
        harness: AgentRuntimeKind.hermes,
        preferences: prefs,
        recordAudit: (
            {required bool granted, required String harnessName}) async {
          expect(harnessName, 'hermes');
          audits.add(granted);
        },
      );

      final stored = await service.setConsent(true);

      expect(stored, isTrue);
      expect(service.consentGranted, isTrue);
      expect(prefs.getBool(GuiAutomationService.consentKey), isTrue);
      expect(audits, <bool>[true]);
    });

    test('keeps consent off when the audit log cannot be written', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = GuiAutomationService(
        harness: AgentRuntimeKind.hermes,
        preferences: prefs,
        recordAudit: ({required bool granted, required String harnessName}) {
          throw StateError('audit unavailable');
        },
      );

      final stored = await service.setConsent(true);

      expect(stored, isFalse);
      expect(service.consentGranted, isFalse);
      expect(service.auditFailed, isTrue);
      expect(prefs.getBool(GuiAutomationService.consentKey), isFalse);
    });

    test('refuses consent when there is no audit log', () async {
      final prefs = await SharedPreferences.getInstance();
      final service = GuiAutomationService(
        harness: AgentRuntimeKind.hermes,
        preferences: prefs,
      );

      final stored = await service.setConsent(true);

      expect(stored, isFalse);
      expect(service.auditFailed, isTrue);
      expect(prefs.containsKey(GuiAutomationService.consentKey), isFalse);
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
}
