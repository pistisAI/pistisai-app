import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/agent_policy/agent_action_consent_service.dart';
import 'package:pistisai/services/agent_policy/agent_action_consent_store.dart';

void main() {
  late Directory dir;
  late FileAgentActionConsentStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('consent_svc_');
    store = FileAgentActionConsentStore(supportDir: () async => dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('default is all off', () async {
    final s = AgentActionConsentService(store: store);
    await s.load();
    expect(s.current, AgentActionConsent.off);
  });

  test('three writes persist and read back', () async {
    final s = AgentActionConsentService(store: store);
    await s.load();
    expect(await s.setEmailSend(true), isTrue);
    expect(await s.setPayment(true), isTrue);
    expect(await s.setDelete(true), isTrue);
    final fresh = AgentActionConsentService(store: store);
    await fresh.load();
    expect(fresh.current.emailSend, isTrue);
    expect(fresh.current.payment, isTrue);
    expect(fresh.current.delete_, isTrue);
    expect(await s.setPayment(false), isTrue);
    expect((await store.read()).payment, isFalse);
    expect((await store.read()).emailSend, isTrue);
  });

  test('malformed file reads as off', () async {
    final f = File(
        '${dir.path}/${FileAgentActionConsentStore.directoryName}/${FileAgentActionConsentStore.fileName}');
    f.parent.createSync(recursive: true);
    f.writeAsStringSync('{not json');
    final s = AgentActionConsentService(store: store);
    await s.load();
    expect(s.current, AgentActionConsent.off);
  });
}
