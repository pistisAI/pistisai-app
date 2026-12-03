import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:pistisai/services/hermes_manager/main_chat_timeline_record.dart';
import 'package:pistisai/models/main_chat_timeline_event.dart';
import 'package:pistisai/database/hub_channel_schema.dart';

import 'connection/connection.dart'
    if (dart.library.io) 'connection/native.dart'
    if (dart.library.js_interop) 'connection/web.dart';

part 'drift_local_brain.g.dart';

// ============================================================================
// CORE TABLES
// ============================================================================

/// Table for storing local user identities
class Users extends Table {
  TextColumn get id => text()();
  TextColumn get email => text().nullable()();
  TextColumn get name => text().nullable()();
  TextColumn get nickname => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for tracking conversation threads
class Conversations extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().references(Users, #id)();
  TextColumn get title => text().withLength(min: 1, max: 255)();
  TextColumn get model => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for storing actual chat messages
class Messages extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get conversationId => text().references(Conversations, #id)();
  TextColumn get role => text()(); // user, assistant, system
  TextColumn get content => text()();
  TextColumn get model => text().nullable()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
}

/// Append-only main chat timeline records for the cockpit timeline.
@DataClassName('MainChatTimelineDbRecord')
class MainChatTimelineRecords extends Table {
  TextColumn get recordId => text()();
  TextColumn get eventId => text()();
  IntColumn get revision => integer()();
  TextColumn get sourceDeviceId => text()();
  IntColumn get sourceSequence => integer()();
  TextColumn get scope => text()();
  TextColumn get conversationId => text().nullable()();
  TextColumn get eventType => text()();
  TextColumn get sourceKind => text()();
  TextColumn get sourceId => text().nullable()();
  DateTimeColumn get timestampUtc => dateTime()();
  DateTimeColumn get observedAtUtc => dateTime()();
  TextColumn get title => text()();
  TextColumn get summary => text().nullable()();
  TextColumn get bodyRedacted => text().nullable()();
  TextColumn get artifactName => text().nullable()();
  TextColumn get localArtifactPath => text().nullable()();
  TextColumn get safeMetadataJson => text()();
  TextColumn get localOnlyMetadataJson => text()();
  TextColumn get syncPolicy => text()();
  TextColumn get sensitivity => text()();
  IntColumn get redactionVersion => integer()();
  IntColumn get payloadVersion => integer()();

  @override
  Set<Column> get primaryKey => {recordId};
}

/// Table for logging internal agent activities
class AgentLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get level => text()(); // info, warn, error
  TextColumn get message => text()();
  TextColumn get context => text().nullable()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
}

/// Client-visible audit journal of agent actions (local only; #643).
/// Distinct from [AgentLogs] (debug) and [ActionHistoryEntries] (desktop macros).
@DataClassName('AgentActionAuditEntry')
class AgentActionAuditEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get action => text()();
  TextColumn get dataTouched => text()();
  TextColumn get authorizationStatus => text()();
  TextColumn get outcome => text()();
  TextColumn get agentId => text().nullable()();
  TextColumn get authorizedBy => text().nullable()();
  TextColumn get detailsJson => text().nullable()();
}

// ============================================================================
// SYNC TABLES (Local-Cloud Bridge)
// ============================================================================

/// Table for agents - local cache of remote agents
class Agents extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get agentId => text()(); // Remote agent ID
  TextColumn get type => text().withDefault(const Constant('custom'))();
  TextColumn get status => text().withDefault(const Constant('unknown'))();
  TextColumn get activity => text().nullable()();
  DateTimeColumn get lastUpdate => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for agent events - mirrors cloud PostgreSQL agent_events
class AgentEvents extends Table {
  TextColumn get id => text()();
  TextColumn get agentId => text()();
  TextColumn get eventType => text()();
  TextColumn get eventData => text()(); // JSON as text
  TextColumn get correlationId => text().nullable()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for pending sync operations
class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get targetTable => text()();
  TextColumn get operation => text()(); // insert, update, delete
  TextColumn get recordId => text()();
  TextColumn get payload => text()(); // JSON payload
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
}

// ============================================================================
// FILE INDEX TABLES (Full Context)
// ============================================================================

/// Table for indexed files - mirrors cloud PostgreSQL file_index
class FileIndex extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get path => text()();
  TextColumn get filename => text()();
  TextColumn get extension => text().nullable()();
  IntColumn get size => integer().nullable()();
  DateTimeColumn get modifiedAt => dateTime().nullable()();
  TextColumn get contentHash => text().nullable()();
  TextColumn get mimeType => text().nullable()();
  BoolColumn get isDirectory => boolean().withDefault(const Constant(false))();
  TextColumn get parentPath => text().nullable()();
  DateTimeColumn get indexedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => [
        'UNIQUE(path)',
      ];
}

/// Table for file content cache (for small files)
class FileContentCache extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get filePath => text().references(FileIndex, #path)();
  TextColumn get content => text()();
  DateTimeColumn get cachedAt => dateTime().withDefault(currentDateAndTime)();
}

// ============================================================================
// BUSINESS KNOWLEDGE TABLES (#1178)
// ============================================================================

/// Folders the person explicitly permitted for local indexing. [path] is the
/// resolved real path. Revoking a folder deletes its rows here, in
/// [FileIndex] and in [KnowledgeChunks].
class KnowledgeFolders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get path => text()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  List<String> get customConstraints => [
        'UNIQUE(path)',
      ];
}

/// On-device record of every outbound request the egress guard checked
/// (#1347). Holds the host and the decision only: never a path, query string,
/// header or body (a provider key can sit in the query). Kept on this device.
class EgressLedger extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get host => text()();

  /// Name of the `EgressReason` value.
  TextColumn get reason => text()();
  BoolColumn get allowed => boolean()();
}

/// Text chunks of indexed files. [startOffset]/[endOffset] are character
/// offsets in the decoded file, used to cite the source. [embedding] is a JSON
/// array written only when a loopback Ollama embedding model was available.
class KnowledgeChunks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get folderPath => text()();
  TextColumn get filePath => text()();
  IntColumn get chunkIndex => integer()();
  IntColumn get startOffset => integer()();
  IntColumn get endOffset => integer()();
  TextColumn get chunkText => text()();
  TextColumn get embedding => text().nullable()();
  TextColumn get embeddingModel => text().nullable()();
  IntColumn get pageNumber => integer().nullable()();
}

// ============================================================================
// LLM PROVIDER TABLES
// ============================================================================

/// Table for storing configured LLM providers
class LlmProviders extends Table {
  TextColumn get id => text()(); // Unique provider ID (e.g., "openclaw_local")
  TextColumn get name => text()(); // Display name (e.g., "OpenClaw Gateway")
  TextColumn get type =>
      text()(); // Provider type: openclaw, lmstudio, ollama, openai_compatible
  TextColumn get url => text()(); // Full URL (e.g., "http://localhost:18789")
  BoolColumn get isLocal => boolean().withDefault(const Constant(true))();
  BoolColumn get isDefault => boolean().withDefault(
      const Constant(false))(); // Whether this is the default provider
  TextColumn get version =>
      text().nullable()(); // Provider version (if available)
  TextColumn get config =>
      text().nullable()(); // Additional config as JSON (headers, timeout, etc.)
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// RATE LIMIT TABLES
// ============================================================================

/// Table for tracking LLM model capacity and usage
class ModelCapacity extends Table {
  TextColumn get modelId => text()();
  TextColumn get provider => text()(); // zhipu, google, moonshot
  TextColumn get displayName => text().nullable()();
  IntColumn get concurrentUsed => integer().withDefault(const Constant(0))();
  IntColumn get concurrentLimit => integer()();
  IntColumn get tpmUsed => integer().withDefault(const Constant(0))();
  IntColumn get tpmLimit => integer().nullable()();
  IntColumn get rpmUsed => integer().withDefault(const Constant(0))();
  IntColumn get rpmLimit => integer().nullable()();
  DateTimeColumn get lastUpdated =>
      dateTime().withDefault(currentDateAndTime)();
  TextColumn get status => text()
      .withDefault(const Constant('active'))(); // active, degraded, offline

