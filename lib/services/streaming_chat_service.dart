import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';
import '../models/agent_event.dart';
import '../models/conversation.dart';
import '../models/message.dart';
import '../models/streaming_message.dart';

import 'streaming_service.dart';
import '../database/drift_local_brain.dart'
    hide AgentEvent, Conversation, Message;
import 'agent_session/channel_store.dart';
import 'agent_session/conversation_trash.dart';
import 'approval_gate_service.dart';
import 'agent_session/drift_channel_store.dart';
import 'agent_session/conversation_runtime_session_store.dart';
import 'agent_session/channel_commands.dart';
import 'agent_session/legacy_history_import.dart';
import 'agent_session/harness_adapter.dart';
import 'agent_session/harness_event.dart';
import 'agent_session/hermes_harness_adapter.dart';
import 'knowledge/knowledge_base_service.dart';
import 'knowledge/knowledge_chat_context.dart';
import 'agent_session/runtime_session_map.dart';
import 'agent_session/tool_approval_coordinator.dart';
import 'hermes/hermes_streaming_service.dart';
import 'hermes/transcript_import_floor.dart';
import 'streaming_content_update.dart';

import 'connection_manager_service.dart';
import 'conversation_storage_service.dart';
import 'settings_preference_service.dart';
import 'auth_service.dart';
import '../brand/brand_copy.dart';
import 'agent_display_name.dart';
import 'agent_action_audit_service.dart';
import 'avatar/avatar_state_service.dart';
import '../di/locator.dart' as di;
import '../utils/logger.dart';

/// User-facing chat error. Never include Dart exception types.
String userFacingChatError(Object error, {required bool isConnected}) {
  if (!isConnected) {
    return 'No agent runtime connected. Open Settings to configure Hermes or another gateway.';
  }
  final raw = error.toString();
  if (error is TimeoutException || raw.contains('TimeoutException')) {
    return 'The agent did not respond in time. Check that your runtime is running and try again.';
  }
  return 'The agent could not complete that request. Check Settings and try again.';
}

/// User-facing text for a run that completed without any assistant content.
///
/// Separate from [userFacingChatError] because an empty reply is a distinct
/// outcome: the placeholder is removed, so the user must still get a row.
String userFacingEmptyReply() =>
    'The agent finished without a reply. Check the runtime and try again.';

/// Metadata key on a local message that records the runtime's id for the
/// same turn, so later syncs recognise it without comparing text again.
const String runtimeMessageIdKey = 'runtime_message_id';

/// Harness name used for the Hermes session mapping on a conversation.
const String hermesHarness = hermesHarnessId;

/// A history row from a harness adapter as a local chat message, in the
/// form the Hermes transcript reader produced before the adapter existed.
Message messageFromHarness(HarnessMessage message, String harnessId) {
  final role = switch (message.role) {
    HarnessRole.user => MessageRole.user,
    HarnessRole.assistant => MessageRole.assistant,
    HarnessRole.system || HarnessRole.tool => MessageRole.system,
  };
  return Message(
    id: message.id,
    // The agent keeps a turn as sent, document block included (#1178).
    content: role == MessageRole.user
        ? KnowledgeChatContext.stripBlock(message.content)
        : message.content,
    role: role,
    timestamp: message.createdAt.toLocal(),
    model: role == MessageRole.assistant ? '$harnessId-agent' : null,
  );
}

/// Adds runtime transcript rows that the local thread does not have yet.
///
/// The local thread is the source of truth (#1065): its rows are never
/// removed or reordered, and rows written on this device keep their text.
/// A runtime row is already present when:
/// - a local row has its id, or records it under [runtimeMessageIdKey];
/// - or a local row written on this device has the same role and text
///   within [matchWindow] (the runtime stored the same turn under its own
///   id). That local row is then linked to the runtime id.
///
/// Rows that came from the runtime are refreshed when the runtime's copy
/// grew (a reply still being written when it was first imported). A linked
/// local reply is extended the same way. The local welcome row is dropped
/// when the thread has no turns yet and the runtime brings some.
///
/// Returns the new list and whether anything changed.
({List<Message> messages, bool changed}) appendRuntimeTranscript({
  required List<Message> local,
  required List<Message> runtime,
  Duration matchWindow = const Duration(minutes: 15),
}) {
  if (runtime.isEmpty) return (messages: local, changed: false);
  final result = List<Message>.from(local);
  final runtimeIds = {for (final message in runtime) message.id};
  final indexByRuntimeId = <String, int>{};
  for (int i = 0; i < result.length; i++) {
    final linked = result[i].metadata?[runtimeMessageIdKey];
    if (linked is String) indexByRuntimeId[linked] = i;
    if (runtimeIds.contains(result[i].id)) {
      indexByRuntimeId[result[i].id] = i;
    }
  }

  bool changed = false;
  final appended = <Message>[];
  for (final row in runtime) {
    final index = indexByRuntimeId[row.id] ??
        _localTwinIndex(result, row, runtimeIds, matchWindow);
    if (index == null) {
      appended.add(row.copyWith(
        metadata: {...?row.metadata, runtimeMessageIdKey: row.id},
      ));
      continue;
    }
    final current = result[index];
    var next = current;
    if (current.metadata?[runtimeMessageIdKey] != row.id) {
      next = next.copyWith(
        metadata: {...?current.metadata, runtimeMessageIdKey: row.id},
      );
    }
    final fromRuntime = current.id == row.id;
    final grew = row.content != current.content &&
        row.content.startsWith(current.content);
    if (current.role == row.role &&
        (fromRuntime || current.isAssistant) &&
        grew) {
      next = next.copyWith(content: row.content);
    }
    if (!identical(next, current)) {
      result[index] = next;
      indexByRuntimeId[row.id] = index;
      changed = true;
    }
  }

  if (appended.isEmpty) return (messages: result, changed: changed);
  final hasTurns = result.any((m) => m.isUser || m.isAssistant);
  return (
    messages: [
      ...hasTurns ? result : result.where((m) => !m.isSystem),
      ...appended,
    ],
    changed: true,
  );
}

/// Index of a local row written on this device that matches [row]: same
/// role, same text (a reply may since have grown on the runtime), close in
/// time, and not linked to a runtime row yet. The closest one wins.
int? _localTwinIndex(
  List<Message> local,
  Message row,
  Set<String> runtimeIds,
  Duration window,
) {
  if (row.isSystem) return null;
  final text = row.content.trim();
  int? best;
  Duration? bestGap;
  for (int i = 0; i < local.length; i++) {
    final candidate = local[i];
    if (candidate.role != row.role ||
        candidate.status != MessageStatus.sent ||
        runtimeIds.contains(candidate.id) ||
        candidate.metadata?[runtimeMessageIdKey] != null) {
      continue;
    }
    final mine = candidate.content.trim();
    final sameText = mine == text ||
        (row.isAssistant && mine.isNotEmpty && text.startsWith(mine));
    if (!sameText) continue;
    final gap = candidate.timestamp.difference(row.timestamp).abs();
    if (gap > window) continue;
    if (bestGap == null || gap < bestGap) {
      best = i;
      bestGap = gap;
    }
  }
  return best;
}

/// Enhanced chat service with real-time streaming support
///
/// Provides progressive message streaming, real-time UI updates,
/// and integration with the tunnel manager for connection routing.
class StreamingChatService extends ChangeNotifier {
  final ConnectionManagerService _connectionManager;
  final ConversationStorageService _storageService;

  StreamingChatService(
    this._connectionManager,
    AuthService authService, {
    ChannelStore? channelStore,
    ConversationStorageService? storageService,
    this._knowledgeContext,
  })  : _storageService = storageService ??
            ConversationStorageService(
              authService: authService,
              cloudAllowed: _cloudServicesEnabled,
              channelStore: channelStore ?? _registeredChannelStore(),
            ) {
    _initializeService();
    _bindAgentNameListener();
  }

  final KnowledgeChatContext? _knowledgeContext;

  /// The document lookup for chat turns (#1178): the injected one, else one
  /// over the registered knowledge service, else null (no documents).
  KnowledgeChatContext? _documents() {
    final injected = _knowledgeContext;
    if (injected != null) return injected;
    if (!di.serviceLocator.isRegistered<KnowledgeBaseService>() ||
        !di.serviceLocator.isRegistered<SettingsPreferenceService>()) {
      return null;
    }
    final knowledge = di.serviceLocator<KnowledgeBaseService>();
    final settings = di.serviceLocator<SettingsPreferenceService>();
    return KnowledgeChatContext(
      isEnabled: settings.isUseDocumentsInChatEnabled,
      cloudAllowed: settings.isCloudServicesEnabled,
      search: (query, limit) async =>
          (await knowledge.search(query, limit: limit)).results,
    );
  }

