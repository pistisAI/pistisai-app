import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/access_profiles/access_profile.dart';
import 'package:pistisai/services/access_profiles/access_profile_applier.dart';
import 'package:pistisai/services/agent_runtime/agent_runtime_client.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/gui_automation_service.dart';
import 'package:pistisai/services/hermes/gui_consent_state_store.dart';
import 'package:pistisai/services/hermes/self_improvement_consent_store.dart';
import 'package:pistisai/services/self_improvement_consent_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

AccessProfile _profile(String id) =>
    AccessProfileCatalog.builtIn.firstWhere((p) => p.id == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('catalog', () {
    test('offers four built-in profiles, within the 3 to 5 range', () {
      final ids = AccessProfileCatalog.builtIn.map((p) => p.id).toList();
      expect(ids, ['personal', 'business', 'regulated', 'operator']);
      expect(AccessProfileCatalog.maxProfiles, 5);
    });

    test('personal keeps today\'s behaviour', () {
      final v = _profile('personal').values;
      expect(v.deployment, DeploymentProfile.personal);
      expect(v.cloud, CloudOutboundChoice.existingConsent);
      expect(v.screenControl, isFalse);
      expect(v.selfImprovement, isFalse);
    });

    test('business and regulated are sealed; regulated also turns cloud off',
        () {
      expect(_profile('business').values.deployment, DeploymentProfile.sealed);
      expect(_profile('regulated').values.deployment, DeploymentProfile.sealed);
      expect(_profile('regulated').values.cloud, CloudOutboundChoice.off);
      expect(_profile('business').values.screenControl, isFalse);
      expect(_profile('regulated').values.selfImprovement, isFalse);
    });

    test('only operator requests screen control and self-improvement', () {
      for (final p in AccessProfileCatalog.builtIn) {
        final operator = p.id == 'operator';
        expect(p.values.screenControl, operator, reason: p.id);
        expect(p.values.selfImprovement, operator, reason: p.id);
      }
    });

    test('settings without a control are never settable', () {
      for (final id in [
        AccessSettingId.localModelRequirement,
        AccessSettingId.connectorScopes,
        AccessSettingId.layoutMode,
        AccessSettingId.backupAuditVisibility,
        AccessSettingId.cloudAttachmentSharing,
      ]) {
        expect(accessSettingAvailability[id], SettingAvailability.notAvailable,
            reason: id.name);
      }
      expect(accessSettingAvailability[AccessSettingId.approvalMode],
          SettingAvailability.alwaysOn);
      // Every setting the issue lists is described.
      expect(accessSettingAvailability.keys.toSet(),
          AccessSettingId.values.toSet());
    });
  });

  group('extensible by configuration', () {
    String extra(Map<String, Object?> entry) => jsonEncode([entry]);

    test('a valid extra profile is added after the built-in ones', () {
      final list = AccessProfileCatalog.withExtras(extra({
        'id': 'brand-business',
        'title': 'Brand business',
        'summary': 'Set by the brand.',
        'deployment': 'sealed',
        'cloud': 'off',
      }));
      expect(list.length, 5);
      final added = list.last;
      expect(added.id, 'brand-business');
      expect(added.builtIn, isFalse);
      expect(added.title, 'Brand business');
      expect(added.values.deployment, DeploymentProfile.sealed);
      expect(added.values.cloud, CloudOutboundChoice.off);
      expect(added.values.screenControl, isFalse);
    });

    test('missing values take the most restrictive choice', () {
      final added = AccessProfileCatalog.withExtras(
        extra({'id': 'x', 'title': 'X'}),
      ).last;
      expect(added.values.cloud, CloudOutboundChoice.off);
      expect(added.values.screenControl, isFalse);
      expect(added.values.selfImprovement, isFalse);
    });

    test('entries that cannot be read exactly are skipped', () {
      for (final bad in <Map<String, Object?>>[
        {'id': 'Bad Id', 'title': 'x'},
        {'id': 'personal', 'title': 'duplicate of a built-in'},
        {'id': 'x'},
        {'id': 'x', 'title': 'x', 'screen_control': 'yes'},
        {'id': 'x', 'title': 'x', 'deployment': 'open'},
        {'id': 'x', 'title': 'x', 'cloud': 'everything'},
        {'id': 'x', 'title': 'x', 'self_improvement': 1},
      ]) {
        expect(AccessProfileCatalog.withExtras(extra(bad)).length, 4,
            reason: '$bad');
      }
      expect(AccessProfileCatalog.withExtras('not json').length, 4);
      expect(AccessProfileCatalog.withExtras('{}').length, 4);
      expect(AccessProfileCatalog.withExtras('').length, 4);
      expect(AccessProfileCatalog.withExtras(null).length, 4);
    });

    test('the list never exceeds five profiles', () {
      final many = jsonEncode([
        for (var i = 0; i < 4; i++) {'id': 'p$i', 'title': 'P$i'},
      ]);
      expect(AccessProfileCatalog.withExtras(many).length, 5);
    });

    test('an extra profile cannot pre-grant a high-risk setting', () {
      final added = AccessProfileCatalog.withExtras(extra({
        'id': 'risky',
        'title': 'Risky',
        'screen_control': true,
        'self_improvement': true,
      })).last;
      final draft = AccessProfileDraft.fromProfile(added);
      expect(draft.needsConsent(AccessSettingId.screenControl), isTrue);
      expect(draft.needsConsent(AccessSettingId.selfImprovement), isTrue);
    });
  });

  group('draft', () {
    test('selecting a profile starts without any consent', () {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'));
      expect(draft.consented, isEmpty);
      expect(draft.needsConsent(AccessSettingId.screenControl), isTrue);
      expect(draft.needsConsent(AccessSettingId.selfImprovement), isTrue);
      expect(draft.needsConsent(AccessSettingId.deploymentProfile), isFalse);
    });

    test('sealed needs consent too', () {
      final draft = AccessProfileDraft.fromProfile(_profile('regulated'));
      expect(draft.needsConsent(AccessSettingId.deploymentProfile), isTrue);
    });

    test('customizing marks the draft and keeps the other consents', () {
      var draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.screenControl, true)
          .withConsent(AccessSettingId.selfImprovement, true);
      draft = draft.withValues(draft.values.copyWith(selfImprovement: false));
      expect(draft.isCustomized, isTrue);
      expect(draft.consented, {AccessSettingId.screenControl});
    });

    test('consent does not carry over a value that was switched off and on',
        () {
      var draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.screenControl, true);
      draft = draft.withValues(draft.values.copyWith(screenControl: false));
      draft = draft.withValues(draft.values.copyWith(screenControl: true));
      expect(draft.needsConsent(AccessSettingId.screenControl), isTrue);
    });

    test('consent cannot be recorded for a request that is not high-risk', () {
      final draft = AccessProfileDraft.fromProfile(_profile('personal'))
          .withConsent(AccessSettingId.screenControl, true)
          .withConsent(AccessSettingId.cloudOutbound, true);
      expect(draft.consented, isEmpty);
    });

    test('choosing another profile drops the earlier choices', () {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.screenControl, true);
      final other = AccessProfileDraft.fromProfile(_profile('personal'));
      expect(other.consented, isEmpty);
      expect(other.isCustomized, isFalse);
      expect(draft.profile.id, 'operator');
    });
  });

  group('applier', () {
    late Directory home;
    late List<String> audits;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      home = Directory.systemTemp.createTempSync('pistisai-access-profile');
      audits = [];
    });

    tearDown(() {
      if (home.existsSync()) home.deleteSync(recursive: true);
    });

    File screenFile() => File(
          '${home.path}/${FileGuiConsentStateStore.directoryName}/'
          '${FileGuiConsentStateStore.fileName}',
        );
    File selfFile() => File(
          '${home.path}/${FileSelfImprovementConsentStore.directoryName}/'
          '${FileSelfImprovementConsentStore.fileName}',
        );

    AccessProfileApplier applier({bool withHome = true, bool audit = true}) {
      String? readHome() => withHome ? home.path : null;
      return AccessProfileApplier(
        settings: SettingsPreferenceService(),
        screenControl: GuiAutomationService(
          harness: AgentRuntimeKind.hermes,
          stateStore: FileGuiConsentStateStore(readHome: readHome),
          recordAudit: audit
              ? ({required bool granted, required String harnessName}) async {
                  audits.add('screen:$granted');
                }
              : null,
        ),
        selfImprovement: SelfImprovementConsentService(
          stateStore: FileSelfImprovementConsentStore(readHome: readHome),
          recordAudit: audit
              ? ({required bool granted}) async {
                  audits.add('self:$granted');
                }
              : null,
        ),
      );
    }

    Future<DeploymentProfile> deployment() =>
        SettingsPreferenceService().getDeploymentProfile();

    test('personal changes nothing and records the choice', () async {
      final result = await applier().apply(
        AccessProfileDraft.fromProfile(_profile('personal')),
      );
      expect(result.complete, isTrue);
      expect(await deployment(), DeploymentProfile.personal);
      expect(screenFile().existsSync(), isFalse);
      expect(selfFile().existsSync(), isFalse);
      expect(audits, isEmpty);
      final prefs = SettingsPreferenceService();
      expect(await prefs.getAccessProfileId(), 'personal');
      expect(await prefs.isAccessProfileCustomized(), isFalse);
    });

    test('sealed without consent changes nothing', () async {
      final result = await applier().apply(
        AccessProfileDraft.fromProfile(_profile('business')),
      );
      expect(result.statusOf(AccessSettingId.deploymentProfile),
          AccessApplyStatus.notConfirmed);
      expect(result.complete, isFalse);
      expect(await deployment(), DeploymentProfile.personal);
      expect(await SettingsPreferenceService().isAccessProfileCustomized(),
          isTrue);
    });

    test('sealed with consent is applied and persists', () async {
      final draft = AccessProfileDraft.fromProfile(_profile('business'))
          .withConsent(AccessSettingId.deploymentProfile, true);
      final result = await applier().apply(draft);
      expect(result.statusOf(AccessSettingId.deploymentProfile),
          AccessApplyStatus.applied);
      expect(result.complete, isTrue);
      expect(await deployment(), DeploymentProfile.sealed);
      expect(
          await SettingsPreferenceService().getAccessProfileId(), 'business');
    });

    test('regulated turns the cloud switches off', () async {
      final prefs = SettingsPreferenceService();
      await prefs.setCloudServicesEnabled(true);
      await prefs.setCloudLlmProvidersEnabled(true);
      final draft = AccessProfileDraft.fromProfile(_profile('regulated'))
          .withConsent(AccessSettingId.deploymentProfile, true);
      await applier().apply(draft);
      expect(await prefs.isCloudServicesEnabled(), isFalse);
      expect(await prefs.isCloudLlmProvidersEnabled(), isFalse);
    });

    test('existing-consent cloud choice leaves the switches alone', () async {
      final prefs = SettingsPreferenceService();
      await prefs.setCloudServicesEnabled(true);
      await applier().apply(
        AccessProfileDraft.fromProfile(_profile('personal')),
      );
      expect(await prefs.isCloudServicesEnabled(), isTrue);
    });

    test('operator without consent leaves both consent files absent', () async {
      final result = await applier().apply(
        AccessProfileDraft.fromProfile(_profile('operator')),
      );
      expect(result.statusOf(AccessSettingId.screenControl),
          AccessApplyStatus.notConfirmed);
      expect(result.statusOf(AccessSettingId.selfImprovement),
          AccessApplyStatus.notConfirmed);
      expect(screenFile().existsSync(), isFalse);
      expect(selfFile().existsSync(), isFalse);
      expect(audits, isEmpty);
    });

    test('operator with consent writes both files and audits', () async {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.screenControl, true)
          .withConsent(AccessSettingId.selfImprovement, true);
      final result = await applier().apply(draft);
      expect(result.statusOf(AccessSettingId.screenControl),
          AccessApplyStatus.applied);
      expect(result.statusOf(AccessSettingId.selfImprovement),
          AccessApplyStatus.applied);
      expect(jsonDecode(screenFile().readAsStringSync())['screen_control'],
          isTrue);
      expect(jsonDecode(selfFile().readAsStringSync())['self_improvement'],
          isTrue);
      expect(audits, containsAll(['screen:true', 'self:true']));
    });

    test('consent for only one high-risk setting applies only that one',
        () async {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.selfImprovement, true);
      final result = await applier().apply(draft);
      expect(result.statusOf(AccessSettingId.selfImprovement),
          AccessApplyStatus.applied);
      expect(screenFile().existsSync(), isFalse);
      expect(result.statusOf(AccessSettingId.screenControl),
          AccessApplyStatus.notConfirmed);
    });

    test('customizing a preset applies the customized value', () async {
      var draft = AccessProfileDraft.fromProfile(_profile('operator'));
      draft = draft.withValues(draft.values.copyWith(screenControl: false));
      draft = draft.withConsent(AccessSettingId.selfImprovement, true);
      final result = await applier().apply(draft);
      expect(result.statusOf(AccessSettingId.screenControl),
          AccessApplyStatus.unchanged);
      expect(screenFile().existsSync(), isFalse);
      expect(selfFile().existsSync(), isTrue);
      expect(await SettingsPreferenceService().isAccessProfileCustomized(),
          isTrue);
    });

    test('a person who customizes a safe profile can turn a setting on',
        () async {
      var draft = AccessProfileDraft.fromProfile(_profile('personal'));
      draft = draft.withValues(draft.values.copyWith(selfImprovement: true));
      expect(draft.needsConsent(AccessSettingId.selfImprovement), isTrue);
      draft = draft.withConsent(AccessSettingId.selfImprovement, true);
      await applier().apply(draft);
      expect(jsonDecode(selfFile().readAsStringSync())['self_improvement'],
          isTrue);
    });

    test('turning a setting off writes the withdrawal', () async {
      selfFile().parent.createSync(recursive: true);
      selfFile().writeAsStringSync('{"self_improvement": true}');
      final result = await applier().apply(
        AccessProfileDraft.fromProfile(_profile('personal')),
      );
      expect(result.statusOf(AccessSettingId.selfImprovement),
          AccessApplyStatus.applied);
      expect(jsonDecode(selfFile().readAsStringSync())['self_improvement'],
          isFalse);
    });

    test('without a Hermes home, high-risk requests are unavailable and off',
        () async {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.screenControl, true)
          .withConsent(AccessSettingId.selfImprovement, true);
      final a = applier(withHome: false);
      expect(a.screenControlAvailable, isFalse);
      expect(a.selfImprovementAvailable, isFalse);
      final result = await a.apply(draft);
      expect(result.statusOf(AccessSettingId.screenControl),
          AccessApplyStatus.unavailable);
      expect(result.statusOf(AccessSettingId.selfImprovement),
          AccessApplyStatus.unavailable);
      expect(result.complete, isFalse);
      expect(screenFile().existsSync(), isFalse);
    });

    test('without an audit log a grant fails and the file stays off', () async {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.selfImprovement, true);
      final result = await applier(audit: false).apply(draft);
      expect(result.statusOf(AccessSettingId.selfImprovement),
          AccessApplyStatus.failed);
      expect(
          selfFile().existsSync() &&
              jsonDecode(selfFile().readAsStringSync())['self_improvement'] ==
                  true,
          isFalse);
    });

    test('settings with no control are never reported as applied', () async {
      final draft = AccessProfileDraft.fromProfile(_profile('operator'))
          .withConsent(AccessSettingId.screenControl, true)
          .withConsent(AccessSettingId.selfImprovement, true);
      for (final d in [
        draft,
        AccessProfileDraft.fromProfile(_profile('personal')),
      ]) {
        final result = await applier().apply(d);
        for (final id in AccessSettingId.values) {
          final availability = accessSettingAvailability[id];
          if (availability == SettingAvailability.notAvailable) {
            expect(result.statusOf(id), AccessApplyStatus.unavailable,
                reason: id.name);
          }
        }
        expect(result.statusOf(AccessSettingId.approvalMode),
            isNot(AccessApplyStatus.applied));
      }
    });
  });
}