  @override
  Set<Column> get primaryKey => {modelId};
}

/// Table for tracking LLM requests and queue
class LlmRequests extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get requestId => text()();
  TextColumn get modelId => text().references(ModelCapacity, #modelId)();
  TextColumn get status => text().withDefault(
      const Constant('pending'))(); // pending, active, completed, failed
  IntColumn get promptTokens => integer().nullable()();
  IntColumn get completionTokens => integer().nullable()();
  DateTimeColumn get startedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get errorMessage => text().nullable()();
}

// ============================================================================
// AVATAR AND DESKTOP CONTROL TABLES
// ============================================================================

/// Table for evolving avatar profiles
class AvatarProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get personalityType =>
      text().nullable()(); // e.g., friendly, analytical
  IntColumn get level => integer().withDefault(const Constant(1))();
  IntColumn get xp => integer().withDefault(const Constant(0))();
  IntColumn get xpToNextLevel => integer().withDefault(const Constant(100))();
  TextColumn get traits =>
      text().nullable()(); // JSON: {"friendliness": 0.7, ...}
  TextColumn get avatarConfig =>
      text().nullable()(); // JSON config for visual appearance
  DateTimeColumn get lastInteraction => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for tracking avatar achievements
class Achievements extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get avatarId => text().references(AvatarProfiles, #id)();
  TextColumn get achievementId =>
      text()(); // Unique ID for the achievement type
  TextColumn get achievementType => text()(); // e.g., first_chat, power_user
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get unlockedAt => dateTime().nullable()();
  DateTimeColumn get earnedAt => dateTime()
      .withDefault(currentDateAndTime)(); // For backward compatibility

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for avatar memory entries
class AvatarMemoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get avatarId => text().references(AvatarProfiles, #id)();
  TextColumn get memoryType => text()(); // user_preference, interaction_history
  TextColumn get memoryKey => text()();
  TextColumn get memoryValue => text()();
  TextColumn get tags => text().nullable()(); // Comma-separated tags
  IntColumn get importance =>
      integer().withDefault(const Constant(0))(); // 0-100
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt => dateTime()
      .withDefault(currentDateAndTime)(); // For backward compatibility
  DateTimeColumn get lastAccessed => dateTime()
      .withDefault(currentDateAndTime)(); // For backward compatibility

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for clipboard history (Desktop Control)
class ClipboardHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get content => text()();
  TextColumn get contentType => text()(); // text, image, file
  TextColumn get sourceApp => text().nullable()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get copiedAt => dateTime()
      .withDefault(currentDateAndTime)(); // For backward compatibility
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
}

/// Table for action history (Desktop Control)
class ActionHistoryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get actionType => text()(); // click, type, drag
  TextColumn get targetElement => text().nullable()();
  TextColumn get parameters => text().nullable()(); // JSON
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get result => text().nullable()(); // success, error message
}

/// Table for macros (Desktop Control)
class Macros extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get sequence => text()(); // JSON sequence of actions
  TextColumn get triggerType => text()(); // hotkey, voice, schedule
  TextColumn get triggerData => text().nullable()(); // e.g., "Ctrl+Shift+A"
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastUsed => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// AGENT IDENTITY TABLES (Phase 3 - Persistent Agent Identities)
// ============================================================================

/// Table for persistent agent identities with roles
@DataClassName('AgentIdentity')
class AgentIdentities extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get role => text().withDefault(const Constant('secondary'))();
  // primary, secondary, coordinator, reviewer
  TextColumn get personalityTraits =>
      text().nullable()(); // JSON: {formality, humor, enthusiasm, empathy}
  TextColumn get systemPrompt => text().nullable()();
  TextColumn get capabilities =>
      text().nullable()(); // JSON: ["research", "review", "coordination"]
  TextColumn get avatarConfig =>
      text().nullable()(); // JSON: visual appearance config
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// CONSCIENCE SYSTEM TABLES (Phase 1 - Storage Layer)
// ============================================================================

/// Table for storing agent thoughts - shared board where all agents post intentions
@DataClassName('AgentThought')
class AgentThoughts extends Table {
  TextColumn get id => text()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get channel => text()
      .withDefault(const Constant('general'))(); // general, review, research
  TextColumn get agent => text()(); // hermes, benjamin, harper
  TextColumn get thoughtType =>
      text()(); // intention, observation, question, summary
  TextColumn get content => text()(); // The actual thought text
  TextColumn get metadata =>
      text().nullable()(); // JSON: {related_thought_id, tags, confidence}

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for storing conscience decisions - risky action tracking
@DataClassName('ConscienceDecision')
class ConscienceDecisions extends Table {
  TextColumn get id => text()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get action => text()(); // What action was proposed
  TextColumn get riskLevel => text()(); // low, medium, high, critical
  TextColumn get verdict =>
      text().nullable()(); // APPROVED, QUESTION, HOLD, DENIED
  TextColumn get reviewer =>
      text().nullable()(); // benjamin, harper, or null if pending
  TextColumn get reasoning => text().nullable()(); // Why the verdict was given
  TextColumn get status => text()
      .withDefault(const Constant('pending'))(); // pending, reviewed, resolved

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// COORDINATOR SYSTEM TABLES (Phase 4 - Consensus & Conflict Resolution)
// ============================================================================

/// Table for tracking coordinator state - consensus sessions
@DataClassName('CoordinatorState')
class CoordinatorStates extends Table {
  TextColumn get id => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get decisionId =>
      text().references(ConscienceDecisions, #id)();
  TextColumn get action => text()(); // The action being coordinated
  TextColumn get riskLevel => text()(); // low, medium, high, critical
  TextColumn get status => text()
      .withDefault(const Constant('open'))(); // open, consensus, conflict, escalated, resolved
  TextColumn get consensusVerdict =>
      text().nullable()(); // APPROVED, QUESTION, HOLD, DENIED
  TextColumn get consensusReasoning =>
      text().nullable()(); // The consensus reasoning
  TextColumn get conflictType =>
      text().nullable()(); // majority_split, tie, escalation_needed
  TextColumn get resolutionStrategy =>
      text().nullable()(); // majority_vote, escalation, user_mediation
  TextColumn get resolvedBy =>
      text().nullable()(); // agent name or 'user' if user-mediated
  IntColumn get totalVotes => integer().withDefault(const Constant(0))();
  IntColumn get approveCount => integer().withDefault(const Constant(0))();
  IntColumn get questionCount => integer().withDefault(const Constant(0))();
  IntColumn get holdCount => integer().withDefault(const Constant(0))();
  IntColumn get denyCount => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Table for storing individual agent votes within a coordinator session
@DataClassName('CoordinatorVote')
class CoordinatorVotes extends Table {
  TextColumn get id => text()();
  TextColumn get coordinatorId =>
      text().references(CoordinatorStates, #id)();
  TextColumn get agent => text()(); // hermes, benjamin, harper
  TextColumn get vote => text()(); // APPROVED, QUESTION, HOLD, DENIED
  TextColumn get reasoning => text().nullable()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// AVATAR PERSONALITY ENGINE TABLES
// ============================================================================

/// Avatar personality state (OpenClaw-owned)
@DataClassName('AvatarPersonalityProfile')
class AvatarPersonalityProfiles extends Table {
  TextColumn get id => text().withDefault(const Constant('default'))();
  TextColumn get agentName => text().withDefault(const Constant('Agent'))();
  TextColumn get personalityTraits =>
      text()(); // JSON: {formality, humor, enthusiasm, empathy}
  TextColumn get evolutionStage =>
      text().withDefault(const Constant('curious_explorer'))();
  IntColumn get conversationCount => integer().withDefault(const Constant(0))();
  RealColumn get depthScore => real().withDefault(const Constant(0.0))();
  IntColumn get createdAt => integer().nullable()();
  IntColumn get updatedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Evolution history
@DataClassName('EvolutionHistory')
class EvolutionHistoryTable extends Table {
  TextColumn get id => text()();
  TextColumn get avatarId =>
      text().references(AvatarPersonalityProfiles, #id)();
  TextColumn get fromStage => text()();
  TextColumn get toStage => text()();
  TextColumn get triggerReason =>
      text()(); // 'conversation_depth', 'pattern_recognition', 'self_reflection'
  TextColumn get context => text().nullable()(); // What triggered it
  TextColumn get confirmedBy => text()(); // 'agent', 'app', 'collaborative'
  IntColumn get triggeredAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Conversation depth metrics (for evolution tracking)
@DataClassName('ConversationDepthMetric')
class ConversationDepthMetrics extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text().references(Conversations, #id)();
  RealColumn get complexityScore =>
      real()(); // 0-1: topic diversity, length, reasoning
  RealColumn get emotionalDepth => real()(); // 0-1: empathy, personal sharing
  RealColumn get noveltyScore => real()(); // 0-1: new topics vs repeated
  IntColumn get timestamp => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Conversation memories with vector embeddings for semantic search
@DataClassName('ConversationMemory')
class ConversationMemories extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text().references(Conversations, #id)();
  TextColumn get content => text()(); // Original text content
  TextColumn get embedding => text()(); // Vector embedding as JSON array
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get summary => text().nullable()(); // Optional summary of content

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// DATABASE CLASS
// ============================================================================

/// The main Database class for the Local Brain
@DriftDatabase(tables: [
  Users,
  Conversations,
  Messages,
  MainChatTimelineRecords,
  AgentLogs,
  AgentActionAuditEntries,
  Agents,
  AgentEvents,
  SyncQueue,
  FileIndex,
  FileContentCache,
  KnowledgeFolders,
  KnowledgeChunks,
  EgressLedger,
  LlmProviders,
  ModelCapacity,
  LlmRequests,
  AvatarProfiles,
  Achievements,
  AvatarMemoryEntries,
  ClipboardHistory,
  ActionHistoryEntries,
  Macros,
  AvatarPersonalityProfiles,
  EvolutionHistoryTable,
  ConversationDepthMetrics,
  ConversationMemories,
  AgentThoughts,
  ConscienceDecisions,
  AgentIdentities,
  CoordinatorStates,
  CoordinatorVotes,
])
class LocalBrain extends _$LocalBrain {
  LocalBrain() : super(openConnection());
  LocalBrain.withExecutor(super.executor);

  @override
  int get schemaVersion => 15;

  /// Creates the hub channel tables (#1065). Safe to call more than once.
  Future<void> ensureHubChannelTables() async {
    for (final statement in hubChannelSchemaStatements) {
      await customStatement(statement);
    }
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await ensureHubChannelTables();
          await _populateInitialRateLimits();
          await _createDefaultAgentIdentities();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2) {
            // Add new tables for v2
            await m.createTable(agents);
            await m.createTable(agentEvents);
            await m.createTable(syncQueue);
            await m.createTable(fileIndex);
            await m.createTable(fileContentCache);
          }
          if (from < 3) {
            // Add rate limit tables for v3
            await m.createTable(modelCapacity);
            await m.createTable(llmRequests);
            await _populateInitialRateLimits();
          }
          if (from < 4) {
            // Add avatar and desktop control tables for v4
            await m.createTable(avatarProfiles);
            await m.createTable(achievements);
            await m.createTable(avatarMemoryEntries);
            await m.createTable(clipboardHistory);
            await m.createTable(actionHistoryEntries);
            await m.createTable(macros);
            await _createDefaultAvatarProfile();
          }
          if (from < 5) {
            // Add avatar personality engine tables for v5
            await m.createTable(avatarPersonalityProfiles);
            await m.createTable(evolutionHistoryTable);
            await m.createTable(conversationDepthMetrics);
            await _createDefaultAvatarPersonalityProfile();
          }
          if (from < 6) {
            // Add Conscience System tables for Phase 1
            await m.createTable(agentThoughts);
            await m.createTable(conscienceDecisions);
          }
          if (from < 7) {
            // Add Avatar Memory System with vector embeddings for Phase 3
            await m.createTable(conversationMemories);
          }
          if (from < 8) {
            // Add durable main chat timeline persistence.
            await m.createTable(mainChatTimelineRecords);
          }
          if (from < 9) {
            // Add Agent Identity tables for Phase 3
            await m.createTable(agentIdentities);
            await _createDefaultAgentIdentities();
          }
          if (from < 10) {
            // Add Coordinator System tables for Phase 4 - Consensus & Conflict Resolution
            await m.createTable(coordinatorStates);
            await m.createTable(coordinatorVotes);
          }
          if (from < 11) {
            // Client-visible local agent-action audit journal (#643)
            await m.createTable(agentActionAuditEntries);
          }
          if (from < 12) {
            // Hub-owned conversation channels (#1065). The JSON file is
            // imported once, then retired.
            await ensureHubChannelTables();
          }
          if (from < 13) {
            // Permissioned business knowledge folders and chunks (#1178).
            await m.createTable(knowledgeFolders);
            await m.createTable(knowledgeChunks);
          }
          if (from < 14) {
            // On-device egress ledger (#1347).
            await m.createTable(egressLedger);
          }
          if (from < 15) {
            // PDF page citation for KnowledgeChunks (#1427).
            await m.addColumn(knowledgeChunks, knowledgeChunks.pageNumber);
          }
        },
      );

  /// Populate initial rate limits
  Future<void> _populateInitialRateLimits() async {
    // GLM (Zhipu)
    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'glm-4-plus',
          provider: 'zhipu',
          displayName: const Value('GLM-4 Plus'),
          concurrentLimit: 20,
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'glm-4-32b-0414-128k',
          provider: 'zhipu',
          displayName: const Value('GLM-4 32B'),
          concurrentLimit: 15,
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'glm-4.5',
          provider: 'zhipu',
          displayName: const Value('GLM-4.5'),
          concurrentLimit: 10,
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'glm-4.7',
          provider: 'zhipu',
          displayName: const Value('GLM-4.7'),
          concurrentLimit: 3,
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'glm-4.7-flash',
          provider: 'zhipu',
          displayName: const Value('GLM-4.7 Flash'),
          concurrentLimit: 1,
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'glm-5',
          provider: 'zhipu',
          displayName: const Value('GLM-5'),
          concurrentLimit: 1,
        ),
        mode: InsertMode.insertOrIgnore);

    // Kimi (Moonshot)
    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'kimi-k2.5',
          provider: 'moonshot',
          displayName: const Value('Kimi K2.5'),
          concurrentLimit: 5, // Estimate
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'kimi-k2-thinking',
          provider: 'moonshot',
          displayName: const Value('Kimi K2 Thinking'),
          concurrentLimit: 3, // Estimate
        ),
        mode: InsertMode.insertOrIgnore);

    // Gemini (Google)
    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'gemini-3-flash',
          provider: 'google',
          displayName: const Value('Gemini 3 Flash'),
          concurrentLimit: 60,
        ),
        mode: InsertMode.insertOrIgnore);

    await into(modelCapacity).insert(
        ModelCapacityCompanion.insert(
          modelId: 'gemini-3-pro',
          provider: 'google',
          displayName: const Value('Gemini 3 Pro'),
          concurrentLimit: 60,
        ),
        mode: InsertMode.insertOrIgnore);
  }

  // ==========================================================================
  // COCKPIT TIMELINE DAO
  // ==========================================================================

  Future<List<MainChatTimelineRecord>> loadMainChatTimelineRecords({
    String? conversationId,
  }) async {
    final rows = await select(mainChatTimelineRecords).get();
    final records = rows
        .map(_mainChatTimelineRecordFromRow)
        .toList(growable: false)
      ..sort(_compareMainChatTimelineRecords);
    if (conversationId == null) {
      return records
          .where((record) => record.scope != MainChatTimelineScope.conversation)
          .toList(growable: false);
    }
    return records
        .where((record) => _isVisibleForConversation(record, conversationId))
        .toList(growable: false);
  }

  Future<List<MainChatTimelineEvent>> loadMainChatTimelineEvents({
    String? conversationId,
  }) async {
    final records = await loadMainChatTimelineRecords(
      conversationId: conversationId,
    );
    return records
        .map((record) => record.toTimelineEvent())
        .toList(growable: false);
  }

  Future<void> appendMainChatTimelineEvents(
    Iterable<MainChatTimelineEvent> events, {
    required String sourceDeviceId,
    String? conversationId,
  }) async {
    final materializedEvents = events.toList(growable: false);
    if (materializedEvents.isEmpty) {
      return;
    }

    await transaction(() async {
      int nextSequence = await _nextMainChatTimelineSequence();
      for (final event in materializedEvents) {
        final record = MainChatTimelineRecord.fromTimelineEvent(
          event,
          sourceDeviceId: sourceDeviceId,
          sourceSequence: nextSequence,
          revision: 1,
          scope: _scopeForEvent(event),
          conversationId: _conversationIdForEvent(
            event,
            conversationId,
          ),
        );
        nextSequence += 1;
        await into(mainChatTimelineRecords).insert(
          _mainChatTimelineCompanion(record),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }

  Future<void> clearMainChatTimelineRecords() async {
    await delete(mainChatTimelineRecords).go();
  }

  Future<int> _nextMainChatTimelineSequence() async {
    final rows = await select(mainChatTimelineRecords).get();
    int maxSequence = 0;
    for (final row in rows) {
      if (row.sourceSequence > maxSequence) {
        maxSequence = row.sourceSequence;
      }
    }
    return maxSequence + 1;
  }

  MainChatTimelineScope _scopeForEvent(MainChatTimelineEvent event) {
    return switch (event.type) {
      MainChatTimelineEventType.chatUser ||
      MainChatTimelineEventType.chatAssistant ||
      MainChatTimelineEventType.chatSystem ||
      MainChatTimelineEventType.toolStarted ||
      MainChatTimelineEventType.toolFinished ||
      MainChatTimelineEventType.artifactCreated =>
        MainChatTimelineScope.conversation,
      MainChatTimelineEventType.restartRecovered =>
        MainChatTimelineScope.device,
      MainChatTimelineEventType.localThinkQueued ||
      MainChatTimelineEventType.localThinkRunning ||
      MainChatTimelineEventType.localThinkCompleted ||
      MainChatTimelineEventType.localThinkCancelled ||
      MainChatTimelineEventType.localThinkFailed ||
      MainChatTimelineEventType.localThinkSkipped =>
        MainChatTimelineScope.global,
    };
  }

  String? _conversationIdForEvent(
    MainChatTimelineEvent event,
    String? fallbackConversationId,
  ) {
    final trimmed = fallbackConversationId?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return switch (event.type) {
      MainChatTimelineEventType.chatUser ||
      MainChatTimelineEventType.chatAssistant ||
      MainChatTimelineEventType.chatSystem ||
      MainChatTimelineEventType.toolStarted ||
      MainChatTimelineEventType.toolFinished ||
      MainChatTimelineEventType.artifactCreated =>
        trimmed,
      _ => null,
    };
  }

  bool _isVisibleForConversation(
    MainChatTimelineRecord record,
    String conversationId,
  ) {
    return switch (record.scope) {
      MainChatTimelineScope.conversation => record.conversationId == conversationId,
      MainChatTimelineScope.global => true,
      MainChatTimelineScope.device => true,
    };
  }

  int _compareMainChatTimelineRecords(
    MainChatTimelineRecord left,
    MainChatTimelineRecord right,
  ) {
    final timestampComparison =
        left.timestampUtc.compareTo(right.timestampUtc);
    if (timestampComparison != 0) {
      return timestampComparison;
    }
    final sequenceComparison =
        left.sourceSequence.compareTo(right.sourceSequence);
    if (sequenceComparison != 0) {
      return sequenceComparison;
    }
    return left.recordId.compareTo(right.recordId);
  }

  MainChatTimelineRecord _mainChatTimelineRecordFromRow(
    MainChatTimelineDbRecord row,
  ) {
    return MainChatTimelineRecord.fromJson(<String, Object?>{
      'recordId': row.recordId,
      'eventId': row.eventId,
      'revision': row.revision,
      'sourceDeviceId': row.sourceDeviceId,
      'sourceSequence': row.sourceSequence,
      'scope': row.scope,
      if (row.conversationId != null) 'conversationId': row.conversationId,
      'eventType': row.eventType,
      'sourceKind': row.sourceKind,
      if (row.sourceId != null) 'sourceId': row.sourceId,
      'timestampUtc': row.timestampUtc.toUtc().toIso8601String(),
      'observedAtUtc': row.observedAtUtc.toUtc().toIso8601String(),
      'title': row.title,
      if (row.summary != null) 'summary': row.summary,
      if (row.bodyRedacted != null) 'bodyRedacted': row.bodyRedacted,
      if (row.artifactName != null) 'artifactName': row.artifactName,
      if (row.localArtifactPath != null) 'localArtifactPath': row.localArtifactPath,
      'safeMetadata': _decodeJsonMap(row.safeMetadataJson),
      'localOnlyMetadata': _decodeJsonMap(row.localOnlyMetadataJson),
      'syncPolicy': row.syncPolicy,
      'sensitivity': row.sensitivity,
      'redactionVersion': row.redactionVersion,
      'payloadVersion': row.payloadVersion,
    });
  }

  MainChatTimelineRecordsCompanion _mainChatTimelineCompanion(
    MainChatTimelineRecord record,
  ) {
    return MainChatTimelineRecordsCompanion.insert(
      recordId: record.recordId,
      eventId: record.eventId,
      revision: record.revision,
      sourceDeviceId: record.sourceDeviceId,
      sourceSequence: record.sourceSequence,
      scope: record.scope.name,
      conversationId: Value(record.conversationId),
      eventType: record.eventType.name,
      sourceKind: record.sourceKind.name,
      sourceId: Value(record.sourceId),
      timestampUtc: record.timestampUtc,
      observedAtUtc: record.observedAtUtc,
      title: record.title,
      summary: Value(record.summary),
      bodyRedacted: Value(record.bodyRedacted),
      artifactName: Value(record.artifactName),
      localArtifactPath: Value(record.localArtifactPath),
      safeMetadataJson: jsonEncode(record.safeMetadata),
      localOnlyMetadataJson: jsonEncode(record.localOnlyMetadata),
      syncPolicy: record.syncPolicy.name,
      sensitivity: record.sensitivity.name,
      redactionVersion: record.redactionVersion,
      payloadVersion: record.payloadVersion,
    );
  }

  Map<String, Object?> _decodeJsonMap(String jsonText) {
    final decoded = jsonDecode(jsonText);
    if (decoded is Map) {
      final converted = <String, Object?>{};
      for (final entry in decoded.entries) {
        converted[entry.key.toString()] = entry.value;
      }
      return converted;
    }
    return const <String, Object?>{};
  }

  // ==========================================================================
  // RATE LIMIT DAO
  // ==========================================================================

  /// Get capacity for a model
  Future<ModelCapacityData?> getModelCapacity(String modelId) =>
      (select(modelCapacity)..where((t) => t.modelId.equals(modelId)))
          .getSingleOrNull();

  /// Get all model capacities
  Future<List<ModelCapacityData>> getAllModelCapacities() =>
      select(modelCapacity).get();

  /// Watch all model capacities (for UI gauge)
  Stream<List<ModelCapacityData>> watchAllModelCapacities() =>
      select(modelCapacity).watch();

  /// Update usage
  Future<void> updateUsage(String modelId, int concurrentChange) async {
    // This needs to be a raw query or transaction to be atomic-ish
    // But for Drift/SQLite, a simple read-modify-write in transaction works
    await transaction(() async {
      final model = await (select(modelCapacity)
            ..where((t) => t.modelId.equals(modelId)))
          .getSingle();
      final newUsage = model.concurrentUsed + concurrentChange;

      await (update(modelCapacity)..where((t) => t.modelId.equals(modelId)))
          .write(
        ModelCapacityCompanion(
          concurrentUsed:
              Value(newUsage < 0 ? 0 : newUsage), // Prevent negative
          lastUpdated: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Sync from API header (Trust but Verify)
  Future<void> syncUsageFromHeader(String modelId, int remaining) async {
    await transaction(() async {
      final model = await (select(modelCapacity)
            ..where((t) => t.modelId.equals(modelId)))
          .getSingle();
      // If API says 50 remaining and limit is 60, then used is 10.
      final calculatedUsed = model.concurrentLimit - remaining;

      await (update(modelCapacity)..where((t) => t.modelId.equals(modelId)))
          .write(
        ModelCapacityCompanion(
          concurrentUsed: Value(calculatedUsed < 0 ? 0 : calculatedUsed),
          lastUpdated: Value(DateTime.now()),
        ),
      );
    });
  }

  // ==========================================================================
  // CONVERSATION DAO
  // ==========================================================================

  /// Get all conversations for a user
  Future<List<Conversation>> getConversations(String userId) =>
      (select(conversations)..where((t) => t.userId.equals(userId))).get();

  /// Get messages for a specific conversation
  Future<List<Message>> getMessages(String conversationId) =>
      (select(messages)..where((t) => t.conversationId.equals(conversationId)))
          .get();

  /// Insert a new message
  Future<int> addMessage(MessagesCompanion entry) =>
      into(messages).insert(entry);

  /// Create a new conversation
  Future<void> createConversation(ConversationsCompanion entry) =>
      into(conversations).insert(entry);

  // ==========================================================================
  // AGENTS DAO
  // ==========================================================================

  /// Upsert an agent
  Future<void> upsertAgent(AgentsCompanion entry) =>
      into(agents).insert(entry, mode: InsertMode.insertOrReplace);

  /// Get all agents
  Future<List<Agent>> getAllAgents() => select(agents).get();

  /// Get agent by ID
  Future<Agent?> getAgentById(String id) =>
      (select(agents)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Delete old agents
  Future<int> deleteOldAgents(Duration age) async {
    final cutoff = DateTime.now().subtract(age);
    return (delete(agents)
          ..where((t) => t.updatedAt.isSmallerThanValue(cutoff)))
        .go();
  }

  // ==========================================================================
  // AGENT EVENTS DAO (Sync)
  // ==========================================================================

  /// Add an agent event
  Future<void> addAgentEvent(AgentEventsCompanion entry) =>
      into(agentEvents).insert(entry, mode: InsertMode.insertOrReplace);

  /// Get unsynced events
  Future<List<AgentEvent>> getUnsyncedEvents({int limit = 100}) =>
      (select(agentEvents)
            ..where((t) => t.synced.equals(false))
            ..orderBy([(t) => OrderingTerm(expression: t.timestamp)])
            ..limit(limit))
          .get();

  /// Mark events as synced
  Future<void> markEventsSynced(List<String> eventIds) async {
    await (update(agentEvents)..where((t) => t.id.isIn(eventIds)))
        .write(AgentEventsCompanion(
      synced: const Value(true),
      syncedAt: Value(DateTime.now()),
    ));
  }

  /// Get events by type
  Future<List<AgentEvent>> getEventsByType(String eventType,
          {int limit = 100}) =>
      (select(agentEvents)
            ..where((t) => t.eventType.equals(eventType))
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ])
            ..limit(limit))
          .get();

  /// Delete old synced events (cleanup)
  Future<int> deleteOldSyncedEvents(Duration age) async {
    final cutoff = DateTime.now().subtract(age);
    return (delete(agentEvents)
          ..where((t) =>
              t.synced.equals(true) & t.timestamp.isSmallerThanValue(cutoff)))
        .go();
  }

  // ==========================================================================
  // FILE INDEX DAO (Full Context)
  // ==========================================================================

  /// Index a file
  Future<void> indexFile(FileIndexCompanion entry) =>
      into(fileIndex).insert(entry, mode: InsertMode.insertOrReplace);

  /// Index multiple files (batch)
  Future<void> indexFilesBatch(List<FileIndexCompanion> entries) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(fileIndex, entries);
    });
  }

  /// Search files by name
  Future<List<FileIndexData>> searchFilesByName(String query,
          {int limit = 50}) =>
      (select(fileIndex)
            ..where((t) => t.filename.like('%$query%'))
            ..limit(limit))
          .get();

  /// Search files by path
  Future<List<FileIndexData>> searchFilesByPath(String query,
          {int limit = 50}) =>
      (select(fileIndex)
            ..where((t) => t.path.like('%$query%'))
            ..limit(limit))
          .get();

  /// Get files by extension
  Future<List<FileIndexData>> getFilesByExtension(String ext,
          {int limit = 100}) =>
      (select(fileIndex)
            ..where((t) => t.extension.equals(ext))
            ..limit(limit))
          .get();

  /// Get indexed file count
  Future<int> getIndexedFileCount() async {
    final result = await select(fileIndex).get();
    return result.length;
  }

  /// Get indexed directory count
  Future<int> getIndexedDirectoryCount() async {
    final result = await (select(fileIndex)
          ..where((t) => t.isDirectory.equals(true)))
        .get();
    return result.length;
  }

  /// Clear file index
  Future<int> clearFileIndex() => delete(fileIndex).go();

  /// Get file by path
  Future<FileIndexData?> getFileByPath(String path) =>
      (select(fileIndex)..where((t) => t.path.equals(path))).getSingleOrNull();

  /// Delete file from index
  Future<int> deleteFileFromIndex(String path) =>
      (delete(fileIndex)..where((t) => t.path.equals(path))).go();

  /// Cache file content
  Future<void> cacheFileContent(String filePath, String content) =>
      into(fileContentCache).insert(
        FileContentCacheCompanion(
          filePath: Value(filePath),
          content: Value(content),
        ),
        mode: InsertMode.insertOrReplace,
      );

  /// Get cached file content
  Future<FileContentCacheData?> getCachedContent(String filePath) =>
      (select(fileContentCache)..where((t) => t.filePath.equals(filePath)))
          .getSingleOrNull();

  /// Clear old cached content
  Future<int> clearOldCache(Duration age) async {
    final cutoff = DateTime.now().subtract(age);
    return (delete(fileContentCache)
          ..where((t) => t.cachedAt.isSmallerThanValue(cutoff)))
        .go();
  }

  // ==========================================================================
  // SYNC QUEUE DAO
  // ==========================================================================

  /// Add to sync queue
  Future<void> enqueueSync(SyncQueueCompanion entry) =>
      into(syncQueue).insert(entry);

  /// Get pending sync items
  Future<List<SyncQueueData>> getPendingSyncItems({int limit = 100}) =>
      (select(syncQueue)
            ..orderBy([(t) => OrderingTerm(expression: t.createdAt)])
            ..limit(limit))
          .get();

  /// Remove from sync queue
  Future<int> dequeueSync(int id) =>
      (delete(syncQueue)..where((t) => t.id.equals(id))).go();

  /// Increment retry count
  Future<void> incrementRetry(int id) async {
    final item =
        await (select(syncQueue)..where((t) => t.id.equals(id))).getSingle();
    await (update(syncQueue)..where((t) => t.id.equals(id)))
        .write(SyncQueueCompanion(retryCount: Value(item.retryCount + 1)));
  }

  /// Clear old sync queue items
  Future<int> clearOldSyncQueue(Duration age) async {
    final cutoff = DateTime.now().subtract(age);
    return (delete(syncQueue)
          ..where((t) => t.createdAt.isSmallerThanValue(cutoff)))
        .go();
  }

  // ==========================================================================
  // AGENT LOGS DAO
  // ==========================================================================

  /// Log an agent activity
  Future<void> logAgent(String level, String message, {String? context}) =>
      into(agentLogs).insert(AgentLogsCompanion(
        level: Value(level),
        message: Value(message),
        context: Value(context),
      ));

  /// Get recent logs
  Future<List<AgentLog>> getRecentLogs({int limit = 100}) => (select(agentLogs)
        ..orderBy([
          (t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
        ])
        ..limit(limit))
      .get();

  /// Get logs by level
  Future<List<AgentLog>> getLogsByLevel(String level, {int limit = 100}) =>
      (select(agentLogs)
            ..where((t) => t.level.equals(level))
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ])
            ..limit(limit))
          .get();

  /// Clear old logs
  Future<int> clearOldLogs(Duration age) async {
    final cutoff = DateTime.now().subtract(age);
    return (delete(agentLogs)
          ..where((t) => t.timestamp.isSmallerThanValue(cutoff)))
        .go();
  }

  // ==========================================================================
  // AGENT ACTION AUDIT DAO (#643)
  // ==========================================================================

  Future<int> insertAgentActionAudit(
          AgentActionAuditEntriesCompanion entry) =>
      into(agentActionAuditEntries).insert(entry);

  Future<List<AgentActionAuditEntry>> getAgentActionAuditEntries(
          {int limit = 500}) =>
      (select(agentActionAuditEntries)
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc),
              (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
            ])
            ..limit(limit))
          .get();

  Future<int> clearOldAgentActionAuditEntries(Duration age) async {
    final cutoff = DateTime.now().subtract(age);
    return (delete(agentActionAuditEntries)
          ..where((t) => t.timestamp.isSmallerThanValue(cutoff)))
        .go();
  }

  // ==========================================================================
  // AVATAR DAO
  // ==========================================================================

  /// Get all avatar profiles
  Future<List<AvatarProfile>> getAllAvatarProfiles() =>
      select(avatarProfiles).get();

  /// Get active avatar profile
  Future<AvatarProfile?> getActiveAvatarProfile() async {
    final profiles = await select(avatarProfiles).get();
    return profiles.isNotEmpty ? profiles.first : null;
  }

  /// Create default avatar profile
  Future<void> _createDefaultAvatarProfile() async {
    final existing = await select(avatarProfiles).get();
    if (existing.isEmpty) {
      await into(avatarProfiles).insert(AvatarProfilesCompanion.insert(
        id: 'default-avatar',
        name: 'Avatar',
        level: const Value(1),
        xp: const Value(0),
        xpToNextLevel: const Value(100),
        traits: const Value(
            '{"friendliness":0.7,"curiosity":0.6,"humor":0.5,"formality":0.4,"empathy":0.8}'),
      ));
    }
  }

  /// Update avatar profile
  Future<void> updateAvatarProfile(AvatarProfilesCompanion entry) =>
      into(avatarProfiles).insert(entry, mode: InsertMode.insertOrReplace);

  /// Award XP to avatar
  Future<void> awardXP(int amount) async {
    final profile = await getActiveAvatarProfile();
    if (profile == null) return;

    int newXp = profile.xp + amount;
    int newLevel = profile.level;
    int newXpToNextLevel = profile.xpToNextLevel;

    // Check for level up
    while (newXp >= newXpToNextLevel) {
      newLevel++;
      newXp -= newXpToNextLevel;
      newXpToNextLevel = (newXpToNextLevel * 1.5).toInt();
    }

    await into(avatarProfiles).insert(
      AvatarProfilesCompanion(
        id: Value(profile.id),
        xp: Value(newXp),
        level: Value(newLevel),
        xpToNextLevel: Value(newXpToNextLevel),
        lastInteraction: Value(DateTime.now()),
      ),
      mode: InsertMode.insertOrReplace,
    );
  }

  // Achievement DAO

  /// Get all achievements
  Future<List<Achievement>> getAllAchievements() => select(achievements).get();

  /// Get unlocked achievements
  Future<List<Achievement>> getUnlockedAchievements() => (select(achievements)
        ..where((t) => t.unlockedAt.isNotNull())
        ..orderBy([
          (t) => OrderingTerm(expression: t.unlockedAt, mode: OrderingMode.desc)
        ]))
      .get();

  /// Insert achievement
  Future<void> insertAchievement(AchievementsCompanion entry) =>
      into(achievements).insert(entry, mode: InsertMode.insertOrIgnore);

  /// Unlock achievement
  Future<void> unlockAchievement(String achievementId) async {
    final existing = await (select(achievements)
          ..where((t) => t.achievementId.equals(achievementId)))
        .getSingleOrNull();
    if (existing == null) {
      return;
    }
    await (update(achievements)
          ..where((t) => t.achievementId.equals(achievementId)))
        .write(AchievementsCompanion(
      unlockedAt: Value(DateTime.now()),
    ));
  }

  // Avatar Memory DAO

  /// Store avatar memory
  Future<void> insertAvatarMemoryEntry(AvatarMemoryEntriesCompanion entry) =>
      into(avatarMemoryEntries).insert(entry);

  /// Get all avatar memories
  Future<List<AvatarMemoryEntry>> getAllAvatarMemoryEntries() =>
      (select(avatarMemoryEntries)
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ]))
          .get();

  /// Search memories by tag
  Future<List<AvatarMemoryEntry>> searchMemoriesByTag(String tag) =>
      (select(avatarMemoryEntries)
            ..where((t) => t.tags.like('%$tag%'))
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ]))
          .get();