  /// What the current turn sent from the documents, for the reply's metadata.
  KnowledgeTurn _knowledgeTurn = const KnowledgeTurn.plain('');

  Map<String, Object> _knowledgeMetadata() {
    final turn = _knowledgeTurn;
    return {
      if (turn.sources.isNotEmpty)
        'knowledge_sources': [for (final s in turn.sources) s.toJson()],
      if (turn.notice != null) 'knowledge_notice': turn.notice!.name,
    };
  }

  /// The Drift database, when the app has registered one. Tests that do not
  /// register [LocalBrain] keep the JSON file path.
  static ChannelStore? _registeredChannelStore() {
    if (!di.serviceLocator.isRegistered<LocalBrain>()) return null;
    return DriftChannelStore(di.serviceLocator<LocalBrain>());
  }

  /// Reads the cloud-services switch at each call (off by default, and off
  /// when settings are not registered), so chat history is uploaded only
  /// while the user has it on.
  static Future<bool> _cloudServicesEnabled() async {
    if (!di.serviceLocator.isRegistered<SettingsPreferenceService>()) {
      return false;
    }
    return di.serviceLocator<SettingsPreferenceService>()
        .isCloudServicesEnabled();
  }

  /// Every channel this device has stored. [_mainChannel] is the one on screen.
  final List<Conversation> _channels = [];

  /// The one conversation on screen, kept in the local store (the source of
  /// truth). The runtime transcript only adds rows this device does not have yet.
  Conversation? _mainChannel;

  /// Runtime session ids per channel, saved on [_mainChannel]. Loaded with
  /// the conversation; null until then.
  RuntimeSessionMap? _runtimeSessions;
  HermesHarnessAdapter? _hermesAdapterCache;
  ToolApprovalCoordinator? _toolApprovals;

  /// Refusals made without a person pressing Deny during the current turn,
  /// shown in the reply so they are not only in the audit log (#1188).
  final List<Map<String, dynamic>> _approvalNotices = [];
  Timer? _sharedChannelTimer;

