// Desktop end-to-end test (#1191).
//
// One story, run against the real services on a real desktop process (Linux,
// under a virtual display in CI):
//
//   clean first start -> onboarding -> one chat -> conversations (list, Trash,
//   open conversation) -> audit entry -> encrypted agent backup -> local data
//   wipe -> restore -> the same conversations, Trash and audit log are there,
//   also after a restart -> export (a JSON file on disk holding the chat) ->
//   delete everything (database rows, conversation files, capture files and
//   the conversation key are gone; a second export holds no chat).
//
// This is the CI acceptance test of journey J6 (#1337): backup, wipe,
// restore, export, delete.
//
// What is real: the Drift database (a SQLite file in a temp directory), the
// onboarding wizard service, the chat service and its Hermes client, the
// channel store, the audit service, the backup service (Argon2id + AES-GCM),
// the wipe service and the restore reload steps, the export and delete-all
// service (LocalAgentDataPortabilityService, wired like lib/di/locator.dart),
// the encrypted conversation file store and the app capture folder.
//
// What is a fake: the Hermes runtime. A loopback HTTP server answers only the
// endpoints the app calls (see [_FakeHermes]). No real Hermes runs here, and
// nothing leaves 127.0.0.1.
//
// What is not covered: the setup wizard screens and the main app shell are
// not pumped; the wizard is driven through its service, and the Hermes package
// installer is skipped (as on web) so the test never touches a real Hermes
// home. Preferences are in memory (shared_preferences mock values).
//
// Run: bash scripts/run_desktop_e2e.sh
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pistisai/database/drift_local_brain.dart'
    hide Conversation, Message;
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/models/conversation.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/app_temp_files.dart';
import 'package:pistisai/services/agent_backup_reload.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/services/agent_session/conversation_trash.dart';
import 'package:pistisai/services/agent_session/drift_channel_store.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_bot_install_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_agent_data_portability_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:pistisai/services/settings_preference_service.dart'
    hide BackendType;
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/helpers/mock_services.dart';

const _passphrase = 'e2e correct horse battery';

/// Loopback stand-in for a Hermes runtime. It implements only what the app
/// calls in this story: health and model discovery, session creation, the
/// streamed chat turn, and session delete. Every request is recorded.
class _FakeHermes {
  late final HttpServer _server;
  final List<String> requests = [];
  final List<String> messagesReceived = [];
  int _sessions = 0;

  String get lastSessionId => 'fake-session-$_sessions';

  String get url => 'http://127.0.0.1:${_server.port}';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  /// Graceful: a request still in flight finishes instead of being reset.
  Future<void> stop() => _server.close();

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    requests.add('${request.method} $path');
    final response = request.response;
    Future<void> json(Object body, {int status = 200}) async {
      response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await response.close();
    }

