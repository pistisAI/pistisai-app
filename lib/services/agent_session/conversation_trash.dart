/// What happened to the agent runtime's own copy of a conversation when the
/// local copy was purged (#1186).
///
/// The runtime keeps its own transcript. Hermes can end a session the app
/// created, but has no Trash, so moving a conversation to Trash never touches
/// the runtime copy.
enum RuntimeCopyOutcome {
  /// No runtime session was linked to the conversation: nothing to remove.
  none,

  /// The runtime confirmed it ended its session for the conversation.
  ended,

  /// A runtime session was linked but could not be ended (no runtime
  /// connected, or it refused). The runtime copy may remain.
  notReached,
}

/// Result of `StreamingChatService.moveToTrash`.
enum TrashOutcome {
  /// Moved to Trash on this device. The runtime copy was not changed.
  trashed,

  /// The main conversation cannot be trashed, and a conversation with a
  /// reply arriving cannot be moved away from.
  notAllowed,

  /// No such conversation, or it is already in Trash.
  notFound,
}

enum PurgeStatus {
  /// Approved, then removed from this device.
  purged,

  /// The user denied the approval (or it timed out). Nothing was removed.
  denied,

  /// No approval gate is available. Nothing was removed.
  approvalUnavailable,

  /// Only a conversation already in Trash can be purged.
  notInTrash,

  /// No such conversation.
  notFound,
}

/// Result of `StreamingChatService.purgeConversation`.
class PurgeResult {
  const PurgeResult(this.status, {this.runtimeCopy = RuntimeCopyOutcome.none});

  final PurgeStatus status;

  /// Only meaningful when [status] is [PurgeStatus.purged].
  final RuntimeCopyOutcome runtimeCopy;

  bool get purged => status == PurgeStatus.purged;
}
