import '../services/agent_session/channel.dart';
import 'message.dart';

/// Represents a chat conversation containing multiple messages
class Conversation {
  final String id;
  final String title;
  final List<Message> messages;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? model; // Default model for this conversation
  final Map<String, dynamic> metadata; // Additional conversation data

  /// Runtime session id each harness uses for this conversation's channel
  /// (harness id -> runtime session id). Read through `RuntimeSessionMap`;
  /// never the conversation's identity (#1065, #1067).
  final Map<String, String> runtimeSessions;

  final ConversationChannel? _channel;

  const Conversation({
    required this.id,
    required this.title,
    required this.messages,
    required this.createdAt,
    required this.updatedAt,
    this.model,
    this.metadata = const {},
    this.runtimeSessions = const {},
    ConversationChannel? channel,
  }) : _channel = channel;

  /// The channel this conversation belongs to (#1067).
  ///
  /// A conversation saved before channels existed has none stored; it maps
  /// to a `direct` channel whose id is the conversation id, so the single
  /// [pistisaiChannelId] conversation becomes the default direct channel.
  ConversationChannel get channel =>
      _channel ??
      ConversationChannel(
        id: id.trim().isEmpty ? _unassignedChannelId : id,
        kind: ChannelKind.direct,
        title: title,
        createdAt: createdAt,
      );

  /// Shortcut for `channel.id`.
  String get channelId => channel.id;

  static const String _unassignedChannelId = 'unassigned';

  /// Create a new conversation
  factory Conversation.create({String? title, String? model, String? id}) {
    final now = DateTime.now();
    return Conversation(
      id: id ?? _generateId(),
      title: title ?? 'New Conversation',
      messages: [],
      createdAt: now,
      updatedAt: now,
      model: model ?? 'default',
    );
  }

  /// Stable UI + Hermes chat id for the Pistisai platform channel.
  ///
  /// This id is not the Hermes session key. Transcript reads use
  /// `agent:main:pistisai:dm:pistisai`.
  static const String pistisaiChannelId = 'pistisai';

  /// The one harness conversation. Every device uses this id as the session
  /// id, then loads the transcript from the harness.
  ///
  /// [agentName] is the companion the user set up — never a hardcoded
  /// personal name.
  factory Conversation.mainChannel({String? model, String? agentName}) {
    final now = DateTime.now();
    final name = (agentName ?? '').trim();
    final title = name.isEmpty ? 'Agent' : name;
    return Conversation(
      id: pistisaiChannelId,
      title: title,
      messages: [],
      createdAt: now,
      updatedAt: now,
      model: model ?? 'default',
      channel: ConversationChannel(
        id: pistisaiChannelId,
        kind: ChannelKind.direct,
        title: title,
        createdAt: now,
      ),
    );
  }

  /// Legacy metadata key from #1086: `{harness: {'sessionId': id}}`.
  ///
  /// Mappings now live in [runtimeSessions]. A file without that field is
  /// still read from this key (kept for one release); the key is dropped on
  /// load, so the next save writes only the new field.
  static const String runtimeSessionsKey = 'runtimeSessions';

  /// The runtime session mapped to this conversation for [harness], if any.
  String? runtimeSessionId(String harness) => runtimeSessions[harness];

  /// A copy with the [harness] mapping set to [sessionId], or removed when
  /// [sessionId] is null or empty.
  Conversation withRuntimeSession(String harness, String? sessionId) {
    final next = Map<String, String>.of(runtimeSessions);
    if (sessionId == null || sessionId.isEmpty) {
      next.remove(harness);
    } else {
      next[harness] = sessionId;
    }
    return withRuntimeSessions(next);
  }

  /// A copy whose runtime session mappings are exactly [sessions].
  Conversation withRuntimeSessions(Map<String, String> sessions) =>
      copyWith(runtimeSessions: Map<String, String>.unmodifiable(sessions));

  static Map<String, String> _runtimeSessionsFromJson(
    Object? stored,
    Object? legacy,
  ) {
    final sessions = <String, String>{};
    if (stored is Map) {
      for (final e in stored.entries) {
        final value = e.value;
        if (e.key is String && value is String && value.isNotEmpty) {
          sessions[e.key as String] = value;
        }
      }
    } else if (legacy is Map) {
      for (final e in legacy.entries) {
        final entry = e.value;
        final id = entry is Map ? entry['sessionId'] : null;
        if (e.key is String && id is String && id.isNotEmpty) {
          sessions[e.key as String] = id;
        }
      }
    }
    return Map<String, String>.unmodifiable(sessions);
  }