    if (request.method == 'GET' && path == '/health') {
      return json({'status': 'ok'});
    }
    if (request.method == 'GET' && path == '/v1/models') {
      return json({
        'data': [
          {'id': 'hermes-agent'},
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/sessions') {
      await utf8.decoder.bind(request).join();
      _sessions++;
      return json({
        'session': {'id': 'fake-session-$_sessions'},
      });
    }
    if (request.method == 'POST' && path.endsWith('/chat/stream')) {
      final body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      final message = body['message'] as String;
      messagesReceived.add(message);
      response
        ..statusCode = 200
        ..headers.set('Content-Type', 'text/event-stream');
      void event(String name, Map<String, Object?> data) {
        response.write('event: $name\ndata: ${jsonEncode(data)}\n\n');
      }

      final reply = 'Fake Hermes reply to: $message';
      event('run.started', {'run_id': 'run-1'});
      event('tool.started', {
        'run_id': 'run-1',
        'tool_name': 'e2e_lookup',
        'tool_call_id': 'call-1',
      });
      event('tool.completed', {
        'run_id': 'run-1',
        'tool_name': 'e2e_lookup',
        'tool_call_id': 'call-1',
      });
      event('assistant.delta', {'run_id': 'run-1', 'delta': reply});
      event('assistant.completed', {'run_id': 'run-1', 'content': reply});
      await response.close();
      return;
    }
    if (request.method == 'DELETE' && path.startsWith('/api/sessions/')) {
      return json({}, status: 200);
    }
    // Anything else is a call the app should not make in this story.
    return json({'error': 'not implemented by the fake'}, status: 404);
  }
}

class _MemoryVault implements LocalBrainKeyVault {
  final Map<String, String> store = {};

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async => store[key] = value;

  @override
  Future<void> delete(String key) async => store.remove(key);
}

/// What the person can see: every conversation with its state.
class _View {
  _View(this.active, this.trashed, this.openId, this.selectedId);

  final Map<String, List<String>> active; // id -> message contents
  final Map<String, DateTime?> trashed; // id -> trashedAt
  final String? openId;
  final String? selectedId;

  static Future<_View> of(
    StreamingChatService chat,
    DriftChannelStore store,
  ) async {
    final stored = await store.loadAll();
    List<String> texts(Conversation c) => [
      for (final m in c.messages) '${m.role.name}:${m.content}',
    ];
    return _View(
      {for (final c in chat.activeChannels) c.channelId: texts(c)},
      {for (final c in chat.trashedChannels) c.channelId: c.trashedAt},
      chat.currentConversation?.channelId,
      await store.selectedChannelId(),
    )..storedIds = stored.map((c) => c.channelId).toSet();
  }

  Set<String> storedIds = {};

  @override
  String toString() =>
      'active=$active trashed=$trashed open=$openId '
      'selected=$selectedId stored=$storedIds';
}

Future<void> _until(bool Function() done, {String? what}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 15));
  while (!done() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  expect(
    done(),
    isTrue,
    reason: 'timed out waiting for ${what ?? 'condition'}',
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first start, chat, backup, wipe, restore: nothing is lost', (
    tester,
  ) async {
    // The integration binding may install a fake HTTP client; this test talks
    // to a real loopback server.
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});

    final appDir = await Directory.systemTemp.createTemp('pistisai-e2e-');
    addTearDown(() async {
      if (await appDir.exists()) await appDir.delete(recursive: true);
    });
    final fake = _FakeHermes();
    await fake.start();
    addTearDown(fake.stop);

    // ---------------------------------------------------------- first start
    final dbFile = File('${appDir.path}/local_brain.sqlite');
    expect(await dbFile.exists(), isFalse, reason: 'clean install');
    final brain = LocalBrain.withExecutor(NativeDatabase(dbFile));
    addTearDown(brain.close);
    await brain.customSelect('SELECT 1').get();
    await brain.ensureHubChannelTables();
    expect(await dbFile.exists(), isTrue);
    expect(await DriftChannelStore(brain).loadAll(), isEmpty);

    final audit = AgentActionAuditService(database: brain);
    final locator = GetIt.asNewInstance();
    // The chat service writes tool audit entries through the app locator.
    if (di.serviceLocator.isRegistered<AgentActionAuditService>()) {
      di.serviceLocator.unregister<AgentActionAuditService>();
    }
    di.serviceLocator.registerSingleton<AgentActionAuditService>(audit);
    addTearDown(() {
      if (di.serviceLocator.isRegistered<AgentActionAuditService>()) {
        di.serviceLocator.unregister<AgentActionAuditService>();
      }
    });

    // ----------------------------------------------------------- onboarding
    final settings = SettingsPreferenceService();
    final setupStatus = SetupStatusService(
      authService: createMockAuthService(),
      storage: InMemorySetupStatusStorage(),
    );
    SetupWizardService newWizard() => SetupWizardService(
      ProviderDiscoveryService(),
      setupStatus,
      ProviderConfigurationManager(),
      settings: settings,
      botInstaller: HermesBotInstallService(isWeb: () => true),
    );
    final wizard = newWizard();
    expect(
      await wizard.shouldShowWizard(),
      isTrue,
      reason: 'a clean install shows onboarding',
    );
    wizard.selectConnectionMethod(ConnectionMethod.hermes);
    wizard.selectHermesLocation(HermesLocation.local);
    wizard.setHermesUrl(fake.url);
    final probe = await wizard.testConnection(fake.url);
    expect(probe?.isConnected, isTrue, reason: 'onboarding reaches Hermes');
    expect(wizard.connectionVerified, isTrue);
    expect(
      await wizard.completeSetup(),
      isTrue,
      reason: wizard.state.errorMessage,
    );
    expect(await settings.isHermesEnabled(), isTrue);
    expect(await settings.getHermesUrl(), fake.url);
    expect(
      await newWizard().shouldShowWizard(),
      isFalse,
      reason: 'onboarding is not shown again',
    );

