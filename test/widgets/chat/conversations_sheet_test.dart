import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/conversation.dart';
import 'package:pistisai/models/message.dart';
import 'package:pistisai/services/agent_session/channel_store.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:pistisai/widgets/chat/conversations_sheet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_services.dart';

class _Vault implements LocalBrainKeyVault {
  final Map<String, String> _values = {};
  @override
  Future<String?> read(String key) async => _values[key];
  @override
  Future<void> write(String key, String value) async => _values[key] = value;
  @override
  Future<void> delete(String key) async => _values.remove(key);
}

/// No file access: widget tests cannot wait on real file I/O.
class _NoFileStorage extends LocalConversationStorage {
  _NoFileStorage() : super(keyVault: _Vault());

  @override
  Future<List<String>> retire() async => const [];

  @override
  Future<bool> hasUnreadableArchive() async => false;

  @override
  Future<List<Conversation>> loadConversations() async => const [];
}

Conversation _topic(String id, String title, {bool trashed = false}) {
  final base = Conversation.create(id: id, title: title)
      .addMessage(Message.user(content: 'hello $id'));
  return trashed ? base.moveToTrash(DateTime.now()) : base;
}

late InMemoryChannelStore _store;

Future<StreamingChatService> _service(
  WidgetTester tester,
  List<Conversation> seed,
) async {
  final store = _store = InMemoryChannelStore();
  await store.replaceAll([
    Conversation.mainChannel(model: 'm', agentName: 'Agent')
        .addMessage(Message.user(content: 'main hello')),
    ...seed,
  ]);
  // Built and awaited in the real zone: storage opens files.
  final chat = (await tester.runAsync(() async {
    final created = StreamingChatService(
      ConnectionManagerService(
        hermesStreamingService: HermesStreamingService(
          baseUrl: 'http://127.0.0.1:1',
        ),
        autoDetectOnInitialize: false,
      ),
      createMockAuthService(),
      storageService: ConversationStorageService(
        channelStore: store,
        localStorage: _NoFileStorage(),
      ),
    );
    for (var i = 0; i < 100 && !created.isStorageReady; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return created;
  }))!;
  addTearDown(chat.dispose);
  expect(chat.isStorageReady, isTrue);
  return chat;
}

/// The service runs in the real zone, so give it real time before pumping.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _pump(
  WidgetTester tester,
  StreamingChatService chat, {
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<StreamingChatService>.value(
      value: chat,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showConversationsSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await _settle(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDown(() {
    if (di.serviceLocator.isRegistered<ApprovalGateService>()) {
      di.serviceLocator.unregister<ApprovalGateService>();
    }
  });

  testWidgets('lists every conversation and opens the one tapped',
      (tester) async {
    final chat = await _service(tester, [
      _topic('t1', 'Taxes'),
      _topic('t2', 'Trip'),
    ]);
    await _pump(tester, chat);

    expect(find.byKey(const Key('conversation-pistisai')), findsOneWidget);
    expect(find.text('Taxes'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.textContaining('Main'), findsOneWidget);

    await tester.tap(find.byKey(const Key('conversation-t2')));
    await _settle(tester);
    expect(chat.currentConversation!.channelId, 't2');
    expect(chat.currentConversation!.messages.length, 1);
    // The choice is saved for the next start.
    expect(await _store.selectedChannelId(), 't2');
  });

  testWidgets('the main conversation has no Move to Trash entry',
      (tester) async {
    final chat = await _service(tester, [_topic('t1', 'Taxes')]);
    await _pump(tester, chat);

    await tester.tap(find.byKey(const Key('conversation-menu-pistisai')));
    await _settle(tester);
    expect(find.text('Rename'), findsOneWidget);
    expect(find.text('Move to Trash'), findsNothing);
  });

  testWidgets('rename, Trash and restore, with a truthful runtime note',
      (tester) async {
    final chat = await _service(tester, [_topic('t1', 'Taxes')]);
    await _pump(tester, chat);

    await tester.tap(find.byKey(const Key('conversation-menu-t1')));
    await _settle(tester);
    await tester.tap(find.text('Rename'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const Key('conversation-rename-field')),
      'Taxes 2026',
    );
    await tester.tap(find.byKey(const Key('conversation-rename-save')));
    await _settle(tester);
    expect(find.text('Taxes 2026'), findsOneWidget);

    await tester.tap(find.byKey(const Key('conversation-menu-t1')));
    await _settle(tester);
    await tester.tap(find.text('Move to Trash'));
    await _settle(tester);

    expect(find.byKey(const Key('conversation-t1')), findsNothing);
    // The note says what was and was not trashed.
    expect(
        find.textContaining('Moved to Trash on this device'), findsOneWidget);
    expect(find.textContaining('keeps its own copy'), findsOneWidget);

    await tester.tap(find.byKey(const Key('conversations-trash')));
    await _settle(tester);
    expect(find.byKey(const Key('trashed-t1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('restore-t1')));
    await _settle(tester);
    expect(find.byKey(const Key('conversation-t1')), findsOneWidget);
    expect(find.byKey(const Key('trashed-t1')), findsNothing);
  });

  testWidgets('purge waits for approval, then says what was removed',
      (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    di.serviceLocator.registerSingleton<ApprovalGateService>(gate);
    final chat = await _service(tester, [_topic('t1', 'Taxes', trashed: true)]);
    await _pump(tester, chat);

    await tester.tap(find.byKey(const Key('conversations-trash')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('purge-t1')));
    await _settle(tester);

    // Nothing is removed until a person approves.
    expect(gate.pendingRequests, hasLength(1));
    expect(gate.pendingRequests.single.workflowId, 'conversation.purge');
    expect(gate.pendingRequests.single.summary, contains('Taxes'));
    expect(find.byKey(const Key('trashed-t1')), findsOneWidget);

    gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
    await _settle(tester);

    expect(find.byKey(const Key('trashed-t1')), findsNothing);
    expect(
      find.textContaining('No runtime copy was linked to it'),
      findsOneWidget,
    );
    expect(gate.auditTrail.last.verdict, ApprovalVerdict.approved);
  });

  testWidgets('a denied purge keeps the conversation and says so',
      (tester) async {
    final gate = ApprovalGateService();
    addTearDown(gate.dispose);
    di.serviceLocator.registerSingleton<ApprovalGateService>(gate);
    final chat = await _service(tester, [_topic('t1', 'Taxes', trashed: true)]);
    await _pump(tester, chat);

    await tester.tap(find.byKey(const Key('conversations-trash')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('purge-t1')));
    await _settle(tester);
    gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.denied);
    await _settle(tester);

    expect(find.byKey(const Key('trashed-t1')), findsOneWidget);
    expect(find.textContaining('Not deleted'), findsOneWidget);
  });

  testWidgets('the sheet is translated to French', (tester) async {
    final chat = await _service(tester, [_topic('t1', 'Taxes')]);
    await _pump(tester, chat, locale: const Locale('fr'));
    expect(find.text('Nouvelle conversation'), findsOneWidget);
    expect(find.textContaining('Corbeille'), findsOneWidget);
  });
}