  /// Delete old memories
  Future<int> deleteOldAvatarMemories(DateTime cutoff) =>
      (delete(avatarMemoryEntries)
            ..where((t) => t.timestamp.isSmallerThanValue(cutoff)))
          .go();

  // ==========================================================================
  // CONVERSATION MEMORY DAO (Avatar Memory System with Vector Embeddings)
  // ==========================================================================

  /// Get all memories for a specific conversation
  Future<List<ConversationMemory>> getMemoriesForConversation(
          String conversationId) =>
      (select(conversationMemories)
            ..where((t) => t.conversationId.equals(conversationId))
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ]))
          .get();

  /// Insert a new memory with embedding
  Future<void> insertMemory(ConversationMemoriesCompanion memory) =>
      into(conversationMemories).insert(memory);

  /// Get all memories that have embeddings (non-empty JSON arrays).
  Future<List<ConversationMemory>> getAllMemoriesWithEmbeddings() async {
    final all = await (select(conversationMemories)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ]))
        .get();
    // Filter out memories with empty or minimal embeddings
    return all.where((m) => m.embedding.length > 4).toList();
  }

  /// Search memories by content and summary text.
  ///
  /// This is a database-backed fallback until vector similarity search is
  /// implemented. It keeps the search fast and avoids loading every memory into
  /// Dart just to filter it in memory.
  Future<List<ConversationMemory>> searchMemoriesByContent(
      String searchTerm) async {
    final term = searchTerm.trim();
    if (term.isEmpty) {
      return getRecentMemories();
    }

    final pattern = '%$term%';
    final query = select(conversationMemories)
      ..where((t) => t.content.like(pattern) | t.summary.like(pattern))
      ..orderBy([
        (t) => OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
      ])
      ..limit(100);

    return query.get();
  }

  /// Delete memories for a specific conversation
  Future<int> deleteMemoriesForConversation(String conversationId) =>
      (delete(conversationMemories)
            ..where((t) => t.conversationId.equals(conversationId)))
          .go();

  /// Get recent memories across all conversations
  Future<List<ConversationMemory>> getRecentMemories({int limit = 50}) =>
      (select(conversationMemories)
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ])
            ..limit(limit))
          .get();

  // ==========================================================================
  // DESKTOP CONTROL DAO
  // ==========================================================================

  // Clipboard History DAO

  /// Insert clipboard entry
  Future<void> insertClipboardEntry(ClipboardHistoryCompanion entry) =>
      into(clipboardHistory).insert(entry);

  /// Get all clipboard entries
  Future<List<ClipboardHistoryData>> getAllClipboardEntries() =>
      (select(clipboardHistory)
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ]))
          .get();

  /// Delete clipboard entry
  Future<int> deleteClipboardEntry(int id) =>
      (delete(clipboardHistory)..where((t) => t.id.equals(id))).go();

  /// Clear clipboard history
  Future<int> clearClipboardHistory() => delete(clipboardHistory).go();

  // Action History DAO

  /// Insert action history entry
  Future<void> insertActionHistoryEntry(ActionHistoryEntriesCompanion entry) =>
      into(actionHistoryEntries).insert(entry);

  /// Get all action history entries
  Future<List<ActionHistoryEntry>> getAllActionHistoryEntries() =>
      (select(actionHistoryEntries)
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
            ]))
          .get();

  /// Clear action history
  Future<int> clearActionHistory() => delete(actionHistoryEntries).go();

  // Macros DAO

  /// Insert macro
  Future<void> insertMacro(MacrosCompanion entry) => into(macros).insert(entry);

  /// Get all macros
  Future<List<Macro>> getAllMacros() => select(macros).get();

  /// Get macro by ID
  Future<Macro?> getMacroById(String id) =>
      (select(macros)..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Update macro last used
  Future<void> updateMacroLastUsed(String id) =>
      (update(macros)..where((t) => t.id.equals(id))).write(MacrosCompanion(
        lastUsed: Value(DateTime.now()),
      ));

  /// Delete macro
  Future<int> deleteMacro(String id) =>
      (delete(macros)..where((t) => t.id.equals(id))).go();

  // ==========================================================================
  // LLM PROVIDER DAO
  // ==========================================================================

  /// Get all configured providers
  /// Note: This uses raw SQL since the generated code might not be updated yet
  Future<List<dynamic>> getAllProviders() {
    return customSelect(
      'SELECT * FROM llm_providers ORDER BY created_at DESC',
    ).get();
  }

  /// Get provider by ID
  Future<QueryRow?> getProviderById(String id) {
    return customSelect(
      'SELECT * FROM llm_providers WHERE id = ?',
      variables: [Variable(id)],
    ).getSingleOrNull();
  }

  /// Get default provider
  Future<QueryRow?> getDefaultProvider() {
    return customSelect(
      'SELECT * FROM llm_providers WHERE is_default = 1 LIMIT 1',
    ).getSingleOrNull();
  }

  /// Get providers by type
  Future<List<dynamic>> getProvidersByType(String type) {
    return customSelect(
      'SELECT * FROM llm_providers WHERE type = ?',
      variables: [Variable(type)],
    ).get();
  }

  /// Insert or update a provider
  Future<void> upsertProvider(Map<String, dynamic> data) {
    final keys = data.keys.join(', ');
    final updates = data.keys
        .where((k) => k != 'created_at')
        .map((k) => '$k = excluded.$k')
        .join(', ');

    final valueList = data.values.toList();
    final placeholders =
        List.generate(valueList.length, (i) => '?$i').join(', ');

    return customUpdate(
      'INSERT INTO llm_providers ($keys) VALUES ($placeholders) '
      'ON CONFLICT(id) DO UPDATE SET $updates, updated_at = datetime("now")',
      variables: List.generate(valueList.length, (i) => Variable(valueList[i])),
    );
  }

  /// Delete a provider
  Future<int> deleteProvider(String id) {
    return customUpdate(
      'DELETE FROM llm_providers WHERE id = ?',
      variables: [Variable(id)],
    );
  }

  /// Set a provider as default (unsets others)
  Future<void> setDefaultProvider(String id) async {
    await transaction(() async {
      // Unset all existing defaults
      await customUpdate(
        'UPDATE llm_providers SET is_default = 0',
      );

      // Set new default
      await customUpdate(
        'UPDATE llm_providers SET is_default = 1 WHERE id = ?',
        variables: [Variable(id)],
      );
    });
  }

  /// Check if any providers are configured
  Future<bool> hasProviders() async {
    final result = await customSelect(
      'SELECT COUNT(*) as count FROM llm_providers',
    ).getSingle();
    return (result.data['count'] as int) > 0;
  }

  // ==========================================================================
  // AVATAR PERSONALITY ENGINE DAO
  // ==========================================================================

  // Avatar profile operations

  /// Get avatar personality profile
  Future<AvatarPersonalityProfile> getAvatarProfile() async {
    final profiles = await select(avatarPersonalityProfiles).get();
    if (profiles.isEmpty) {
      // Create default profile
      final defaultProfile = AvatarPersonalityProfile(
        id: 'default',
        agentName: 'Agent',
        personalityTraits:
            '{"formality":0.5,"humor":0.5,"enthusiasm":0.5,"empathy":0.5}',
        evolutionStage: 'curious_explorer',
        conversationCount: 0,
        depthScore: 0.0,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await into(avatarPersonalityProfiles).insert(defaultProfile);
      return defaultProfile;
    }
    return profiles.first;
  }

  /// Update avatar personality traits
  Future<void> updateAvatarTraits(Map<String, double> traits) async {
    final json = jsonEncode(traits);
    final now = DateTime.now().millisecondsSinceEpoch;
    await (update(avatarPersonalityProfiles)
          ..where((tbl) => tbl.id.equals('default')))
        .write(AvatarPersonalityProfilesCompanion(
      personalityTraits: Value(json),
      updatedAt: Value(now),
    ));
  }

  /// Update agent name
  Future<void> updateAgentName(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (update(avatarPersonalityProfiles)
          ..where((tbl) => tbl.id.equals('default')))
        .write(AvatarPersonalityProfilesCompanion(
      agentName: Value(name),
      updatedAt: Value(now),
    ));
  }

  /// Update evolution stage
  Future<void> updateEvolutionStage(String stage) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (update(avatarPersonalityProfiles)
          ..where((tbl) => tbl.id.equals('default')))
        .write(AvatarPersonalityProfilesCompanion(
      evolutionStage: Value(stage),
      updatedAt: Value(now),
    ));
  }

  /// Create default avatar personality profile
  Future<void> _createDefaultAvatarPersonalityProfile() async {
    final existing = await select(avatarPersonalityProfiles).get();
    if (existing.isEmpty) {
      await into(avatarPersonalityProfiles).insert(
        AvatarPersonalityProfile(
          id: 'default',
          agentName: 'Agent',
          personalityTraits:
              '{"formality":0.5,"humor":0.5,"enthusiasm":0.5,"empathy":0.5}',
          evolutionStage: 'curious_explorer',
          conversationCount: 0,
          depthScore: 0.0,
          createdAt: DateTime.now().millisecondsSinceEpoch,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }
  }

  /// Create default agent identities on first run
  Future<void> _createDefaultAgentIdentities() async {
    final existing = await select(agentIdentities).get();
    if (existing.isNotEmpty) return;

    final now = DateTime.now();
    await batch((batch) {
      batch.insert(agentIdentities, AgentIdentity(
        id: 'benjamin',
        name: 'Benjamin',
        role: 'reviewer',
        personalityTraits: '{"formality":0.8,"humor":0.3,"enthusiasm":0.4,"empathy":0.6}',
        systemPrompt: 'You are Benjamin, a meticulous reviewer. You analyze actions for risks, edge cases, and unintended consequences before approving them. You are cautious, thorough, and value precision over speed.',
        capabilities: '["review","risk_analysis","audit"]',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ));
      batch.insert(agentIdentities, AgentIdentity(
        id: 'harper',
        name: 'Harper',
        role: 'secondary',
        personalityTraits: '{"formality":0.4,"humor":0.7,"enthusiasm":0.8,"empathy":0.9}',
        systemPrompt: 'You are Harper, a creative and empathetic collaborator. You excel at research, brainstorming, and understanding user needs. You bring warmth and creativity to every interaction.',
        capabilities: '["research","brainstorming","user_advocacy"]',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ));
      batch.insert(agentIdentities, AgentIdentity(
        id: 'hermes',
        name: 'Hermes',
        role: 'primary',
        personalityTraits: '{"formality":0.5,"humor":0.5,"enthusiasm":0.6,"empathy":0.7}',
        systemPrompt: 'You are Hermes, the primary agent. You coordinate all activities, delegate tasks to other agents, and serve as the main interface with the user. You are balanced, reliable, and efficient.',
        capabilities: '["coordination","delegation","execution","communication"]',
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ));
      batch.insert(agentIdentities, AgentIdentity(
        id: 'coordinator',
        name: 'Coordinator',
        role: 'coordinator',
        personalityTraits: '{"formality":0.6,"humor":0.4,"enthusiasm":0.5,"empathy":0.5}',
        systemPrompt: 'You are the Coordinator agent. You orchestrate multi-agent workflows, manage task queues, and ensure smooth collaboration between agents. You are organized, diplomatic, and strategic.',
        capabilities: '["orchestration","task_management","workflow_design"]',
        isActive: false,
        createdAt: now,
        updatedAt: now,
      ));
    });
  }

  // Evolution history operations

  /// Record evolution event
  Future<void> recordEvolution({
    required String fromStage,
    required String toStage,
    required String triggerReason,
    required String context,
    required String confirmedBy,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await into(evolutionHistoryTable).insert(EvolutionHistoryTableCompanion(
      id: Value(const Uuid().v4()),
      avatarId: const Value('default'),
      fromStage: Value(fromStage),
      toStage: Value(toStage),
      triggerReason: Value(triggerReason),
      context: Value(context),
      confirmedBy: Value(confirmedBy),
      triggeredAt: Value(now),
    ));
  }

  /// Get evolution history
  Future<List<EvolutionHistory>> getEvolutionHistory() async {
    return await (select(evolutionHistoryTable)
          ..orderBy([(t) => OrderingTerm.desc(t.triggeredAt)]))
        .get();
  }

  // Depth metrics operations

  /// Add conversation depth metrics
  Future<void> addConversationDepthMetrics(
      ConversationDepthMetricsCompanion metric) async {
    await into(conversationDepthMetrics).insert(metric);
  }

  /// Insert or replace the depth metrics row with this id. Used to keep one
  /// row per chat session and refresh it as the session grows.
  Future<void> upsertConversationDepthMetrics(
      ConversationDepthMetricsCompanion metric) async {
    await into(conversationDepthMetrics)
        .insert(metric, mode: InsertMode.insertOrReplace);
  }

  /// Every depth metrics row (one per tracked chat session).
  Future<List<ConversationDepthMetric>> getAllDepthMetrics() =>
      select(conversationDepthMetrics).get();

  /// Store the avatar's conversation count and overall depth score.
  Future<void> updateAvatarProgress({
    required int conversationCount,
    required double depthScore,
  }) async {
    await getAvatarProfile(); // creates the default profile if missing
    await (update(avatarPersonalityProfiles)
          ..where((tbl) => tbl.id.equals('default')))
        .write(AvatarPersonalityProfilesCompanion(
      conversationCount: Value(conversationCount),
      depthScore: Value(depthScore),
      updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
    ));
  }

  /// Mark an achievement as unlocked, creating its row when needed.
  /// Returns true when it was newly unlocked.
  Future<bool> unlockAchievementById(String achievementId) async {
    final existing = await (select(achievements)
          ..where((t) => t.achievementId.equals(achievementId)))
        .getSingleOrNull();
    if (existing?.unlockedAt != null) return false;
    if (existing == null) {
      await into(achievements).insert(AchievementsCompanion.insert(
        avatarId: 'default',
        achievementId: achievementId,
        achievementType: 'progress',
        title: achievementId,
        unlockedAt: Value(DateTime.now()),
      ));
    } else {
      await unlockAchievement(achievementId);
    }
    return true;
  }

  /// Get recent depth metrics
  Future<List<ConversationDepthMetric>> getDepthMetrics() async {
    return await (select(conversationDepthMetrics)
          ..orderBy([(t) => OrderingTerm.desc(t.timestamp)])
          ..limit(20))
        .get();
  }

  /// Get depth metrics for a specific conversation
  Future<List<ConversationDepthMetric>> getDepthMetricsForConversation(
      String conversationId) async {
    return await (select(conversationDepthMetrics)
          ..where((tbl) => tbl.conversationId.equals(conversationId)))
        .get();
  }

  // ==========================================================================
  // CONSCIENCE SYSTEM DAO (Phase 1 - Storage Layer)
  // ==========================================================================

  // Agent Thoughts DAO

  /// Insert a new agent thought
  Future<void> insertThought(AgentThoughtsCompanion entry) =>
      into(agentThoughts).insert(entry);

  /// Get thoughts by agent
  Future<List<AgentThought>> getThoughtsByAgent(String agent,
      {int limit = 50}) async {
    return await (select(agentThoughts)
          ..where((tbl) => tbl.agent.equals(agent))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get thoughts by channel
  Future<List<AgentThought>> getThoughtsByChannel(String channel,
      {int limit = 50}) async {
    return await (select(agentThoughts)
          ..where((tbl) => tbl.channel.equals(channel))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get recent thoughts
  Future<List<AgentThought>> getRecentThoughts({int limit = 50}) async {
    return await (select(agentThoughts)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get thoughts by type
  Future<List<AgentThought>> getThoughtsByType(String thoughtType,
      {int limit = 50}) async {
    return await (select(agentThoughts)
          ..where((tbl) => tbl.thoughtType.equals(thoughtType))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  // Conscience Decisions DAO

  /// Insert a new decision
  Future<void> insertDecision(ConscienceDecisionsCompanion entry) =>
      into(conscienceDecisions).insert(entry);

  /// Get pending decisions
  Future<List<ConscienceDecision>> getPendingDecisions({int limit = 50}) async {
    return await (select(conscienceDecisions)
          ..where((tbl) => tbl.status.equals('pending'))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get decisions by status
  Future<List<ConscienceDecision>> getDecisionsByStatus(String status,
      {int limit = 50}) async {
    return await (select(conscienceDecisions)
          ..where((tbl) => tbl.status.equals(status))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get decisions by risk level
  Future<List<ConscienceDecision>> getDecisionsByRiskLevel(String riskLevel,
      {int limit = 50}) async {
    return await (select(conscienceDecisions)
          ..where((tbl) => tbl.riskLevel.equals(riskLevel))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get all decisions
  Future<List<ConscienceDecision>> getAllDecisions({int limit = 50}) async {
    return await (select(conscienceDecisions)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Update decision verdict
  Future<void> updateDecisionVerdict(
      String id, String verdict, String reviewer, String reasoning) async {
    await (update(conscienceDecisions)..where((tbl) => tbl.id.equals(id)))
        .write(ConscienceDecisionsCompanion(
      verdict: Value(verdict),
      reviewer: Value(reviewer),
      reasoning: Value(reasoning),
      status: Value('reviewed'),
    ));
  }

  /// Get decision by ID
  Future<ConscienceDecision?> getDecisionById(String id) =>
      (select(conscienceDecisions)..where((tbl) => tbl.id.equals(id)))
          .getSingleOrNull();

  // ==========================================================================
  // AGENT IDENTITY DAO (Phase 3 - Persistent Agent Identities)
  // ==========================================================================

  /// Insert a new agent identity
  Future<void> insertAgentIdentity(AgentIdentitiesCompanion entry) =>
      into(agentIdentities).insert(entry, mode: InsertMode.insertOrReplace);

  /// Get all agent identities
  Future<List<AgentIdentity>> getAllAgentIdentities() =>
      select(agentIdentities).get();

  /// Get agent identity by ID
  Future<AgentIdentity?> getAgentIdentityById(String id) =>
      (select(agentIdentities)..where((tbl) => tbl.id.equals(id)))
          .getSingleOrNull();

  /// Get agent identities by role
  Future<List<AgentIdentity>> getAgentIdentitiesByRole(String role) =>
      (select(agentIdentities)..where((tbl) => tbl.role.equals(role))).get();

  /// Get active agent identities
  Future<List<AgentIdentity>> getActiveAgentIdentities() =>
      (select(agentIdentities)..where((tbl) => tbl.isActive.equals(true)))
          .get();

  /// Update an agent identity
  Future<void> updateAgentIdentity(AgentIdentitiesCompanion entry) =>
      into(agentIdentities).insert(entry, mode: InsertMode.insertOrReplace);

  /// Delete an agent identity
  Future<int> deleteAgentIdentity(String id) =>
      (delete(agentIdentities)..where((tbl) => tbl.id.equals(id))).go();

  /// Set an agent as active (deactivates others)
  Future<void> setActiveAgent(String id) async {
    await transaction(() async {
      // Deactivate all
      await update(agentIdentities).write(
        AgentIdentitiesCompanion(isActive: const Value(false)),
      );
      // Activate the target
      await (update(agentIdentities)..where((tbl) => tbl.id.equals(id)))
          .write(
        AgentIdentitiesCompanion(
          isActive: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Get the primary (active) agent identity
  Future<AgentIdentity?> getPrimaryAgentIdentity() async {
    final active = await getActiveAgentIdentities();
    if (active.isNotEmpty) return active.first;
    // Fallback: get the primary role agent
    final primaries = await getAgentIdentitiesByRole('primary');
    return primaries.isNotEmpty ? primaries.first : null;
  }

  // ==========================================================================
  // COORDINATOR SYSTEM DAO (Phase 4 - Consensus & Conflict Resolution)
  // ==========================================================================

  /// Insert a new coordinator state
  Future<void> insertCoordinatorState(CoordinatorStatesCompanion entry) =>
      into(coordinatorStates).insert(entry);

  /// Get coordinator state by ID
  Future<CoordinatorState?> getCoordinatorStateById(String id) =>
      (select(coordinatorStates)..where((tbl) => tbl.id.equals(id)))
          .getSingleOrNull();

  /// Get coordinator state by decision ID
  Future<CoordinatorState?> getCoordinatorStateByDecisionId(
          String decisionId) =>
      (select(coordinatorStates)
            ..where((tbl) => tbl.decisionId.equals(decisionId)))
          .getSingleOrNull();

  /// Get open coordinator states
  Future<List<CoordinatorState>> getOpenCoordinatorStates(
      {int limit = 50}) async {
    return await (select(coordinatorStates)
          ..where((tbl) => tbl.status.equals('open'))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get coordinator states by status
  Future<List<CoordinatorState>> getCoordinatorStatesByStatus(String status,
      {int limit = 50}) async {
    return await (select(coordinatorStates)
          ..where((tbl) => tbl.status.equals(status))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Update coordinator state
  Future<void> updateCoordinatorState(
      String id, CoordinatorStatesCompanion entry) async {
    await (update(coordinatorStates)..where((tbl) => tbl.id.equals(id)))
        .write(entry);
  }

  /// Insert a new coordinator vote
  Future<void> insertCoordinatorVote(CoordinatorVotesCompanion entry) =>
      into(coordinatorVotes).insert(entry);

  /// Get votes for a coordinator session
  Future<List<CoordinatorVote>> getCoordinatorVotes(String coordinatorId,
      {int limit = 50}) async {
    return await (select(coordinatorVotes)
          ..where((tbl) => tbl.coordinatorId.equals(coordinatorId))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.timestamp, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  /// Get all coordinator states
  Future<List<CoordinatorState>> getAllCoordinatorStates(
      {int limit = 50}) async {
    return await (select(coordinatorStates)
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc)
          ])
          ..limit(limit))
        .get();
  }

  // ==========================================================================
  // DATA PORTABILITY (export / delete / verify)
  // ==========================================================================

  /// Tables that hold user or agent-generated content (must be empty after wipe).
  /// System seed tables (model_capacity, agent_identities) are excluded.
  static const Set<String> userContentTableNames = {
    'users',
    'conversations',
    'messages',
    'main_chat_timeline_records',
    'agent_logs',
    'agents',
    'agent_events',
    'sync_queue',
    'file_index',
    'file_content_cache',
    'knowledge_folders',
    'knowledge_chunks',
    'llm_providers',
    'llm_requests',
    'avatar_profiles',
    'achievements',
    'avatar_memory_entries',
    'clipboard_history',
    'action_history_entries',
    'macros',
    'avatar_personality_profiles',
    'evolution_history_table',
    'conversation_depth_metrics',
    'conversation_memories',
    'agent_thoughts',
    'conscience_decisions',
    'coordinator_states',
    'coordinator_votes',
    'agent_action_audit_entries',
  };

  /// Export every Drift table as a map of table name → list of row maps.
  Future<Map<String, List<Map<String, dynamic>>>> exportAllTablesAsMaps() async {
    final result = <String, List<Map<String, dynamic>>>{};
    for (final table in allTables) {
      final name = table.actualTableName;
      final rows = await customSelect(
        'SELECT * FROM "$name"',
        readsFrom: {table},
      ).get();
      result[name] = rows
          .map((row) => Map<String, dynamic>.from(row.data))
          .toList(growable: false);
    }
    return result;
  }

  /// Count rows in every Drift table.
  Future<Map<String, int>> countAllTableRows() async {
    final counts = <String, int>{};
    for (final table in allTables) {
      final name = table.actualTableName;
      final row = await customSelect(
        'SELECT COUNT(*) AS c FROM "$name"',
        readsFrom: {table},
      ).getSingle();
      counts[name] = row.read<int>('c');
    }
    return counts;
  }

  /// Permanently delete all rows from every Drift table.
  ///
  /// When [reseedDefaults] is true, recreates non-user infrastructure seeds
  /// (rate-limit capacity + default agent identities) so the app keeps working.
  /// Returns the pre-delete row counts per table.
  Future<Map<String, int>> deleteAllAgentData({
    bool reseedDefaults = true,
  }) async {
    final before = await countAllTableRows();

    // Restore the previous setting afterwards: the app runs with foreign keys
    // off, and turning them on here made later inserts that reference rows
    // kept outside this database fail until the next restart.
    final fkRows = await customSelect('PRAGMA foreign_keys').get();
    final hadForeignKeys =
        fkRows.isNotEmpty && fkRows.first.data.values.first == 1;
    await customStatement('PRAGMA foreign_keys = OFF');
    try {
      await transaction(() async {
        for (final table in allTables) {
          await customStatement('DELETE FROM "${table.actualTableName}"');
        }
      });
    } finally {
      if (hadForeignKeys) {
        await customStatement('PRAGMA foreign_keys = ON');
      }
    }

    if (reseedDefaults) {
      await _populateInitialRateLimits();
      await _createDefaultAgentIdentities();
    }

    return before;
  }

  /// True when every user-content table has zero rows.
  Future<bool> isUserContentEmpty() async {
    final counts = await countAllTableRows();
    for (final name in userContentTableNames) {
      if ((counts[name] ?? 0) > 0) {
        return false;
      }
    }
    return true;
  }
}