    // ----------------------------------------------------------------- chat
    final temp = Directory('${appDir.path}/legacy-files')..createSync();
    final vault = _MemoryVault();
    final connection = ConnectionManagerService(
      hermesStreamingService: HermesStreamingService(baseUrl: fake.url),
      settingsPreferenceService: settings,
      autoDetectOnInitialize: false,
    );
    connection.configureHermesRuntime(url: fake.url);
    connection.switchBackend(BackendType.hermes);

    ConversationStorageService newStorage() => ConversationStorageService(
      channelStore: DriftChannelStore(brain),
      localStorage: LocalConversationStorage(
        documentsDirectory: () async => temp,
        keyVault: vault,
      ),
    );
    Future<StreamingChatService> startChat() async {
      final chat = StreamingChatService(
        connection,
        createMockAuthService(),
        storageService: newStorage(),
      );
      await _until(() => chat.isStorageReady, what: 'chat storage');
      return chat;
    }

    var chat = await startChat();
    var chatDisposed = false;
    void disposeChat() {
      if (chatDisposed) return;
      chatDisposed = true;
      chat.dispose();
    }

    addTearDown(disposeChat);

    await chat.sendMessage('Hello from the e2e test');
    await _until(
      () =>
          !chat.isLoading &&
          chat.currentConversation!.messages.any(
            (m) => m.content == 'Fake Hermes reply to: Hello from the e2e test',
          ),
      what: 'the fake Hermes reply',
    );
    expect(fake.messagesReceived, ['Hello from the e2e test']);
    expect(fake.requests, contains('GET /health'));

    // Conversations: two topics, one moved to Trash, one left open.
    await chat.startNewChannel();
    final taxes = chat.currentConversation!.channelId;
    await chat.renameChannel(taxes, 'Taxes');
    await chat.sendMessage('A question about taxes');
    await _until(
      () =>
          !chat.isLoading &&
          chat.currentConversation!.messages.any(
            (m) => m.content == 'Fake Hermes reply to: A question about taxes',
          ),
      what: 'the reply in the Taxes conversation',
    );
    await chat.startNewChannel();
    final plans = chat.currentConversation!.channelId;
    await chat.renameChannel(plans, 'Old plans');
    expect(await chat.moveToTrash(plans), TrashOutcome.trashed);
    expect(await chat.openChannel(taxes), isTrue);