  /// Set by [dispose]. A transcript read that finishes afterwards must not
  /// touch the service (#1212).
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }
  bool _syncingSharedChannel = false;
  String? _channelSyncError;
  AvatarStateService? _avatarState;

  String? _selectedModel;
  bool _isLoading = false;
  bool _isStreaming = false;
  bool _storageReady = false;

  // Streaming state
  final BehaviorSubject<String> _streamingContentSubject =
      BehaviorSubject<String>.seeded('');
  final BehaviorSubject<String> _streamingReasoningSubject =
      BehaviorSubject<String>.seeded('');
  StreamSubscription<StreamingMessage>? _currentStreamSubscription;
  String _currentStreamingMessageId = '';

  /// Fallback: if no message.delta events were emitted but run.completed
  /// had output, store it here so _handleStreamingComplete can use it.
  String _runCompletedOutput = '';

  // Agent event state (tool calls, lifecycle)
  StreamSubscription<AgentEvent>? _agentEventSubscription;
  final List<ToolCall> _activeToolCalls = [];
  final List<ToolCall> _completedToolCalls = [];
  bool _isAgentRunning = false;

  /// Completes when the adapter turn on screen is over, by its own end or
  /// by [stopGeneration]. Null when no adapter turn is running.
  Completer<void>? _adapterTurnDone;

  // Getters
  Conversation? get currentConversation => _mainChannel;
  List<Conversation> get channels => List.unmodifiable(_channels);

  /// Conversations not in Trash: the main conversation first, then the
  /// others, most recently updated first.
  List<Conversation> get activeChannels {
    final list = _channels.where((c) => !c.isTrashed).toList()
      ..sort((a, b) {
        if (_isMain(a) != _isMain(b)) return _isMain(a) ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return List.unmodifiable(list);
  }

  /// Conversations in Trash, most recently trashed first.
  List<Conversation> get trashedChannels {
    final list = _channels.where((c) => c.isTrashed).toList()
      ..sort((a, b) => b.trashedAt!.compareTo(a.trashedAt!));
    return List.unmodifiable(list);
  }

  static bool _isMain(Conversation c) =>
      c.channelId == Conversation.pistisaiChannelId;
  String? get selectedModel => _selectedModel;
  bool get isLoading => _isLoading;

  /// True when stopping a reply really stops the agent in its runtime. When
  /// false, [stopGeneration] only stops showing the reply and the runtime
  /// may keep working. The label of the stop button follows this.
  bool get canCancelRuntime => _harnessAdapter()?.capabilities.cancel ?? false;
  bool get isStreaming => _isStreaming;
  bool get hasConversations => _mainChannel != null;
  bool get isStorageReady => _storageReady;

  /// Set when the last shared-channel sync failed (fetch returned null).
  /// Cleared after a successful sync. Surfaced in the chat header.
  String? get channelSyncError => _channelSyncError;

  /// Called after the chat history was saved. Used by the avatar to record
  /// progress once an exchange is complete; must not throw.
  void Function(Conversation conversation)? onConversationSaved;

  /// True after a save of the chat history failed (for example the OS
  /// keystore is unavailable), until a later save succeeds.
  bool get historyNotSaved => _historyNotSaved;
  bool _historyNotSaved = false;

  /// Stream of current streaming content for real-time UI updates
  Stream<String> get streamingContentStream => _streamingContentSubject.stream;

  /// Stream of current streaming reasoning for real-time UI updates
  Stream<String> get streamingReasoningStream =>
      _streamingReasoningSubject.stream;

  /// Whether the agent is currently running a tool.
  bool get isAgentRunning => _isAgentRunning;

  /// Tool calls currently in progress.
  List<ToolCall> get activeToolCalls => List.unmodifiable(_activeToolCalls);

  /// Tool calls that completed during this streaming session.
  List<ToolCall> get completedToolCalls =>
      List.unmodifiable(_completedToolCalls);

  /// All tool calls (active + completed) for this streaming session.
  List<ToolCall> get allToolCalls => [
        ..._completedToolCalls,
        ..._activeToolCalls,
      ];

  /// Initialize the service
  void _initializeService() {
    // Initialize storage service and load conversations
    _initializeStorage();

    // Listen to connection manager changes
    _connectionManager.addListener(_onConnectionManagerChanged);
  }

  /// Initialize storage service and load conversations
  Future<void> _initializeStorage() async {
    try {
      await _storageService.initialize();
      await _loadConversations();
      _startSharedChannelSync();
      appLogger.debug('[StreamingChat] Storage service initialized');
    } catch (e) {
      appLogger.error('[StreamingChat] Failed to initialize storage', error: e);
      // Fall back to in-memory conversations
      await _loadConversations();
    }
  }

  /// Handle connection manager changes
  void _onConnectionManagerChanged() {
    // Update available models when connections change
    final availableModels = _connectionManager.availableModels;
    if (availableModels.isNotEmpty) {
      // Auto-select first model if none selected
      if (_selectedModel == null) {
        _selectedModel = availableModels.first;
        appLogger.debug('[StreamingChat] Auto-selected model: $_selectedModel');
        notifyListeners();
      }
    }
    unawaited(_syncSharedChannel());
  }

  /// Load the main channel from storage
  ///
  /// With [rethrowErrors] a failed read throws and leaves the in-memory chat
  /// as it was, instead of replacing it with a fresh welcome conversation
  /// (which the next save would write over the stored history).
  Future<void> _loadConversations({bool rethrowErrors = false}) async {
    try {
      final loaded = await _storageService.loadConversations();

      if (loaded.isNotEmpty) {
        _channels
          ..clear()
          ..addAll(loaded);
        // Prefer the pistisai platform channel; ignore leftover main-channel
        // api_server test sessions so we never poll that harness id again.
        Conversation? existing;
        // The conversation open at the last run, when it is still there and
        // not in Trash; otherwise the main one (#1186).
        final selectedId = await _readSelectedChannelId();
        if (selectedId != null) {
          for (final conversation in loaded) {
            if (conversation.channelId == selectedId &&
                !conversation.isTrashed) {
              existing = conversation;
              break;
            }
          }
        }
        if (existing == null) {
          for (final conversation in loaded) {
            if (conversation.id == Conversation.pistisaiChannelId ||
                conversation.channelId == Conversation.pistisaiChannelId) {
              existing = conversation;
              break;
            }
          }
        }
        if (existing != null) {
          _mainChannel = existing;
          _applyAgentNameToMainChannel();
          appLogger.info(
            '[StreamingChat] Loaded pistisai channel '
            '(${existing.messages.length} messages)',
          );
        } else {
          appLogger.info(
            '[StreamingChat] No pistisai channel in storage — creating fresh '
            '(ignoring legacy main-channel if present)',
          );
          _createWelcomeConversation();
        }
      } else {
        _createWelcomeConversation();
      }
    } catch (e) {
      appLogger.error('[StreamingChat] Error loading conversations', error: e);
      if (rethrowErrors) rethrow;
      _createWelcomeConversation();
    }

    _hermesAdapterCache = null;
    _runtimeSessions = await RuntimeSessionMap.load(
      ConversationRuntimeSessionStore(
        read: () => _mainChannel,
        write: (updated) {
          _mainChannel = updated;
          _rememberChannel(updated);
        },
        readAll: () => _channels,
        writeChannel: _rememberChannel,
      ),
    );
    _storageReady = true;
    notifyListeners();
    unawaited(_importLegacyHermesHistoryOnce());
    unawaited(_syncSharedChannel());
  }

  void _rememberChannel(Conversation updated) {
    if (_mainChannel?.channelId == updated.channelId) {
      _mainChannel = updated;
    }
    final index = _channels.indexWhere(
      (conversation) => conversation.channelId == updated.channelId,
    );
    if (index == -1) {
      _channels.add(updated);
    } else {
      _channels[index] = updated;
    }
  }

  /// The harness adapter for the current streaming service: Hermes only
  /// today. Null for other services, or before the session map is loaded.
  HermesHarnessAdapter? _harnessAdapter() {
    final service = _getStreamingService();
    final sessions = _runtimeSessions;
    if (service is! HermesStreamingService || sessions == null) return null;
    final cached = _hermesAdapterCache;
    if (cached != null && identical(cached.service, service)) return cached;
    _wireToolApprovals(service);
    return _hermesAdapterCache =
        HermesHarnessAdapter(service, sessions: sessions, streamTurns: true);
  }

  /// Sends the tool approval requests of [service] to the approval gate, so a
  /// person answers them in the chat (#1188). Without the gate the service
  /// keeps no sink and denies every request.
  void _wireToolApprovals(HermesStreamingService service) {
    if (!di.serviceLocator.isRegistered<ApprovalGateService>()) {
      service.approvalSink = null;
      _toolApprovals = null;
      return;
    }
    final coordinator = _toolApprovals = ToolApprovalCoordinator(
      gate: di.serviceLocator<ApprovalGateService>(),
      respond: service.respondApproval,
      audit: () => di.serviceLocator.isRegistered<AgentActionAuditService>()
          ? di.serviceLocator<AgentActionAuditService>()
          : null,
      agentName: connectedAgentDisplayName,
      onNotice: _addApprovalNotice,
    );
    service.approvalSink = coordinator;
  }

  void _addApprovalNotice(ToolApprovalNotice notice) {
    if (!_isStreaming) return;
    _approvalNotices.add(notice.toJson());
    _updateStreamingMessageWithToolCalls();
    notifyListeners();
  }

  void _startSharedChannelSync() {
    _sharedChannelTimer ??= Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(_syncSharedChannel());
    });
  }

  /// Time of the last local data wipe. Runtime messages at or before it are
  /// not imported again, because the wipe cannot delete the runtime's copy.
  DateTime? _transcriptImportFloor;
  bool _transcriptImportFloorLoaded = false;

  Future<DateTime?> _loadTranscriptImportFloor() async {
    if (!_transcriptImportFloorLoaded) {
      final stored = await TranscriptImportFloorStore.read();
      if (!_transcriptImportFloorLoaded) {
        _transcriptImportFloor = stored;
        _transcriptImportFloorLoaded = true;
      }
    }
    return _transcriptImportFloor;
  }

  /// Add runtime transcript rows (other devices, proactive messages) that
  /// the local thread does not have yet. Local history is never replaced or
  /// removed (#1065). The harness adapter keeps the channel's runtime
  /// session mapping up to date; it is saved with the conversation.
  Future<void> _syncSharedChannel() async {
    // A send is in flight until its stream completes/errors. sendMessage()
    // clears _isStreaming in its finally block right after subscribing, so
    // also gate on the placeholder id; otherwise a harness merge drops the
    // just-sent user row / Thinking placeholder mid-turn.
    if (_isStreaming ||
        _currentStreamingMessageId.isNotEmpty ||
        _syncingSharedChannel ||
        _mainChannel == null) {
      return;
    }
    final HarnessAdapter? adapter = _harnessAdapter();
    if (adapter == null) return;

    _syncingSharedChannel = true;
    try {
      final channelId = _mainChannel!.channelId;
      final sessionsBefore = _mainChannel!.runtimeSessions;
      final floor = await _loadTranscriptImportFloor();
      List<Message>? harness;
      try {
        final history = await adapter.fetchHistory(channelId, since: floor);
        harness = [
          for (final row in history) messageFromHarness(row, adapter.harnessId),
        ];
      } on HarnessUnavailableException {
        harness = null;
      }
      if (_disposed) return;
      final mappingChanged = _mainChannel != null &&
          !mapEquals(sessionsBefore, _mainChannel!.runtimeSessions);
      if (mappingChanged && (harness == null || harness.isEmpty)) {
        await _saveConversationsAsync();
      }
      if (harness == null ||
          _mainChannel == null ||
          _isStreaming ||
          _currentStreamingMessageId.isNotEmpty) {
        if (harness == null && _mainChannel != null) {
          _setChannelSyncError(
            'Could not reach the hub transcript — check your connection.',
          );
        }
        return;
      }
      _setChannelSyncError(null);
      final merged = appendRuntimeTranscript(
        local: _mainChannel!.messages,
        runtime: harness,
      );
      if (!merged.changed) {
        if (mappingChanged) await _saveConversationsAsync();
        return;
      }
      _mainChannel = _mainChannel!.copyWith(
        messages: merged.messages,
        updatedAt: DateTime.now(),
      );
      _applyAgentNameToMainChannel(persist: false);
      await _saveConversationsAsync();
      notifyListeners();
    } finally {
      _syncingSharedChannel = false;
    }
  }

  void _setChannelSyncError(String? error) {
    if (_channelSyncError == error) return;
    _channelSyncError = error;
    notifyListeners();
  }

  /// Create a welcome conversation when no conversations exist
  void _createWelcomeConversation() {
    // Ensure we have a model selected before creating conversation
    final availableModels = _connectionManager.availableModels;
    final modelToUse = _selectedModel ??
        (availableModels.isNotEmpty ? availableModels.first : 'default');

    // Update selected model if it was null
    if (_selectedModel == null && availableModels.isNotEmpty) {
      _selectedModel = availableModels.first;
      appLogger.debug(
        '[StreamingChat] Auto-selected model for welcome conversation: $_selectedModel',
      );
    }

    _mainChannel = Conversation.mainChannel(
      model: modelToUse,
      agentName: configuredAgentName(),
    );

    final welcomeMessage = Message.system(
      content: BrandCopy.chatWelcome,
    );

    _mainChannel = _mainChannel!.addMessage(welcomeMessage);
    _rememberChannel(_mainChannel!);

    // Save the welcome conversation
    _saveConversations();
  }

  /// Save main channel to storage
  void _saveConversations() {
    _saveConversationsAsync().catchError((e) {
      appLogger.error('[StreamingChat] Error saving conversations', error: e);
    });
  }

  /// True between [prepareForRestore] and the end of the reload that follows
  /// a restore: the store is being replaced, so the in-memory chat must not
  /// be written over it.
  bool _savesPaused = false;
  final Set<Future<void>> _pendingSaves = {};

  Future<void> _saveConversationsAsync() {
    if (_savesPaused) {
      appLogger.info('[StreamingChat] Save skipped: a restore is in progress');
      return Future<void>.value();
    }
    final save = _writeConversations();
    _pendingSaves.add(save);
    return save.whenComplete(() => _pendingSaves.remove(save));
  }

  Future<void> _writeConversations() async {
    if (_mainChannel == null) return;
    _rememberChannel(_mainChannel!);
    try {
      await _storageService.saveConversations(List.of(_channels));
    } catch (e) {
      appLogger.error('[StreamingChat] Chat history not saved', error: e);
      if (!_historyNotSaved) {
        _historyNotSaved = true;
        notifyListeners();
      }
      return;
    }
    if (_historyNotSaved) {
      _historyNotSaved = false;
      notifyListeners();
    }
    try {
      onConversationSaved?.call(_mainChannel!);
    } catch (e) {
      appLogger.error('[StreamingChat] onConversationSaved failed', error: e);
    }
    appLogger.info(
      '[StreamingChat] Main channel saved (${_mainChannel!.messages.length} messages)',
    );
  }

  /// Opens a new topic channel. The previous channel and its messages stay
  /// in the hub store (#1067).
  void resetContext() {
    unawaited(startNewChannel());
  }

  /// Creates a topic channel and shows it.
  Future<void> startNewChannel() async {
    if (_mainChannel != null) _rememberChannel(_mainChannel!);
    final created = newTopicChannel(model: _selectedModel);
    _channels.add(created);
    _mainChannel = created;
    _channelSyncError = null;
    await _saveConversationsAsync();
    await _saveSelectedChannelId(created.channelId);
    notifyListeners();
  }

  // --- Conversation list, Trash and purge (#1186) --------------------------

  Future<String?> _readSelectedChannelId() async {
    try {
      return await _storageService.channelStore?.selectedChannelId();
    } catch (e) {
      appLogger.error('[StreamingChat] Could not read selection', error: e);
      return null;
    }
  }

  Future<void> _saveSelectedChannelId(String channelId) async {
    if (_savesPaused) return;
    try {
      await _storageService.channelStore?.saveSelectedChannelId(channelId);
    } catch (e) {
      appLogger.error('[StreamingChat] Could not save selection', error: e);
    }
  }

  Conversation? _findChannel(String channelId) {
    for (final c in _channels) {
      if (c.channelId == channelId) return c;
    }
    return null;
  }

  /// Shows [channelId] and remembers it for the next start. False when it is
  /// unknown, in Trash, or a reply is still arriving.
  Future<bool> openChannel(String channelId) async {
    final target = _findChannel(channelId);
    if (target == null || target.isTrashed) return false;
    if (_isStreaming || _isLoading || _currentStreamingMessageId.isNotEmpty) {
      return false;
    }
    if (_mainChannel?.channelId == channelId) return true;
    if (_mainChannel != null) _rememberChannel(_mainChannel!);
    _mainChannel = target;
    _channelSyncError = null;
    notifyListeners();
    await _saveSelectedChannelId(channelId);
    unawaited(_syncSharedChannel());
    return true;
  }

  /// Renames any conversation.
  Future<void> renameChannel(String channelId, String title) async {
    final trimmed = title.trim();
    final target = _findChannel(channelId);
    if (trimmed.isEmpty || target == null) return;
    _rememberChannel(target.updateTitle(trimmed));
    await _saveConversationsAsync();
    notifyListeners();
  }

  /// Moves a conversation to Trash on this device. It can be restored. The
  /// runtime's copy is not changed: Hermes has no Trash, so the transcript it
  /// holds stays until a purge ends the session. The main conversation stays.
  Future<TrashOutcome> moveToTrash(String channelId) async {
    final target = _findChannel(channelId);
    if (target == null || target.isTrashed) return TrashOutcome.notFound;
    if (_isMain(target)) return TrashOutcome.notAllowed;
    if (_mainChannel?.channelId == channelId) {
      // Cannot move away while a reply is arriving in it.
      if (!await openChannel(Conversation.pistisaiChannelId)) {
        return TrashOutcome.notAllowed;
      }
    }
    _rememberChannel(_findChannel(channelId)!.moveToTrash(DateTime.now()));
    await _saveConversationsAsync();
    notifyListeners();
    return TrashOutcome.trashed;
  }

  /// Brings a conversation back from Trash.
  Future<bool> restoreFromTrash(String channelId) async {
    final target = _findChannel(channelId);
    if (target == null || !target.isTrashed) return false;
    _rememberChannel(target.restoreFromTrash());
    await _saveConversationsAsync();
    notifyListeners();
    return true;
  }

  ApprovalGateService? _approvalGate() {
    if (!di.serviceLocator.isRegistered<ApprovalGateService>()) return null;
    return di.serviceLocator<ApprovalGateService>();
  }

  /// Permanently removes a conversation that is in Trash, after the user
  /// approves it through [ApprovalGateService] (which writes the audit
  /// entry). Removes its local rows, asks the runtime to end its own session
  /// for the conversation, and reports what happened to that copy.
  /// [approvalTitle] and [approvalSummary] are the localized texts shown in
  /// the approval prompt.
  Future<PurgeResult> purgeConversation(
    String channelId, {
    required String approvalTitle,
    required String approvalSummary,
    ApprovalGateService? gate,
  }) async {
    final target = _findChannel(channelId);
    if (target == null) return const PurgeResult(PurgeStatus.notFound);
    if (!target.isTrashed) return const PurgeResult(PurgeStatus.notInTrash);
    final approvals = gate ?? _approvalGate();
    if (approvals == null) {
      return const PurgeResult(PurgeStatus.approvalUnavailable);
    }
    final decision = await approvals.requestApproval(
      approvals.createAction(
        category: CriticalActionCategory.custom,
        title: approvalTitle,
        summary: approvalSummary,
        details: {
          'channelId': target.channelId,
          'messages': target.messages.length,
        },
        workflowId: 'conversation.purge',
        actionType: 'delete',
        requiresApproval: true,
      ),
    );
    if (decision.verdict != ApprovalVerdict.approved) {
      return const PurgeResult(PurgeStatus.denied);
    }

    final runtime = await _endRuntimeCopy(target);
    await _storageService.deleteConversation(target.id);
    // The row key is the channel id; make sure it is gone for any id shape.
    await _storageService.channelStore?.delete(target.channelId);
    _channels.removeWhere((c) => c.channelId == channelId);
    await _saveConversationsAsync();
    notifyListeners();
    return PurgeResult(PurgeStatus.purged, runtimeCopy: runtime);
  }

  Future<RuntimeCopyOutcome> _endRuntimeCopy(Conversation target) async {
    if (target.runtimeSessions.isEmpty) return RuntimeCopyOutcome.none;
    final adapter = _harnessAdapter();
    if (adapter == null) return RuntimeCopyOutcome.notReached;
    try {
      await adapter.resetChannel(target.channelId);
      return RuntimeCopyOutcome.ended;
    } catch (e) {
      appLogger.error('[StreamingChat] Runtime copy not ended', error: e);
      return RuntimeCopyOutcome.notReached;
    }
  }

  /// Ends the harness session for the channel on screen. Local messages stay.
  Future<void> resetCurrentChannel() async {
    final channel = _mainChannel;
    if (channel == null) return;
    final adapter = _harnessAdapter();
    if (adapter != null) {
      try {
        await adapter.resetChannel(channel.channelId);
      } on UnsupportedError {
        await adapter.forgetRuntimeSession(channel.channelId);
      }
    }
    _mainChannel = channel.addMessage(
      Message.system(content: BrandCopy.channelResetNote),
    );
    await _saveConversationsAsync();
    notifyListeners();
  }

  /// Copies the legacy Hermes pistisai transcript into the direct channel
  /// once, skipping rows at or before a local wipe (#1067, Q2).
  Future<void> _importLegacyHermesHistoryOnce() async {
    final channel = _mainChannel;
    final store = _storageService.channelStore;
    if (channel == null ||
        store == null ||
        channel.channelId != Conversation.pistisaiChannelId) {
      return;
    }
    if (await store.isHermesHistoryImported(channel.channelId)) return;
    final service = _getStreamingService();
    if (service is! HermesStreamingService) return;
    final floor = await _loadTranscriptImportFloor();
    final transcript = await service.fetchLegacyPistisaiTranscript();
    final selected = legacyHistoryToImport(
      alreadyImported: false,
      transcript: transcript,
      floor: floor,
    );
    if (selected == null) return;
    if (selected.isNotEmpty && _mainChannel != null) {
      final merged = appendRuntimeTranscript(
        local: _mainChannel!.messages,
        runtime: selected,
      );
      if (merged.changed) {
        _mainChannel = _mainChannel!.copyWith(
          messages: merged.messages,
          updatedAt: DateTime.now(),
        );
        await _saveConversationsAsync();
        notifyListeners();
      }
    }
    await store.markHermesHistoryImported(channel.channelId);
  }

  /// Update conversation title
  void updateConversationTitle(Conversation conversation, String newTitle) {
    if (_mainChannel != null && _mainChannel!.id == conversation.id) {
      _mainChannel = _mainChannel!.updateTitle(newTitle);
      _saveConversations();
      notifyListeners();
      return;
    }
    unawaited(renameChannel(conversation.channelId, newTitle));
  }

  /// Set the selected model
  void setSelectedModel(String model) {
    _selectedModel = model;

    // Update main channel's default model
    if (_mainChannel != null) {
      _mainChannel = _mainChannel!.updateModel(model);
    }

    notifyListeners();
  }

  /// Send a message with streaming support.
  /// /new or /reset stay on the shared conversation.
  Future<void> sendMessage(String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty || _mainChannel == null) return;

    // Handle /new and /reset as channel operations (#1067).
    if (channelCommandFor(trimmed) == ChannelCommand.newChannel) {
      await startNewChannel();
      return;
    }
    if (channelCommandFor(trimmed) == ChannelCommand.resetChannel) {
      await resetCurrentChannel();
      return;
    }

    if (_selectedModel == null) {
      // Use gateway default model - don't require model selection
      appLogger
          .debug('[StreamingChat] No model selected, using gateway default');
    }

    // Cancel any ongoing streaming
    _cancelCurrentStream();
    _knowledgeTurn = const KnowledgeTurn.plain('');

    _setLoading(true);
    _setStreaming(false);

    try {
      // Add user message
      final userMessage = Message.user(content: content.trim());
      _addMessageToCurrentConversation(userMessage);

      // Add streaming message placeholder for assistant
      final streamingModel = _selectedModel ?? 'default';
      final streamingMessage = Message.streaming(model: streamingModel);
      _addMessageToCurrentConversation(streamingMessage);
      _currentStreamingMessageId = streamingMessage.id;

      // Get conversation history for context
      final history = _buildMessageHistory();

      // Get streaming service
      final streamingService = _getStreamingService();
      if (streamingService == null) {
        appLogger.warning(
          '[StreamingChat] No streaming service available, falling back to non-streaming chat',
        );
        if (_mainChannel != null && _mainChannel!.messages.isNotEmpty) {
          final lastMessage = _mainChannel!.messages.last;
          if (lastMessage.isStreaming) {
            _removeLastMessage();
          }
        }
        await _fallbackToNonStreamingChat(content.trim());
        return;
      }

      // Start streaming
      _setStreaming(true);
      _streamingContentSubject.add('');
      _streamingReasoningSubject.add('');
      _activeToolCalls.clear();
      _completedToolCalls.clear();
      _approvalNotices.clear();
      _isAgentRunning = false;

      // If the streaming service is Hermes, the adapter owns the turn.
      final adapter = _harnessAdapter();
      if (adapter != null) {
        _setStreaming(true);
        _streamingContentSubject.add('');
        _streamingReasoningSubject.add('');
        _activeToolCalls.clear();
        _completedToolCalls.clear();
        _approvalNotices.clear();
        _isAgentRunning = false;
        _subscribeToAgentEvents(streamingService);
        // Passages from the permitted folders, only when the person turned
        // "Use my documents" on and the consent rules allow it (#1178).
        final documents = _documents();
        _knowledgeTurn = documents == null
            ? KnowledgeTurn.plain(content.trim())
            : await documents.prepare(content.trim());
        await _sendViaAdapter(
          adapter: adapter,
          content: _knowledgeTurn.prompt,
          model: streamingModel,
        );
        return;
      }

      final conversationId = _mainChannel!.id;
      final messageStream = streamingService.streamResponse(
        prompt: content.trim(),
        model: streamingModel,
        conversationId: conversationId,
        history: history,
      );

      // Listen to streaming messages
      _currentStreamSubscription = messageStream.listen(
        _handleStreamingMessage,
        onError: _handleStreamingError,
        onDone: _handleStreamingComplete,
      );
    } catch (e) {
      appLogger.error('[StreamingChat] Error in sendMessage', error: e);

      // Remove streaming message if it was added
      if (_mainChannel != null && _mainChannel!.messages.isNotEmpty) {
        final lastMessage = _mainChannel!.messages.last;
        if (lastMessage.isStreaming) {
          _removeLastMessage();
          appLogger.debug(
            '[StreamingChat] Removed streaming message due to error',
          );
        }
      }

      final errorModel = _selectedModel ?? 'default';
      final errorMessage = Message.assistant(
        content:
            userFacingChatError(e, isConnected: _connectionManager.isConnected),
        model: errorModel,
        status: MessageStatus.error,
        error: e.toString(),
      );
      _addMessageToCurrentConversation(errorMessage);
    } finally {
      _setLoading(false);
      _setStreaming(false);
    }
  }

  /// Stops the reply that is being written. The text received so far stays
  /// in the chat, marked as stopped, and [isLoading] is false when this
  /// returns; it does not wait for the runtime.
  ///
  /// With a runtime that can cancel ([canCancelRuntime]) the turn is also
  /// stopped there. Otherwise only the display stops. No event of the turn
  /// is applied after this call.
  ///
  /// Sending while a reply is written is not supported: the input stays
  /// editable, the send button is off until the reply ends or is stopped.
  void stopGeneration() {
    if (!_isLoading) return;
    final channelId = _mainChannel?.channelId;
    final adapter = _harnessAdapter();
    if (adapter != null && adapter.capabilities.cancel && channelId != null) {
      unawaited(adapter.cancelTurn(channelId).catchError((Object error) {
        appLogger.warning('[StreamingChat] Could not stop the turn: $error');
      }));
    }
    _currentStreamSubscription?.cancel();
    _currentStreamSubscription = null;
    if (_currentStreamingMessageId.isNotEmpty) {
      _finishStopped();
    }
    final turn = _adapterTurnDone;
    if (turn != null && !turn.isCompleted) turn.complete();
    _setLoading(false);
  }

  /// Ends the turn on screen with the text received so far, marked stopped.
  void _finishStopped() {
    final partial = _streamingContentSubject.value;
    final toolCallsMeta = _serializeToolCalls(includeLive: false);
    _setStreaming(false);
    _isAgentRunning = false;
    _removeStreamingPlaceholder();
    _addMessageToCurrentConversation(Message.assistant(
      content: partial,
      model: _selectedModel ?? 'default',
      metadata: {
        'stopped': true,
        if (toolCallsMeta.isNotEmpty) 'tool_calls': toolCallsMeta,
        if (_approvalNotices.isNotEmpty)
          'approval_notices': List.of(_approvalNotices),
        ..._knowledgeMetadata(),
      },
    ));
    _knowledgeTurn = const KnowledgeTurn.plain('');
    _agentEventSubscription?.cancel();
    _agentEventSubscription = null;
    _streamingContentSubject.add('');
    _streamingReasoningSubject.add('');
    _currentStreamingMessageId = '';
    _runCompletedOutput = '';
    _activeToolCalls.clear();
    _completedToolCalls.clear();
    _approvalNotices.clear();
  }

  /// Sends one turn through the harness adapter and applies the events to
  /// the on-screen message. Subscribes before [HarnessAdapter.sendTurn] so a
  /// broadcast event is not missed.
  Future<void> _sendViaAdapter({
    required HermesHarnessAdapter adapter,
    required String content,
    required String model,
  }) async {
    final channelId = _mainChannel?.channelId;
    if (channelId == null) return;
    final done = Completer<void>();
    _adapterTurnDone = done;
    var sequence = 0;
    final subscription = adapter.events(channelId).listen((event) {
      // The turn is over (finished or stopped): apply nothing more.
      if (done.isCompleted) return;
      switch (event) {
        case HarnessDelta(:final text):
          _handleStreamingMessage(StreamingMessage.chunk(
            id: _currentStreamingMessageId,
            conversationId: channelId,
            chunk: text,
            sequence: sequence++,
            model: model,
          ));
        case HarnessMessageCompleted(:final message):
          if (_streamingContentSubject.value.isEmpty &&
              message.content.isNotEmpty) {
            _streamingContentSubject.add(message.content);
          }
          _handleStreamingComplete();
          if (!done.isCompleted) done.complete();
        case HarnessCancelled():
          // Stopped from elsewhere: keep what was written, like a stop here.
          _finishStopped();
          if (!done.isCompleted) done.complete();
        case HarnessError(:final code, :final message):
          // A committed runtime detail (for example a title collision) is
          // shown verbatim; otherwise the stable code maps to generic text.
          if (message != null && message.isNotEmpty) {
            _handleRuntimeError(message);
          } else {
            _handleStreamingError(code.name);
          }
          if (!done.isCompleted) done.complete();
        case HarnessToolStarted(:final toolName):
          _handleAgentEvent(AgentToolStarted(
            runId: channelId,
            timestamp: DateTime.now().millisecondsSinceEpoch / 1000,
            tool: toolName,
          ));
        case HarnessToolFinished(:final toolName, :final failed):
          _handleAgentEvent(AgentToolCompleted(
            runId: channelId,
            timestamp: DateTime.now().millisecondsSinceEpoch / 1000,
            tool: toolName,
            duration: 0,
            isError: failed,
          ));
        case HarnessApprovalRequested():
          // The approval gate shows it in the chat; the service answers.
          break;
      }
    });
    try {
      // Race the turn against a stop, so a stop returns control at once
      // even while the adapter still waits for the runtime.
      await Future.any<void>([
        adapter.sendTurn(channelId, content),
        done.future,
      ]);
      if (!done.isCompleted) {
        await done.future.timeout(const Duration(minutes: 10));
      }
    } on TimeoutException catch (error) {
      if (!done.isCompleted) _handleStreamingError(error);
    } finally {
      if (identical(_adapterTurnDone, done)) _adapterTurnDone = null;
      await subscription.cancel();
    }
  }

  /// Handle incoming streaming message chunks
  void _handleStreamingMessage(StreamingMessage streamingMessage) {
    if (streamingMessage.hasError) {
      _handleStreamingError(streamingMessage.error!);
      return;
    }

    if (streamingMessage.isComplete) {
      _handleStreamingComplete();
      return;
    }

    if (streamingMessage.isDataChunk) {
      // Transcript polls send a snapshot for this message id. True deltas are
      // appended only when the new text is not already the full reply.
      // Reasoning is never accumulated — chain-of-thought stays off the chat.
      if (streamingMessage.chunk.isNotEmpty) {
        final next = nextStreamingContent(
          previous: _streamingContentSubject.value,
          incoming: streamingMessage.chunk,
          replaces: streamingMessage.replacesContent,
        );
        _streamingContentSubject.add(next);
      }

      _updateStreamingMessage(_streamingContentSubject.value, null);
    }
  }

  /// Handle streaming error.
  void _handleStreamingError(dynamic error) {
    _showError(
      content: userFacingChatError(error,
          isConnected: _connectionManager.isConnected),
      error: error,
    );
  }

  /// Shows a committed runtime sentence verbatim (for example a session-title
  /// collision), instead of the generic "check Settings" line (#1415).
  void _handleRuntimeError(String message) {
    _showError(content: message, error: message);
  }

  void _showError({required String content, required Object error}) {
    appLogger.error('[StreamingChat] Streaming error: $error');

    _setStreaming(false);
    // Remove only the Thinking placeholder — never blindly drop the last row,
    // which may be the user's just-sent message.
    _removeStreamingPlaceholder();
    _currentStreamingMessageId = '';
    _knowledgeTurn = const KnowledgeTurn.plain('');

    final errorModel = _selectedModel ?? 'default';
    final errorMessage = Message.assistant(
      content: content,
      model: errorModel,
      status: MessageStatus.error,
      error: error.toString(),
    );
    _addMessageToCurrentConversation(errorMessage);
  }

  /// Handle streaming completion
  void _handleStreamingComplete() {
    // Guard against re-entrant calls (isComplete + onDone double-fire)
    if (_currentStreamingMessageId.isEmpty) {
      appLogger
          .debug('[StreamingChat] Skipping duplicate _handleStreamingComplete');
      return;
    }

    appLogger.debug('[StreamingChat] Streaming completed');

    _setStreaming(false);
    _isAgentRunning = false;

    // Convert streaming message to final assistant message.
    // Do not fall back to reasoning text — that would persist chain-of-thought
    // as the visible reply.
    String finalContent = _streamingContentSubject.value;

    // Fallback: if no deltas were emitted but run.completed had output
    if (finalContent.isEmpty && _runCompletedOutput.isNotEmpty) {
      finalContent = _runCompletedOutput;
    }

    // Always remove the streaming placeholder if it exists
    _removeStreamingPlaceholder();

    if (finalContent.isNotEmpty) {
      final completeModel = _selectedModel ?? 'default';

      // Build metadata with tool call history
      final toolCallsMeta = _serializeToolCalls(includeLive: false);
      final knowledgeMeta = _knowledgeMetadata();

      final assistantMessage = Message.assistant(
        content: finalContent,
        model: completeModel,
        metadata: toolCallsMeta.isNotEmpty ||
                _approvalNotices.isNotEmpty ||
                knowledgeMeta.isNotEmpty
            ? {
                if (toolCallsMeta.isNotEmpty) 'tool_calls': toolCallsMeta,
                if (_approvalNotices.isNotEmpty)
                  'approval_notices': List.of(_approvalNotices),
                ...knowledgeMeta,
              }
            : null,
      );
      _addMessageToCurrentConversation(assistantMessage);

      // Auto-rename conversation if it's the first message
      _autoRenameConversation();
    } else {
      // The placeholder is removed above, so leaving this branch silent makes
      // the user's last message appear to vanish. Surface the empty reply.
      appLogger
          .warning('[StreamingChat] Streaming completed with empty content');
      final errorMessage = Message.assistant(
        content: userFacingEmptyReply(),
        model: _selectedModel ?? 'default',
        status: MessageStatus.error,
      );
      _addMessageToCurrentConversation(errorMessage);
    }

    // Clear streaming content and agent state
    _streamingContentSubject.add('');
    _streamingReasoningSubject.add('');
    _currentStreamingMessageId = '';
    _runCompletedOutput = '';
    _knowledgeTurn = const KnowledgeTurn.plain('');
    // Reconcile local reply rows with the harness copy now the turn is done.
    unawaited(_syncSharedChannel());
    _activeToolCalls.clear();
    _completedToolCalls.clear();
    _approvalNotices.clear();
  }

  /// Subscribe to agent events if the streaming service supports them.
  void _subscribeToAgentEvents(StreamingService streamingService) {
    _agentEventSubscription?.cancel();
    _agentEventSubscription = null;

    Stream<AgentEvent>? eventStream;
    if (streamingService is HermesStreamingService) {
      eventStream = streamingService.agentEventStream;
    }

    if (eventStream != null) {
      _agentEventSubscription = eventStream.listen(
        _handleAgentEvent,
        onError: (e) {
          appLogger.warning('[StreamingChat] Agent event stream error: $e');
        },
      );
    }
  }

  /// Serialize tool calls to a list of maps for storage/UI.
  List<Map<String, dynamic>> _serializeToolCalls({bool includeLive = true}) {
    return allToolCalls.map((tc) {
      final map = <String, dynamic>{
        'name': tc.name,
        'preview': tc.preview,
        'isCompleted': tc.isCompleted,
        'isError': tc.isError,
        'duration': tc.durationSeconds,
      };
      if (includeLive) map['emoji'] = tc.emoji;
      return map;
    }).toList();
  }

  /// Handle a structured agent event.
  void _handleAgentEvent(AgentEvent event) {
    switch (event) {
      case AgentToolStarted(:final tool, :final preview):
        _isAgentRunning = true;
        final toolCall = ToolCall(
          name: tool,
          preview: preview,
          startedAt: DateTime.now(),
        );
        _activeToolCalls.add(toolCall);
        appLogger
            .info('[StreamingChat] Tool started: $tool (${preview ?? "..."})');
        unawaited(_recordToolAudit(
          action: 'tool.started',
          tool: tool,
          preview: preview,
          outcome: AgentAuditOutcome.success,
          authorization: _toolAuthorization(tool, completed: false),
        ));
        notifyListeners();

      case AgentToolCompleted(:final tool, :final duration, :final isError):
        // Find the matching active tool call and complete it
        String? preview;
        final index = _activeToolCalls.indexWhere((tc) => tc.name == tool);
        if (index != -1) {
          final active = _activeToolCalls.removeAt(index);
          preview = active.preview;
          final completed = active.copyWith(
            isCompleted: true,
            isError: isError,
            durationSeconds: duration,
          );
          _completedToolCalls.add(completed);
        }
        // If no active tools remain, the agent is back to thinking/responding
        if (_activeToolCalls.isEmpty) {
          _isAgentRunning = false;
        }
        appLogger.info(
          '[StreamingChat] Tool completed: $tool (${duration}s, error: $isError)',
        );
        unawaited(_recordToolAudit(
          action: 'tool.completed',
          tool: tool,
          preview: preview,
          outcome: isError
              ? AgentAuditOutcome.failure
              : AgentAuditOutcome.success,
          authorization: _toolAuthorization(tool, completed: true),
          details: {'duration_seconds': duration, 'is_error': isError},
        ));
        notifyListeners();

      case AgentRunCompleted(:final output, :final usage):
        _isAgentRunning = false;
        // Store output as fallback in case no message.delta events
        // were emitted (some models only produce a final output).
        if (output.isNotEmpty) {
          _runCompletedOutput = output;
        }
        if (usage != null) {
          appLogger.info(
            '[StreamingChat] Run completed: ${usage['total_tokens']} tokens',
          );
        }

      case AgentRunFailed(:final error):
        _isAgentRunning = false;
        appLogger.error('[StreamingChat] Run failed: $error');

      case AgentReasoningAvailable():
        // Reasoning is already handled via the StreamingMessage text pipeline.
        break;

      case AgentMessageDelta():
        // Text deltas are already handled via the StreamingMessage text pipeline.
        break;

      case AgentUnknown(:final eventType):
        appLogger.debug('[StreamingChat] Unknown agent event: $eventType');
    }

    // Update the streaming message metadata with tool calls for live UI
    _updateStreamingMessageWithToolCalls();
  }

  /// Update the streaming message content.
  void _updateStreamingMessage(String content, String? reasoning) {
    _updateMessageInConversation(
      _currentStreamingMessageId,
      (msg) => msg.copyWith(content: content, reasoning: reasoning),
    );
  }

  /// Update the streaming message's metadata with tool calls for live UI.
  void _updateStreamingMessageWithToolCalls() {
    final toolCallsMeta = _serializeToolCalls(includeLive: true);
    if (toolCallsMeta.isEmpty && _approvalNotices.isEmpty) return;
    _updateMessageInConversation(
      _currentStreamingMessageId,
      (msg) => msg.copyWith(
        metadata: {
          ...?msg.metadata,
          if (toolCallsMeta.isNotEmpty) 'tool_calls': toolCallsMeta,
          if (_approvalNotices.isNotEmpty)
            'approval_notices': List.of(_approvalNotices),
          'isAgentRunning': _isAgentRunning,
        },
      ),
    );
  }

  void _addMessageToCurrentConversation(Message message) {
    if (_mainChannel == null) return;
    _mainChannel = _mainChannel!.addMessage(message);
    _saveConversations();
    notifyListeners();
  }

  /// Find a message in the current conversation and update it.
  bool _updateMessageInConversation(
    String messageId,
    Message Function(Message) updater,
  ) {
    if (_mainChannel == null || messageId.isEmpty) return false;
    final msgIndex =
        _mainChannel!.messages.indexWhere((m) => m.id == messageId);
    if (msgIndex == -1) return false;
    final updatedMessage = updater(_mainChannel!.messages[msgIndex]);
    final updatedMessages = List<Message>.from(_mainChannel!.messages);
    updatedMessages[msgIndex] = updatedMessage;
    _mainChannel = _mainChannel!.copyWith(
      messages: updatedMessages,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    return true;
  }

  /// Auto-rename the conversation if it's the first message
  Future<void> _autoRenameConversation() async {
    final conversation = _mainChannel;
    if (conversation == null || conversation.title != 'New Chat') return;
    // Main channel title is the configured agent name, so this only fires
    // if a conversation was created with the 'New Chat' default title.
    if (conversation.userMessageCount != 1) return;

    final firstUserMessage =
        conversation.messages.firstWhere((m) => m.isUser).content;

    appLogger.debug(
      '[StreamingChat] Auto-renaming conversation based on: "$firstUserMessage"',
    );

    try {
      final prompt =
          'Generate a short, catchy title (max 5-6 words) for a conversation that starts with: "$firstUserMessage". Respond only with the title text, no quotes or prefix.';

      final renameModel = _selectedModel ?? 'default';
      final newTitle = await _connectionManager.sendChatMessage(
        model: renameModel,
        message: prompt,
        history: [], // Send as a fresh request to avoid context confusion
      );

      if (newTitle != null && newTitle.trim().isNotEmpty) {
        String cleanTitle =
            newTitle.trim().replaceAll('"', '').replaceAll("'", '');
        // Remove trailing punctuation if it's just a period
        if (cleanTitle.endsWith('.') && !cleanTitle.endsWith('...')) {
          cleanTitle = cleanTitle.substring(0, cleanTitle.length - 1);
        }

        updateConversationTitle(conversation, cleanTitle);
        appLogger.info(
          '[StreamingChat] Auto-renamed conversation to: $cleanTitle',
        );
      }
    } catch (e) {
      appLogger.error(
        '[StreamingChat] Failed to auto-rename conversation',
        error: e,
      );
    }
  }

  /// Get the appropriate streaming service
  StreamingService? _getStreamingService() {
    // Use connection manager to get the best streaming service
    return _connectionManager.getStreamingService();
  }

  /// Fallback to non-streaming chat when streaming is not available
  Future<void> _fallbackToNonStreamingChat(String content) async {
    try {
      appLogger.debug('[StreamingChat] Using fallback non-streaming chat');

      // Add loading message for assistant
      final fallbackModel = _selectedModel ?? 'default';
      final loadingMessage = Message.loading(model: fallbackModel);
      _addMessageToCurrentConversation(loadingMessage);

      // Get conversation history for context
      final history = _buildMessageHistory();

      // Use connection manager for fallback chat
      final response = await _connectionManager.sendChatMessage(
        model: fallbackModel,
        message: content,
        history: history,
      );

      // Remove loading message
      _removeLastMessage();

      if (response != null) {
        final assistantMessage = Message.assistant(
          content: response,
          model: fallbackModel,
        );
        _addMessageToCurrentConversation(assistantMessage);
        appLogger.debug('[StreamingChat] Fallback chat completed successfully');

        // Auto-rename conversation if it's the first message
        await _autoRenameConversation();
      } else {
        final offlineMessage = Message.assistant(
          content:
              'Agent runtime not configured \u2014 your message has been saved locally. Configure an agent in Settings to get AI responses and use desktop control features. The app works fully offline in the meantime.',
          model: fallbackModel,
        );
        _addMessageToCurrentConversation(offlineMessage);
      }
    } catch (e) {
      appLogger.error('[StreamingChat] Fallback chat error', error: e);

      // Remove loading message if it exists
      if (_mainChannel != null && _mainChannel!.messages.isNotEmpty) {
        final lastMessage = _mainChannel!.messages.last;
        if (lastMessage.isLoading) {
          _removeLastMessage();
        }
      }

      final fallbackModel = _selectedModel ?? 'default';
      final errorMessage = Message.assistant(
        content:
            userFacingChatError(e, isConnected: _connectionManager.isConnected),
        model: fallbackModel,
        status: MessageStatus.error,
        error: e.toString(),
      );
      _addMessageToCurrentConversation(errorMessage);
    }
  }

  /// Cancel current streaming
  void _cancelCurrentStream() {
    _currentStreamSubscription?.cancel();
    _currentStreamSubscription = null;
    _agentEventSubscription?.cancel();
    _agentEventSubscription = null;
    _setStreaming(false);
    _isAgentRunning = false;
    _activeToolCalls.clear();
    _completedToolCalls.clear();
    _approvalNotices.clear();
    _streamingContentSubject.add('');
    _streamingReasoningSubject.add('');
  }

  /// Remove the last message from current conversation
  void _removeStreamingPlaceholder() {
    final id = _currentStreamingMessageId;
    if (id.isEmpty || _mainChannel == null) return;
    if (!_mainChannel!.messages.any((m) => m.id == id)) return;
    _mainChannel = _mainChannel!.removeMessage(id);
    _saveConversations();
    notifyListeners();
  }

  void _removeLastMessage() {
    try {
      if (_mainChannel == null || _mainChannel!.messages.isEmpty) return;
      final updated = _mainChannel!.copyWith(
        messages: _mainChannel!.messages
            .sublist(0, _mainChannel!.messages.length - 1),
        updatedAt: DateTime.now(),
      );
      _mainChannel = updated;
      _saveConversations();
      notifyListeners();
    } catch (e) {
      appLogger.error('Error removing last message', error: e);
    }
  }

  /// Build message history for API
  List<Map<String, String>> _buildMessageHistory() {
    if (_mainChannel == null) return [];
    return _mainChannel!.messages
        .where(
          (m) =>
              m.role != MessageRole.system &&
              m.status == MessageStatus.sent &&
              !m.isStreaming &&
              !(m.metadata?['stopped'] == true && m.content.isEmpty),
        )
        .map(
          (m) => {
            'role': m.role == MessageRole.user ? 'user' : 'assistant',
            'content': m.content,
          },
        )
        .toList();
  }

  /// Set loading state
  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  /// Set streaming state
  void _setStreaming(bool streaming) {
    _isStreaming = streaming;
    notifyListeners();
  }

  /// Clear every channel from memory and from the store.
  void clearAllConversations() {
    _cancelCurrentStream();
    _channels.clear();
    _mainChannel = null;
    unawaited(() async {
      try {
        await _storageService.clearAllConversations();
      } catch (e) {
        appLogger.error(
          '[StreamingChat] Error clearing conversations from storage',
          error: e,
        );
      }
      _createWelcomeConversation();
    }());
    notifyListeners();
  }

  /// Reload every channel from the local store after an agent backup was
  /// restored, without a restart. Stops a running stream first (its partial
  /// answer belongs to the replaced conversation), then reads the store
  /// through the same load path as startup and notifies listeners.
  ///
  /// Throws when the store cannot be read; the previous in-memory chat is
  /// then left untouched, chat saves stay paused so it cannot overwrite the
  /// restored rows, and the caller reports that a restart is needed.
  Future<void> reloadAfterRestore() async {
    await _reloadAfterRestore();
    // Only after a successful reload. If it failed, the restored rows on disk
    // are the truth and the in-memory chat is stale, so saves stay paused
    // until the app restarts (the flag is in memory only, never persisted).
    _savesPaused = false;
  }

  /// Call before an agent restore writes anything: stops the running stream,
  /// pauses every chat save and waits for saves already in flight, so the old
  /// in-memory chat cannot overwrite restored data. Pairs with
  /// [reloadAfterRestore], or [cancelRestore] when the restore fails.
  Future<void> prepareForRestore() async {
    _savesPaused = true;
    _cancelCurrentStream();
    while (_pendingSaves.isNotEmpty) {
      await Future.wait(List.of(_pendingSaves).map(
        (save) => save.catchError((Object _) {}),
      ));
    }
  }

  /// The restore failed: keep the in-memory chat and allow saves again.
  void cancelRestore() {
    _savesPaused = false;
  }

  Future<void> _reloadAfterRestore() async {
    _cancelCurrentStream();
    _runCompletedOutput = '';
    _currentStreamingMessageId = '';
    _isLoading = false;
    _channelSyncError = null;
    // The restore may have moved the import floor forward.
    _transcriptImportFloor = null;
    _transcriptImportFloorLoaded = false;
    await _loadConversations(rethrowErrors: true);
    _historyNotSaved = false;
    notifyListeners();
  }

  /// Drop in-memory chat after a verified local-data wipe.
  ///
  /// Does not write conversation files — they were already cleared. A fresh
  /// welcome channel is held in memory only so the next message cannot rewrite
  /// wiped history from a stale [_mainChannel]. The wipe time is recorded so
  /// the shared-channel sync does not import the runtime's older transcript
  /// back into this device.
  Future<void> resetAfterLocalDataWipe() async {
    final wipedAt = DateTime.now();
    _transcriptImportFloor = wipedAt;
    _transcriptImportFloorLoaded = true;

    _cancelCurrentStream();
    _streamingContentSubject.add('');
    _streamingReasoningSubject.add('');
    _runCompletedOutput = '';
    _currentStreamingMessageId = '';
    _activeToolCalls.clear();
    _completedToolCalls.clear();
    _approvalNotices.clear();
    _isAgentRunning = false;
    _isStreaming = false;
    _isLoading = false;
    _channelSyncError = null;

    // The wiped conversation's runtime session mapping goes with it. The
    // runtime still holds its copy of the chat, so the import floor above
    // keeps those older rows from coming back when it is resolved again.
    final wiped = _mainChannel;
    final adapter = _harnessAdapter();
    if (adapter != null && wiped != null) {
      // Clears the service's mapping at once; the map entry is dropped right
      // after, on the fresh channel below, which has none to save.
      unawaited(adapter.forgetRuntimeSession(wiped.channelId));
    } else {
      final service = _getStreamingService();
      if (service is HermesStreamingService) {
        service.clearRuntimeSession(Conversation.pistisaiChannelId);
      }
    }

    final availableModels = _connectionManager.availableModels;
    final modelToUse = _selectedModel ??
        (availableModels.isNotEmpty ? availableModels.first : 'default');
    if (_selectedModel == null && availableModels.isNotEmpty) {
      _selectedModel = availableModels.first;
    }

    _mainChannel = Conversation.mainChannel(
      model: modelToUse,
      agentName: configuredAgentName(),
    ).addMessage(
      Message.system(content: BrandCopy.chatWelcome),
    );
    _channels
      ..clear()
      ..add(_mainChannel!);
    notifyListeners();
    await TranscriptImportFloorStore.write(wipedAt);
  }

  /// Who authorized a tool call, for its audit rows (#1188).
  ///
  /// A tool the plugin sends to a person is never `auto_allowed`: it takes the
  /// person's recorded decision, or `pending` with nobody named when none was
  /// recorded. Other tools run without a gate decision.
  _ToolAuthorization _toolAuthorization(String tool, {required bool completed}) {
    if (!CriticalTools.needsApproval(tool)) {
      return const _ToolAuthorization(
        AgentAuditAuthorization.autoAllowed,
        'none',
      );
    }
    if (!completed) {
      return const _ToolAuthorization(
        AgentAuditAuthorization.pending,
        null,
        {'approval': 'awaiting_decision'},
      );
    }
    final record = _toolApprovals?.takeRecord(tool);
    if (record == null) {
      return const _ToolAuthorization(
        AgentAuditAuthorization.pending,
        null,
        {'approval': 'none_recorded'},
      );
    }
    return _ToolAuthorization(
      record.approved
          ? AgentAuditAuthorization.authorized
          : AgentAuditAuthorization.denied,
      'user',
    );
  }

  Future<void> _recordToolAudit({
    required String action,
    required String tool,
    String? preview,
    required String outcome,
    required _ToolAuthorization authorization,
    Map<String, dynamic>? details,
  }) async {
    try {
      if (!di.serviceLocator.isRegistered<AgentActionAuditService>()) return;
      final audit = di.serviceLocator<AgentActionAuditService>();
      await audit.record(
        action: action,
        dataTouched: preview == null || preview.isEmpty
            ? 'tool:$tool'
            : 'tool:$tool:$preview',
        authorizationStatus: authorization.status,
        outcome: outcome,
        agentId: connectedAgentDisplayName(),
        authorizedBy: authorization.authorizedBy,
        details: {
          'tool': tool,
          'preview': ?preview,
          ...?authorization.details,
          ...?details,
        },
      );
    } catch (e) {
      appLogger.debug('[StreamingChat] Audit record skipped: $e');
    }
  }

  @override
  void dispose() {
    appLogger.debug('[StreamingChat] Disposing service');
    _disposed = true;

    _sharedChannelTimer?.cancel();
    _cancelCurrentStream();
    _streamingContentSubject.close();
    _streamingReasoningSubject.close();
    _connectionManager.removeListener(_onConnectionManagerChanged);
    _avatarState?.removeListener(_onAgentNameChanged);
    _storageService.dispose();

    super.dispose();
  }

  void _bindAgentNameListener() {
    try {
      if (!di.serviceLocator.isRegistered<AvatarStateService>()) return;
      _avatarState = di.serviceLocator<AvatarStateService>();
      _avatarState!.addListener(_onAgentNameChanged);
    } catch (_) {}
  }

  void _onAgentNameChanged() {
    _applyAgentNameToMainChannel();
  }

  void _applyAgentNameToMainChannel({bool persist = true}) {
    // Only the main conversation carries the agent's name; a topic keeps its
    // own title.
    if (_mainChannel == null || !_isMain(_mainChannel!)) return;
    final name = connectedAgentDisplayName();
    if (_mainChannel!.title == name) return;
    _mainChannel = _mainChannel!.updateTitle(name);
    if (persist) _saveConversations();
    notifyListeners();
  }
}

/// Audit fields for who authorized one tool call.
class _ToolAuthorization {
  const _ToolAuthorization(this.status, this.authorizedBy, [this.details]);

  final String status;
  final String? authorizedBy;
  final Map<String, dynamic>? details;
}