  static ConversationChannel? _channelFromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return ConversationChannel.fromJson(Map<String, Object?>.from(json));
    } on FormatException {
      return null;
    }
  }

  /// Create conversation from JSON
  factory Conversation.fromJson(Map<String, dynamic> json) {
    final metadata = Map<String, dynamic>.of(
      json['metadata'] as Map<String, dynamic>? ?? const {},
    );
    final legacySessions = metadata.remove(runtimeSessionsKey);
    return Conversation(
      id: json['id'] ?? '',
      title: json['title'] ?? 'Untitled Conversation',
      messages: (json['messages'] as List<dynamic>?)
              ?.map((m) => Message.fromJson(m as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] ?? '') ?? DateTime.now(),
      model: json['model'],
      metadata: metadata,
      runtimeSessions: _runtimeSessionsFromJson(
        json['runtimeSessions'],
        legacySessions,
      ),
      channel: _channelFromJson(json['channel']),
    );
  }

  /// Convert conversation to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'messages': messages.map((m) => m.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'model': model,
      'metadata': metadata,
      'runtimeSessions': runtimeSessions,
      'channel': channel.toJson(),
    };
  }

  /// Copy with method for immutable updates
  Conversation copyWith({
    String? id,
    String? title,
    List<Message>? messages,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? model,
    Map<String, dynamic>? metadata,
    Map<String, String>? runtimeSessions,
    ConversationChannel? channel,
  }) {
    return Conversation(
      id: id ?? this.id,
      title: title ?? this.title,
      messages: messages ?? this.messages,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      model: model ?? this.model,
      metadata: metadata ?? this.metadata,
      runtimeSessions: runtimeSessions ?? this.runtimeSessions,
      channel: channel ?? _channel,
    );
  }

  /// Add a message to the conversation
  Conversation addMessage(Message message) {
    final updatedMessages = List<Message>.from(messages)..add(message);
    return copyWith(
      messages: updatedMessages,
      updatedAt: DateTime.now(),
      title: _shouldUpdateTitle() ? _generateTitleFromMessage(message) : title,
    );
  }

  /// Update a message in the conversation
  Conversation updateMessage(String messageId, Message updatedMessage) {
    final updatedMessages =
        messages.map((m) => m.id == messageId ? updatedMessage : m).toList();
    return copyWith(messages: updatedMessages, updatedAt: DateTime.now());
  }

  /// Remove a message from the conversation
  Conversation removeMessage(String messageId) {
    final updatedMessages = messages.where((m) => m.id != messageId).toList();
    return copyWith(messages: updatedMessages, updatedAt: DateTime.now());
  }

  /// Update conversation title
  Conversation updateTitle(String newTitle) {
    return copyWith(
      title: newTitle,
      updatedAt: DateTime.now(),
      channel: _channel?.copyWith(title: newTitle),
    );
  }

  /// Update default model
  Conversation updateModel(String newModel) {
    return copyWith(model: newModel, updatedAt: DateTime.now());
  }

  /// Metadata key holding the UTC time a conversation was moved to Trash.
  static const String trashedAtKey = 'trashedAt';

  /// True while the conversation sits in Trash (#1186). It is still stored
  /// locally and can be restored; only a purge removes it.
  bool get isTrashed => trashedAt != null;

  /// When the conversation was moved to Trash, or null when it is not.
  DateTime? get trashedAt {
    final raw = metadata[trashedAtKey];
    return raw is String ? DateTime.tryParse(raw) : null;
  }

  /// A copy in Trash. [updatedAt] is kept so a restore puts it back in place.
  Conversation moveToTrash(DateTime at) => copyWith(
        metadata: {...metadata, trashedAtKey: at.toUtc().toIso8601String()},
      );

  /// A copy out of Trash.
  Conversation restoreFromTrash() =>
      copyWith(metadata: {...metadata}..remove(trashedAtKey));

  /// Get the last message in the conversation
  Message? get lastMessage {
    return messages.isNotEmpty ? messages.last : null;
  }

  /// Get the last user message
  Message? get lastUserMessage {
    try {
      return messages.lastWhere((m) => m.isUser);
    } catch (e) {
      return null;
    }
  }

  /// Get the last assistant message
  Message? get lastAssistantMessage {
    try {
      return messages.lastWhere((m) => m.isAssistant);
    } catch (e) {
      return null;
    }
  }

  /// Get conversation preview (first few words of the first user message)
  String get preview {
    try {
      final firstUserMessage = messages.firstWhere((m) => m.isUser);
      final content = firstUserMessage.content.trim();
      if (content.length <= 50) return content;
      return '${content.substring(0, 50)}...';
    } catch (e) {
      return 'New conversation';
    }
  }

  /// Check if conversation is empty
  bool get isEmpty => messages.isEmpty;
  bool get hasUserMessages => messages.any((m) => m.isUser);
  int get messageCount => messages.length;
  int get userMessageCount => messages.where((m) => m.isUser).length;
  int get assistantMessageCount => messages.where((m) => m.isAssistant).length;

  /// Check if the conversation is currently waiting for a response
  bool get isWaitingForResponse {
    if (messages.isEmpty) return false;
    final lastMessage = messages.last;
    return lastMessage.isUser || lastMessage.isLoading;
  }

  /// Get formatted creation date
  String get formattedDate {
    final now = DateTime.now();
    final difference = now.difference(createdAt);

    if (difference.inDays > 7) {
      return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
    } else if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays > 1 ? 's' : ''} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours > 1 ? 's' : ''} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes > 1 ? 's' : ''} ago';
    } else {
      return 'Just now';
    }
  }

  /// Check if title should be auto-updated
  bool _shouldUpdateTitle() {
    return title == 'New Conversation' && messages.length == 1;
  }

  /// Generate title from the first user message
  String _generateTitleFromMessage(Message message) {
    if (!message.isUser) return title;
    final content = message.content.trim();
    if (content.isEmpty) return title;
    if (content.length <= 30) return content;
    return '${content.substring(0, 30)}...';
  }

  /// Generate a unique ID for the conversation using timestamp + counter
  static int _convIdCounter = 0;
  static String _generateId() {
    _convIdCounter++;
    return 'conv_${DateTime.now().millisecondsSinceEpoch}_$_convIdCounter';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Conversation && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Conversation(id: $id, title: $title, messages: ${messages.length})';
  }
}