    // The tool call of the turn was audited by the real chat path, and one
    // more entry is written directly.
    await audit.record(
      action: 'e2e_marker',
      dataTouched: 'none',
      authorizationStatus: AgentAuditAuthorization.authorized,
      outcome: AgentAuditOutcome.success,
      authorizedBy: 'user',
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final auditBefore = await audit.list();
    final auditActionsBefore = auditBefore.map((e) => e.action).toSet();
    expect(auditActionsBefore, contains('e2e_marker'));
    expect(
      auditActionsBefore,
      contains('tool.started'),
      reason: 'the chat turn must have written a tool audit entry',
    );

    final store = DriftChannelStore(brain);
    final before = await _View.of(chat, store);
    expect(
      before.active.keys,
      containsAll(<String>[Conversation.pistisaiChannelId, taxes]),
    );
    expect(before.trashed.keys, [plans]);
    expect(before.trashed[plans], isNotNull);
    expect(before.selectedId, taxes);
    expect(before.active[taxes], contains('user:A question about taxes'));
    expect(
      before.active[Conversation.pistisaiChannelId],
      contains('user:Hello from the e2e test'),
    );
    // ignore: avoid_print
    print('E2E before backup: $before');

    // --------------------------------------------------------------- backup
    final backupFile = File('${appDir.path}/agent-backup.json');
    final backupService = AgentBackupService(
      brain: brain,
      kdfParams: AgentBackupKdfParams.production,
      reloadSteps: buildAgentBackupReloadSteps(locator),
    );
    // The audit log as it is at the backup point: the zero-loss reference.
    final auditAtBackup = await audit.list();
    expect(auditAtBackup.map((e) => e.action), contains('tool.started'));
    final snapshot = await backupService.createSnapshot(
      passphrase: _passphrase,
    );
    await backupFile.writeAsString(snapshot);
    expect(AgentBackupService.isEncrypted(snapshot), isTrue);
    expect(
      snapshot,
      isNot(contains('Hello from the e2e test')),
      reason: 'the file must not hold readable chat text',
    );
    expect(snapshot, isNot(contains('Taxes')));

    // ----------------------------------------------------------------- wipe
    final portability = LocalAgentDataPortabilityService(
      brain: brain,
      clearConversations: () => newStorage().clearAllConversations(),
      resetChatState: () => chat.resetAfterLocalDataWipe(),
      audit: audit,
    );
    final wipe = await portability.deleteAllLocalAgentData();
    expect(wipe.verifiedEmpty, isTrue, reason: '${wipe.verification}');
    expect(await store.loadAll(), isEmpty, reason: 'channel rows are gone');
    expect(chat.trashedChannels, isEmpty);
    expect(chat.activeChannels.map((c) => c.channelId), [
      Conversation.pistisaiChannelId,
    ]);
    expect(
      chat.currentConversation!.messages.map((m) => m.content),
      isNot(contains('Hello from the e2e test')),
    );
    final auditAfterWipe = (await audit.list()).map((e) => e.action).toList();
    expect(
      auditAfterWipe,
      contains(LocalAgentDataPortabilityService.wipeAuditAction),
    );

    // -------------------------------------------------------------- restore
    final fromDisk = await backupFile.readAsString();
    await expectLater(
      backupService.open(fromDisk, passphrase: 'a wrong passphrase!!'),
      throwsA(isA<AgentBackupWrongPassphraseException>()),
    );
    locator.registerSingleton<StreamingChatService>(chat);
    final restoreService = AgentBackupService(
      brain: brain,
      kdfParams: AgentBackupKdfParams.production,
      reloadSteps: buildAgentBackupReloadSteps(locator),
      beforeRestore: chat.prepareForRestore,
      onRestoreFailed: chat.cancelRestore,
    );
    final manifest = await restoreService.restore(
      fromDisk,
      passphrase: _passphrase,
      confirmed: true,
    );
    expect(manifest.encrypted, isTrue);
    final refresh = await restoreService.refreshRunningApp();
    expect(
      refresh.reloaded,
      contains(AgentBackupParts.chat),
      reason: '${refresh.failed}',
    );

    // ------------------------------------------------- what must have survived
    final restored = await _View.of(chat, store);
    // ignore: avoid_print
    print('E2E after restore:  $restored');
    expect(
      restored.active,
      before.active,
      reason: 'every conversation and every message is back',
    );
    expect(
      restored.trashed,
      before.trashed,
      reason: 'Trash and trashedAt are back',
    );
    expect(restored.selectedId, before.selectedId);
    expect(restored.openId, before.openId);
    expect(restored.storedIds, before.storedIds);

    // The audit log. The wipe record is still there, and every entry that was
    // in the backup is back: the test fails if any one is missing. Entries are
    // compared by content (ids are local counters and are not kept).
    String entryKey(AgentActionAuditEntry e) => [
      e.timestamp.millisecondsSinceEpoch,
      e.action,
      e.dataTouched,
      e.authorizationStatus,
      e.outcome,
      e.agentId,
      e.authorizedBy,
      e.detailsJson,
    ].join('|');
    final auditEntriesAfterRestore = await audit.list();
    final auditAfterRestore = auditEntriesAfterRestore
        .map((e) => e.action)
        .toList();
    expect(auditAfterRestore, containsAll(auditAfterWipe));
    expect(
      auditAfterRestore
          .where((a) => a == LocalAgentDataPortabilityService.wipeAuditAction)
          .length,
      1,
      reason: 'the post-wipe record is kept once, not duplicated',
    );
    final restoredKeys = auditEntriesAfterRestore.map(entryKey).toList();
    final lostEntries = [
      for (final e in auditAtBackup)
        if (!restoredKeys.contains(entryKey(e))) '${e.action} @ ${e.timestamp}',
    ];
    // ignore: avoid_print
    print(
      'E2E audit entries in the backup: ${auditAtBackup.length}, '
      'missing after restore: $lostEntries',
    );
    expect(
      lostEntries,
      isEmpty,
      reason: 'every audit entry of the verified backup must be restored',
    );
    expect(
      auditEntriesAfterRestore.length,
      auditAtBackup.length + 1,
      reason: 'backup entries plus the one post-wipe record, no duplicates',
    );

    // A restart sees the same thing.
    disposeChat();
    chatDisposed = false;
    chat = await startChat();
    final restarted = await _View.of(chat, store);
    expect(restarted.active, before.active);
    expect(restarted.trashed, before.trashed);
    expect(restarted.openId, before.openId);

    // The restored chat still works against the runtime.
    await chat.sendMessage('After the restore');
    await _until(
      () => chat.currentConversation!.messages.any(
        (m) => m.content == 'Fake Hermes reply to: After the restore',
      ),
      what: 'a reply after the restore',
    );
    // The turn starts one transcript read afterwards. Let it finish before the
    // chat service is disposed, or its result lands on a disposed service.
    await _until(
      () => fake.requests.contains(
        'GET /api/sessions/${fake.lastSessionId}/messages',
      ),
      what: 'the transcript read after the turn',
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));

    // ----------------------------------------------------------- J6: export
    // The service is wired as in lib/di/locator.dart: conversations come from
    // the channel store, and the delete clears the channel store, the
    // encrypted conversation file store and the app capture folder.
    final localConversations = LocalConversationStorage(
      documentsDirectory: () async => temp,
      keyVault: vault,
    );
    final tempBase = Directory('${appDir.path}/os-temp')..createSync();
    final supportBase = Directory('${appDir.path}/os-support')..createSync();
    AppTempFiles.baseDirectoryOverride = () async => tempBase;
    AppTempFiles.fallbackBaseDirectoryOverride = () async => supportBase;
    addTearDown(() {
      AppTempFiles.baseDirectoryOverride = null;
      AppTempFiles.fallbackBaseDirectoryOverride = null;
    });
    final portabilityAll = LocalAgentDataPortabilityService(
      brain: brain,
      exportConversations: () async {
        final stored = await store.loadAll();
        return <String, dynamic>{
          'export_date': DateTime.now().toIso8601String(),
          'total_conversations': stored.length,
          'conversations': stored.map((c) => c.toJson()).toList(),
        };
      },
      clearConversations: () async {
        await store.clear();
        await localConversations.clearAll();
      },
      listRemainingConversationFiles:
          localConversations.listExistingConversationDataPaths,
      resetChatState: () => chat.resetAfterLocalDataWipe(),
      clearPlainFiles: [AppTempFiles.deleteAll],
      listRemainingPlainFiles: [AppTempFiles.listRemaining],
      audit: audit,
    );

    final exportJson = await portabilityAll.exportAllToJson();
    final exportFile = File(
      '${appDir.path}/${portabilityAll.generateExportFilename()}',
    );
    await exportFile.writeAsString(exportJson);
    expect(exportFile.existsSync(), isTrue, reason: 'the export file exists');
    final exported =
        jsonDecode(await exportFile.readAsString()) as Map<String, dynamic>;
    expect(exported['format'], LocalAgentDataPortabilityService.exportFormat);
    expect(exported['version'], LocalAgentDataPortabilityService.exportVersion);
    final conversationsFile =
        exported['conversationsFile'] as Map<String, dynamic>;
    final exportedConversations =
        (conversationsFile['conversations'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
    final exportedText = jsonEncode(exportedConversations);
    expect(exportedText, contains('Hello from the e2e test'));
    expect(
      exportedText,
      contains('Fake Hermes reply to: Hello from the e2e test'),
    );
    expect(exportedText, contains('A question about taxes'));
    expect(
      exportedText,
      contains('After the restore'),
      reason: 'the export holds the newest message too',
    );
    expect(exportedText, contains('Taxes'));
    expect(
      exportedText,
      contains('Old plans'),
      reason: 'a conversation in Trash is exported too',
    );
    expect(
      exportedConversations.length,
      conversationsFile['total_conversations'],
    );
    expect(
      exportedConversations.length,
      (await store.loadAll()).length,
      reason: 'every stored conversation is exported',
    );
    final exportedAudit =
        (exported['tables']
                as Map<String, dynamic>)['agent_action_audit_entries']
            as List<dynamic>;
    expect(
      exportedAudit.map((e) => (e as Map)['action']),
      contains('e2e_marker'),
      reason: 'the audit log is part of the export',
    );

    // ----------------------------------------------------------- J6: delete
    // Real files the delete must remove: the encrypted conversation file with
    // its key, and a capture in the app capture folder. A file of another
    // program in the same temp folder must stay.
    await localConversations.saveConversations(chat.activeChannels.toList());
    final captureFile = File(await AppTempFiles.newPath('capture', 'png'));
    await captureFile.writeAsBytes([1, 2, 3]);
    final foreignFile = File('${tempBase.path}/other_program.tmp')
      ..writeAsStringSync('not ours');
    final filesBefore = await localConversations
        .listExistingConversationDataPaths();
    expect(filesBefore, isNotEmpty, reason: 'a conversation file exists');
    expect(
      File(filesBefore.first).readAsStringSync(),
      isNot(contains('Hello from the e2e test')),
      reason: 'the conversation file is encrypted',
    );
    expect(captureFile.existsSync(), isTrue);
    expect(vault.store, isNotEmpty, reason: 'the conversation key is stored');
    expect(await store.loadAll(), isNotEmpty);

    final deleted = await portabilityAll.deleteAllLocalAgentData();
    expect(deleted.verifiedEmpty, isTrue, reason: '${deleted.verification}');
    expect(deleted.conversationsCleared, isTrue);
    expect(deleted.verification.remainingConversationFiles, isEmpty);
    expect(deleted.verification.remainingPlainFiles, isEmpty);
    // Checked independently of the service's own report.
    for (final path in filesBefore) {
      expect(File(path).existsSync(), isFalse, reason: '$path must be gone');
    }
    expect(
      await localConversations.listExistingConversationDataPaths(),
      isEmpty,
    );
    expect(captureFile.existsSync(), isFalse);
    expect(
      captureFile.parent.existsSync(),
      isFalse,
      reason: 'the capture folder is gone',
    );
    expect(
      foreignFile.existsSync(),
      isTrue,
      reason: 'files of other programs are left alone',
    );
    expect(vault.store, isEmpty, reason: 'the conversation key is deleted');
    expect(await store.loadAll(), isEmpty, reason: 'channel rows are gone');
    final countsAfter = await brain.countAllTableRows();
    for (final name in LocalBrain.userContentTableNames) {
      if (name == 'agent_action_audit_entries') continue;
      expect(countsAfter[name] ?? 0, 0, reason: 'table $name is empty');
    }
    expect((await audit.list()).map((e) => e.action).toSet(), {
      LocalAgentDataPortabilityService.wipeAuditAction,
    }, reason: 'only the delete record is left in the audit log');
    expect(chat.trashedChannels, isEmpty);
    expect(
      chat.currentConversation!.messages.map((m) => m.content),
      isNot(contains('Hello from the e2e test')),
    );
    // An export after the delete holds none of the chat.
    final exportAfter = await portabilityAll.exportAllToJson();
    for (final text in [
      'Hello from the e2e test',
      'A question about taxes',
      'Taxes',
      'Old plans',
      'After the restore',
    ]) {
      expect(exportAfter, isNot(contains(text)), reason: '"$text" is deleted');
    }
    // ignore: avoid_print
    print(
      'E2E J6 export: ${exportedConversations.length} conversations, '
      '${exportFile.lengthSync()} bytes; delete verifiedEmpty='
      '${deleted.verifiedEmpty}',
    );

    disposeChat();
    // ignore: avoid_print
    print('E2E OK. Fake Hermes saw: ${fake.requests.toSet().toList()..sort()}');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
